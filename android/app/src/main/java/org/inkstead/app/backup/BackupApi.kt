// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import java.util.WeakHashMap
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.encryption.EncryptionException
import org.inkstead.app.encryption.EncryptionFailure
import org.inkstead.app.ink.InkLibraryHandle

/*
 * Backups to the person's own WebDAV server or Nextcloud (SYN-19) and restoring them (SYN-22),
 * as in docs/formats/webdav-backup.md. The app's copy of the core's types, like SyncTypes:
 * NativeBackup maps them to the bindings. No Android imports, so the logic is tested on the JVM.
 */

enum class BackupSchedule { Off, Daily, Weekly }

/** The setup of one library. [url] is empty when no server is set up. */
data class BackupSettings(
    val url: String,
    val user: String,
    val schedule: BackupSchedule,
    /** Unix milliseconds; 0 for never. */
    val lastBackupMs: Long,
    /** Why the last attempt failed, as the core says it; empty after a success. */
    val lastError: String,
    /** "Encrypt backup": backups are encrypted with the password for encrypted notes. */
    val encrypt: Boolean = false,
) {
    val isSetUp: Boolean get() = url.isNotBlank()

    companion object {
        val NONE = BackupSettings(url = "", user = "", schedule = BackupSchedule.Daily, lastBackupMs = 0, lastError = "")
    }
}

/**
 * One backup on the server: `Inkstead-<library>-<time>.zip`, or `.zip.age` when [encrypted];
 * restoring that one needs the password for encrypted notes or the recovery code.
 */
data class BackupEntry(
    val name: String,
    val library: String,
    val size: Long,
    val createdMs: Long,
    val encrypted: Boolean = false,
)

/**
 * The backup calls on one open library. Every call that reaches the server blocks: call them
 * off the main thread. The password is never kept by the core; the app passes it each time.
 */
interface BackupService {
    /** The library's id; the app password is stored under it. */
    val libraryId: String

    fun settings(): BackupSettings

    /** Checks the sign-in, makes the Inkstead folder and keeps the address and user name. */
    fun connect(url: String, user: String, password: String): BackupSettings

    /** Forgets the server; the backups on it stay. */
    fun disconnect()

    fun setSchedule(schedule: BackupSchedule)

    /** "Encrypt backup". On fails until the password for encrypted notes is set up. */
    fun setEncryption(on: Boolean)

    /** True when a scheduled backup should run now. */
    fun due(): Boolean

    fun backUpNow(password: String): BackupEntry

    /** The backups on the server, newest first. */
    fun listBackups(password: String): List<BackupEntry>
}

/** The backup side of the core. */
interface BackupSupport {
    /** The calls for [library], or null when it is not a library of this core. */
    fun service(library: InkLibraryHandle): BackupService?

    /**
     * Unpacks the backup [name] into the empty folder [targetDir] as a new library (new id, no
     * sync). Returns its name. An encrypted backup needs [backupPassword]: the password for
     * encrypted notes of the library it came from, or its recovery code; a wrong one fails with
     * EncryptionException(WrongPassword). Blocks on the network.
     */
    fun restore(url: String, user: String, password: String, name: String, backupPassword: String?, targetDir: String): String

    /**
     * Checks [backupPassword] against the encrypted backup [name] without downloading it, so a
     * typo is caught before the library is switched. Fails like [restore]. Blocks on the network.
     */
    fun checkPassword(url: String, user: String, password: String, name: String, backupPassword: String)
}

/** Where the app passwords are kept, one per library id. Android Keystore in the app. */
interface PasswordVault {
    fun password(libraryId: String): String?

    /** Null removes it. */
    fun setPassword(libraryId: String, password: String?)
}

/**
 * Picks the backup side of the core like AiBridge does: the adapter in src/nativebackup when it
 * was compiled and the library loads, the in-memory stub with the stub core, and none when the
 * native core is older than M8 (Settings then has no Backup row).
 */
object BackupBridge {
    internal const val NATIVE_BACKUP_CLASS = "org.inkstead.app.core.NativeBackup"

    val support: BackupSupport? by lazy {
        load(NATIVE_BACKUP_CLASS) ?: if (CoreBridge.core.isNative) null else StubBackup()
    }

    internal fun load(className: String): BackupSupport? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as BackupSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}

/** Pure helpers for the Backup screen. */
object BackupText {
    /** "cloud.example.org · ali" for the Server section. */
    fun serverLine(settings: BackupSettings): String {
        val host = settings.url.trim().substringAfter("://").substringBefore('/').ifEmpty { settings.url.trim() }
        return if (settings.user.isBlank()) host else "$host · ${settings.user}"
    }

    /** Connect needs all three fields. */
    fun canConnect(url: String, user: String, password: String): Boolean =
        url.isNotBlank() && user.isNotBlank() && password.isNotEmpty()

    /** The core's "sync: …" error as a sentence, like the sync errors; null for none. */
    fun error(message: String?): String? = org.inkstead.app.library.SyncErrors.clean(message)
}

/**
 * The stub core's backups: one made-up server in memory that takes the password given at the
 * first connect, so the Backup screen can be tried and tested without a native core. Encrypted
 * backups open with [encryptionPassword], the stub's password for encrypted notes.
 */
class StubBackup(
    private val clock: () -> Long = System::currentTimeMillis,
    private val encryptionPassword: () -> String? = { "correct horse battery" },
) : BackupSupport {
    private val services = WeakHashMap<InkLibraryHandle, StubService>()
    private val backups = ArrayList<BackupEntry>()
    private var serverPassword: String? = null
    private var nextId = 0

    override fun service(library: InkLibraryHandle): BackupService =
        synchronized(this) { services.getOrPut(library) { StubService("stub-library-${nextId++}") } }

    override fun restore(url: String, user: String, password: String, name: String, backupPassword: String?, targetDir: String): String =
        synchronized(this) {
            signIn(url, password)
            val entry = backups.firstOrNull { it.name == name } ?: throw IllegalStateException("sync: There is no backup named $name.")
            if (entry.encrypted) checkEncrypted(backupPassword)
            entry.library
        }

    override fun checkPassword(url: String, user: String, password: String, name: String, backupPassword: String) =
        synchronized(this) {
            signIn(url, password)
            if (backups.firstOrNull { it.name == name }?.encrypted == true) checkEncrypted(backupPassword)
        }

    private fun checkEncrypted(backupPassword: String?) {
        if (backupPassword == null) throw EncryptionException(EncryptionFailure.Locked)
        if (backupPassword != encryptionPassword()) throw EncryptionException(EncryptionFailure.WrongPassword)
    }

    /** Fails like the core for a missing address or a password the server does not take. */
    private fun signIn(url: String, password: String) {
        if (url.isBlank()) throw IllegalStateException("sync: No server is set up.")
        val expected = serverPassword
        if (expected == null) serverPassword = password
        else if (expected != password) throw IllegalStateException("sync: The server did not accept the user name or app password.")
    }

    private inner class StubService(override val libraryId: String) : BackupService {
        private var settings = BackupSettings.NONE

        override fun settings(): BackupSettings = synchronized(this@StubBackup) { settings }

        override fun connect(url: String, user: String, password: String): BackupSettings = synchronized(this@StubBackup) {
            signIn(url, password)
            val folder = if ("://" in url) url.trim() else "https://${url.trim()}"
            settings = settings.copy(url = folder.trimEnd('/') + "/", user = user.trim(), lastError = "")
            settings
        }

        override fun disconnect() = synchronized(this@StubBackup) { settings = BackupSettings.NONE }

        override fun setSchedule(schedule: BackupSchedule) = synchronized(this@StubBackup) {
            settings = settings.copy(schedule = schedule)
        }

        override fun setEncryption(on: Boolean) = synchronized(this@StubBackup) {
            if (on && encryptionPassword() == null) {
                throw IllegalStateException("invalid argument: choose a password for encrypted notes first")
            }
            settings = settings.copy(encrypt = on)
        }

        override fun due(): Boolean = synchronized(this@StubBackup) {
            val s = settings
            val period = when (s.schedule) {
                BackupSchedule.Off -> return@synchronized false
                BackupSchedule.Daily -> DAY_MS
                BackupSchedule.Weekly -> 7 * DAY_MS
            }
            s.isSetUp && clock() - s.lastBackupMs >= period - HOUR_MS
        }

        override fun backUpNow(password: String): BackupEntry = synchronized(this@StubBackup) {
            val now = clock()
            try {
                signIn(settings.url, password)
            } catch (e: IllegalStateException) {
                settings = settings.copy(lastError = e.message.orEmpty())
                throw e
            }
            val encrypted = settings.encrypt
            val entry = BackupEntry(
                name = "Inkstead-Library-$now.zip" + if (encrypted) ".age" else "",
                library = "Library",
                size = 4096,
                createdMs = now,
                encrypted = encrypted,
            )
            backups.add(0, entry)
            settings = settings.copy(lastBackupMs = now, lastError = "")
            entry
        }

        override fun listBackups(password: String): List<BackupEntry> = synchronized(this@StubBackup) {
            signIn(settings.url, password)
            backups.sortedByDescending { it.createdMs }
        }
    }

    private companion object {
        const val HOUR_MS = 3_600_000L
        const val DAY_MS = 24 * HOUR_MS
    }
}
