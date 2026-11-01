// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.backup.BackupEntry
import org.inkstead.app.backup.BackupSchedule
import org.inkstead.app.backup.BackupService
import org.inkstead.app.backup.BackupSettings
import org.inkstead.app.backup.BackupSupport
import org.inkstead.app.encryption.EncryptionException
import org.inkstead.app.encryption.EncryptionFailure
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.core.InkLibrary
import org.inkstead.core.InksteadException
import org.inkstead.core.checkWebdavBackupPassword as ffiCheckWebdavBackupPassword
import org.inkstead.core.restoreWebdavBackup as ffiRestoreWebdavBackup
import org.inkstead.core.restoreWebdavBackupWithPassword as ffiRestoreWebdavBackupWithPassword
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
}

/** A wrong password or a locked backup as the encryption screens know them; the rest as they are. */
private inline fun <T> mapped(block: () -> T): T =
    try {
        block()
    } catch (e: InksteadException.WrongPassword) {
        throw EncryptionException(EncryptionFailure.WrongPassword, e.detail)
    } catch (e: InksteadException.Locked) {
        throw EncryptionException(EncryptionFailure.Locked, e.detail)
    }

private class NativeBackupService(private val lib: InkLibrary) : BackupService {
    override val libraryId: String = lib.id()

    override fun settings(): BackupSettings = lib.backupSettings().toApp()

    override fun connect(url: String, user: String, password: String): BackupSettings =
        lib.connectWebdav(url, user, password).toApp()

    override fun disconnect() = lib.disconnectWebdav()

    override fun setSchedule(schedule: BackupSchedule) = lib.setBackupSchedule(schedule.toFfi())

    override fun setEncryption(on: Boolean) = lib.setBackupEncryption(on)

    override fun due(): Boolean = lib.backupDue()

    override fun backUpNow(password: String): BackupEntry = lib.backUpNow(password).toApp()

    override fun listBackups(password: String): List<BackupEntry> = lib.listBackups(password).map { it.toApp() }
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
)

// Sizes past Long.MAX_VALUE do not happen; clamp rather than wrap to a negative size.
private fun FfiBackupEntry.toApp() = BackupEntry(
    name = name,
    library = library,
    size = size.coerceAtMost(Long.MAX_VALUE.toULong()).toLong(),
    createdMs = createdMs,
    encrypted = encrypted,
)
