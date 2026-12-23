// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import java.io.File
import org.inkstead.app.backup.BackupEntry
import org.inkstead.app.backup.BackupMade
import org.inkstead.app.backup.BackupSchedule
import org.inkstead.app.backup.BackupService
import org.inkstead.app.backup.BackupSettings
import org.inkstead.app.backup.BackupSupport
import org.inkstead.app.backup.NextcloudStep
import org.inkstead.app.backup.WebDavCredentials
import org.inkstead.app.encryption.EncryptionException
import org.inkstead.app.encryption.EncryptionFailure
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.ServerFile
import org.inkstead.app.library.ServerFiles
import org.inkstead.app.library.ServerItem
import org.inkstead.core.InkLibrary
import org.inkstead.core.InksteadException
import org.inkstead.core.checkFolderBackupPassword as ffiCheckFolderBackupPassword
import org.inkstead.core.checkWebdavBackupPassword as ffiCheckWebdavBackupPassword
import org.inkstead.core.downloadWebdavFile as ffiDownloadWebdavFile
import org.inkstead.core.findWebdavFiles as ffiFindWebdavFiles
import org.inkstead.core.nextcloudLoginPoll as ffiNextcloudLoginPoll
import org.inkstead.core.nextcloudLoginStart as ffiNextcloudLoginStart
import org.inkstead.core.restoreFolderBackup as ffiRestoreFolderBackup
import org.inkstead.core.restoreWebdavBackup as ffiRestoreWebdavBackup
import org.inkstead.core.restoreWebdavBackupWithPassword as ffiRestoreWebdavBackupWithPassword
import org.inkstead.core.webdavCheck as ffiWebdavCheck
import org.inkstead.core.webdavFolder as ffiWebdavFolder
import org.inkstead.core.BackupEntry as FfiBackupEntry
import org.inkstead.core.BackupSchedule as FfiBackupSchedule
import org.inkstead.core.BackupSettings as FfiBackupSettings

/**
 * The M8 backup API of the bindings (SYN-19, SYN-22) adapted to [BackupSupport]. Compiled only
 * when the bindings have it; BackupBridge loads it by name.
 */
object NativeBackup : BackupSupport {
    override fun service(library: InkLibraryHandle): BackupService? =
        (library as? NativeLibrary)?.lib?.let { NativeBackupService(it) }

    override val serverFiles: ServerFiles = object : ServerFiles {
        override fun check(account: WebDavCredentials): String =
            mapped { ffiWebdavCheck(account.url, account.user, account.password) }

        override fun folder(account: WebDavCredentials, path: String): List<ServerItem> =
            mapped { ffiWebdavFolder(account.url, account.user, account.password, path) }.map { ServerItem(it.name, it.isFolder) }

        override fun find(account: WebDavCredentials, path: String, extensions: List<String>): List<ServerFile> =
            mapped { ffiFindWebdavFiles(account.url, account.user, account.password, path, extensions) }
                .map { ServerFile(it.path, it.size.coerceAtMost(Long.MAX_VALUE.toULong()).toLong()) }

        override fun fetch(account: WebDavCredentials, path: String, file: String, target: File) =
            mapped { ffiDownloadWebdavFile(account.url, account.user, account.password, path, file, target.absolutePath) }
    }

    override fun restore(url: String, user: String, password: String, name: String, backupPassword: String?, targetDir: String): String =
        mapped {
            if (backupPassword == null) {
                ffiRestoreWebdavBackup(url, user, password, name, targetDir)
            } else {
                ffiRestoreWebdavBackupWithPassword(url, user, password, name, backupPassword, targetDir)
            }
        }

    override fun checkPassword(url: String, user: String, password: String, name: String, backupPassword: String) =
        mapped { ffiCheckWebdavBackupPassword(url, user, password, name, backupPassword) }

    override fun restoreFromFolder(folder: String, name: String, backupPassword: String?, targetDir: String): String =
        mapped { ffiRestoreFolderBackup(folder, name, backupPassword.orEmpty(), targetDir) }

    override fun checkFolderPassword(folder: String, name: String, backupPassword: String) =
        mapped { ffiCheckFolderBackupPassword(folder, name, backupPassword) }

    override fun nextcloudStart(server: String): NextcloudStep =
        mapped { ffiNextcloudLoginStart(server) }.let { NextcloudStep(it.loginUrl, it.pollEndpoint, it.pollToken) }

    override fun nextcloudPoll(step: NextcloudStep): WebDavCredentials? =
        mapped { ffiNextcloudLoginPoll(step.endpoint, step.token) }?.let { WebDavCredentials(it.webdavUrl, it.loginName, it.appPassword) }
}

/**
 * A wrong password or a locked backup as the encryption screens know them, and a plain-http address
 * as [org.inkstead.app.library.InsecureTransportException]; the rest as they are.
 */
private inline fun <T> mapped(block: () -> T): T =
    try {
        block()
    } catch (e: InksteadException.WrongPassword) {
        throw EncryptionException(EncryptionFailure.WrongPassword, e.detail)
    } catch (e: InksteadException.Locked) {
        throw EncryptionException(EncryptionFailure.Locked, e.detail)
    } catch (e: InksteadException.InsecureTransport) {
        // #877: plain http to a server outside the person's own network; the screen offers "Edit address".
        throw org.inkstead.app.library.InsecureTransportException(e.detail)
    }

private class NativeBackupService(private val lib: InkLibrary) : BackupService {
    override val libraryId: String = lib.id()

    override fun settings(): BackupSettings = lib.backupSettings().toApp()

    override fun connect(url: String, user: String, password: String): BackupSettings =
        mapped { lib.connectWebdav(url, user, password) }.toApp()

    override fun disconnect() = lib.disconnectWebdav()

    override fun setSchedule(schedule: BackupSchedule) = lib.setBackupSchedule(schedule.toFfi())

    override fun setEncryption(on: Boolean) = lib.setBackupEncryption(on)

    override fun due(): Boolean = lib.backupDue()

    override fun backUpNow(password: String): BackupEntry = lib.backUpNow(password).toApp()

    override fun listBackups(password: String): List<BackupEntry> = lib.listBackups(password).map { it.toApp() }

    // The app copies into the document tree (FolderBackup), so the core does not write there.
    override fun setFolder(treeUri: String, label: String): BackupSettings =
        lib.setBackupFolder(treeUri, label, false).toApp()

    override fun makeBackupIn(dir: String): BackupMade =
        lib.makeBackupIn(dir).let { BackupMade(it.entry.toApp(), it.files) }

    override fun finishBackup(newest: String, error: String, present: List<String>): List<String> =
        lib.finishBackup(newest, error, present)
}

private fun FfiBackupSchedule.toApp(): BackupSchedule = when (this) {
    FfiBackupSchedule.OFF -> BackupSchedule.Off
    FfiBackupSchedule.DAILY -> BackupSchedule.Daily
    FfiBackupSchedule.WEEKLY -> BackupSchedule.Weekly
}

private fun BackupSchedule.toFfi(): FfiBackupSchedule = when (this) {
    BackupSchedule.Off -> FfiBackupSchedule.OFF
    BackupSchedule.Daily -> FfiBackupSchedule.DAILY
    BackupSchedule.Weekly -> FfiBackupSchedule.WEEKLY
}

private fun FfiBackupSettings.toApp() = BackupSettings(
    url = url,
    user = user,
    schedule = schedule.toApp(),
    lastBackupMs = lastBackupMs,
    lastError = lastError,
    encrypt = encrypt,
    folder = folder,
    folderLabel = folderLabel,
)

// Sizes past Long.MAX_VALUE do not happen; clamp rather than wrap to a negative size.
private fun FfiBackupEntry.toApp() = BackupEntry(
    name = name,
    library = library,
    size = size.coerceAtMost(Long.MAX_VALUE.toULong()).toLong(),
    createdMs = createdMs,
    encrypted = encrypted,
)
