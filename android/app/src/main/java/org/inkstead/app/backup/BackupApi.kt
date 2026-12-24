// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import java.util.WeakHashMap
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.encryption.EncryptionException
import org.inkstead.app.encryption.EncryptionFailure
import org.inkstead.app.ink.InkLibraryHandle

/*
 * Backups to the person's own WebDAV server, Nextcloud or a folder (SYN-19) and restoring them
 * (SYN-22), as in docs/formats/webdav-backup.md. The app's copy of the core's types, like SyncTypes:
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
    /** The backup folder (a document tree URI) when backups go to a folder; empty otherwise. */
    val folder: String = "",
    /** The folder's name as Settings shows it. */
    val folderLabel: String = "",
) {
    val isSetUp: Boolean get() = url.isNotBlank() || folder.isNotBlank()

    /** Backups go to a folder: no app password, nothing to sign in to. */
    val isFolder: Boolean get() = url.isBlank() && folder.isNotBlank()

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

    /**
     * Backs up to the document tree [treeUri] instead of a server; [label] is its name in
     * Settings. The app copies the files there ([FolderBackup]).
     */
    fun setFolder(treeUri: String, label: String): BackupSettings =
        throw UnsupportedOperationException("Backups to a folder are not in this build.")

    /** Writes the next backup's files into the app's folder [dir]; the zip comes last. */
    fun makeBackupIn(dir: String): BackupMade =
        throw UnsupportedOperationException("Backups to a folder are not in this build.")

    /**
     * Ends a backup the app copied: [error] is empty after a good copy. [present] are the names
     * in the folder now; returns the old ones to delete there.
     */
    fun finishBackup(newest: String, error: String, present: List<String>): List<String> = emptyList()
}

/** A backup [BackupService.makeBackupIn] wrote: the entry and its files, the zip last. */
data class BackupMade(val entry: BackupEntry, val files: List<String>)

/** A WebDAV folder and the app password for it. */
data class WebDavCredentials(val url: String, val user: String, val password: String)

/** A started Nextcloud Login Flow v2: the page to open and what to poll. */
data class NextcloudStep(val loginUrl: String, val endpoint: String, val token: String)

/** The backup side of the core. */
interface BackupSupport {
    /** The calls for [library], or null when it is not a library of this core. */
    fun service(library: InkLibraryHandle): BackupService?

    /** Reading another app's backup from a WebDAV server; null when the core cannot. */
    val serverFiles: org.inkstead.app.library.ServerFiles? get() = null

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

    /** Restores the backup [name] from the app's local copy [folder] (see [FolderBackup.fetch]). */
    fun restoreFromFolder(folder: String, name: String, backupPassword: String?, targetDir: String): String =
        throw UnsupportedOperationException("Backups to a folder are not in this build.")

    fun checkFolderPassword(folder: String, name: String, backupPassword: String): Unit =
        throw UnsupportedOperationException("Backups to a folder are not in this build.")

    /** Nextcloud Login Flow v2: the page to open. Blocks on the network. */
    fun nextcloudStart(server: String): NextcloudStep =
        throw UnsupportedOperationException("The Nextcloud sign-in is not in this build.")

    /** Null while the person is still signing in. Blocks on the network. */
    fun nextcloudPoll(step: NextcloudStep): WebDavCredentials? = null
}

/**
 * A document tree the app copies backups into (Android's Storage Access Framework). Names are
 * file names right in the tree; nothing below it.
 */
interface TreeStore {
    /** The file names in the tree. Fails when the tree is out of reach. */
    fun list(tree: String): List<String>

    /** The folder's documents, for copying a backup in with [TreeCopy]: never over a file that is there. */
    fun docs(tree: String): TreeDocs

    /** Copies [name] out to the local [dest]; false when it is not there. */
    fun copyOut(tree: String, name: String, dest: java.io.File): Boolean
}

/** Backup file names: `Inkstead-<library>-<YYYY-MM-DDTHHMM>.zip`, `.zip.age` when encrypted. */
object BackupNames {
    private val PATTERN = Regex("""^Inkstead-(.+)-(\d{4})-(\d{2})-(\d{2})T(\d{2})(\d{2})\.zip(\.age)?$""")

    /** The entry for a file name, or null when it is not a backup. */
    fun parse(name: String, size: Long = 0): BackupEntry? {
        val m = PATTERN.matchEntire(name) ?: return null
        val g = m.groupValues
        val ms = runCatching {
            java.time.LocalDateTime.of(g[2].toInt(), g[3].toInt(), g[4].toInt(), g[5].toInt(), g[6].toInt())
                .toInstant(java.time.ZoneOffset.UTC).toEpochMilli()
        }.getOrNull() ?: return null
        return BackupEntry(name = name, library = g[1], size = size, createdMs = ms, encrypted = g[7].isNotEmpty())
    }

    /** The key files next to an encrypted backup, which a restore needs too. */
    fun keyFiles(name: String): List<String> {
        if (!name.endsWith(".zip.age")) return emptyList()
        val stem = name.removeSuffix(".zip.age")
        return listOf("$stem.identity.age", "$stem.recovery.age")
    }
}

/**
 * Backups to a document tree (SYN-19): the core writes the backup into a folder of the app's,
 * this copies it into the tree (key files first, the zip last), and tells the core the result.
 * Restoring copies the backup out again for the core.
 */
object FolderBackup {
    /**
     * Makes a backup and copies it into the tree. The core keeps the result either way. Nothing in the tree is ever
     * replaced: every name is checked in a fresh listing first, and a name that is taken copies nothing. When a copy
     * fails, only this backup's own documents are removed (or renamed to ".part"). Old backups are never deleted.
     */
    fun backUp(service: BackupService, store: TreeStore, tree: String, staging: java.io.File): BackupEntry {
        staging.deleteRecursively()
        val made = service.makeBackupIn(staging.path)
        try {
            val copy = TreeCopy(store.docs(tree))
            try {
                copy.requireFree(made.files)
                for (name in made.files) copy.copyIn(java.io.File(staging, name), name)
            } catch (e: Exception) {
                val left = copy.undoAll()
                val reason = if (left.isEmpty()) {
                    e.message?.takeIf { it.isNotBlank() } ?: "The backup could not be copied to the folder."
                } else {
                    TreeCopy.partMessage(e, left)
                }
                runCatching { service.finishBackup(made.entry.name, reason, emptyList()) }
                throw IllegalStateException("sync: $reason", e)
            }
            // The whole backup is in the folder. The core is told, but nothing in the folder is deleted: its list of
            // old backups matches by name only and can name another library's backups or keys.
            // Nothing is deleted, so the core needs no listing: one that fails can't turn a finished backup into a failure.
            service.finishBackup(made.entry.name, "", emptyList())
            return made.entry
        } finally {
            staging.deleteRecursively()
        }
    }

    /** The backups in the tree, newest first. */
    fun list(store: TreeStore, tree: String): List<BackupEntry> =
        store.list(tree).mapNotNull { BackupNames.parse(it) }.sortedByDescending { it.createdMs }

    /** Copies the backup [name] and its key files out to [into] for the core to restore. */
    fun fetch(store: TreeStore, tree: String, name: String, into: java.io.File): java.io.File {
        into.deleteRecursively()
        into.mkdirs()
        if (!store.copyOut(tree, name, java.io.File(into, name))) {
            throw IllegalStateException("sync: The backup $name is no longer in the folder.")
        }
        for (key in BackupNames.keyFiles(name)) store.copyOut(tree, key, java.io.File(into, key))
        return into
    }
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

    override fun restoreFromFolder(folder: String, name: String, backupPassword: String?, targetDir: String): String =
        synchronized(this) {
            val entry = BackupNames.parse(name) ?: throw IllegalStateException("sync: There is no backup named $name.")
            if (!java.io.File(folder, name).isFile) throw IllegalStateException("sync: There is no backup named $name.")
            if (entry.encrypted) checkEncrypted(backupPassword)
            entry.library
        }

    override fun checkFolderPassword(folder: String, name: String, backupPassword: String) =
        synchronized(this) { if (name.endsWith(".zip.age")) checkEncrypted(backupPassword) }

    private var polls = 0

    /** A pretend Nextcloud: an address with a dot, and access on the second poll. */
    override fun nextcloudStart(server: String): NextcloudStep = synchronized(this) {
        val host = server.trim().substringAfter("://").substringBefore('/')
        if ('.' !in host) throw IllegalStateException("sync: The server could not be reached.")
        polls = 0
        NextcloudStep("https://$host/index.php/login/v2/flow/stub", "https://$host/index.php/login/v2/poll", "stub-token")
    }

    override fun nextcloudPoll(step: NextcloudStep): WebDavCredentials? = synchronized(this) {
        polls++
        if (polls < 2) return@synchronized null
        val server = step.endpoint.removeSuffix("index.php/login/v2/poll")
        WebDavCredentials("${server}remote.php/dav/files/ali/", "ali", "stub-app-password")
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

        override fun setFolder(treeUri: String, label: String): BackupSettings = synchronized(this@StubBackup) {
            if (treeUri.isBlank()) throw IllegalStateException("invalid argument: no backup folder is chosen")
            val changed = settings.folder != treeUri || settings.url.isNotBlank()
            settings = settings.copy(
                url = "", user = "", folder = treeUri, folderLabel = label,
                lastBackupMs = if (changed) 0 else settings.lastBackupMs, lastError = if (changed) "" else settings.lastError,
            )
            settings
        }

        override fun makeBackupIn(dir: String): BackupMade = synchronized(this@StubBackup) {
            val now = clock()
            val stamp = java.time.Instant.ofEpochMilli(now).atZone(java.time.ZoneOffset.UTC)
                .format(java.time.format.DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HHmm"))
            val encrypted = settings.encrypt
            val name = "Inkstead-Library-$stamp.zip" + if (encrypted) ".age" else ""
            val folder = java.io.File(dir).apply { mkdirs() }
            val files = ArrayList<String>()
            if (encrypted) {
                val key = name.removeSuffix(".zip.age") + ".identity.age"
                java.io.File(folder, key).writeText("key")
                files.add(key)
            }
            java.io.File(folder, name).writeBytes(ByteArray(4096))
            files.add(name)
            BackupMade(BackupEntry(name, "Library", 4096, now, encrypted), files)
        }

        override fun finishBackup(newest: String, error: String, present: List<String>): List<String> =
            synchronized(this@StubBackup) {
                if (error.isNotBlank()) {
                    settings = settings.copy(lastError = error)
                    return@synchronized emptyList()
                }
                settings = settings.copy(lastBackupMs = BackupNames.parse(newest)?.createdMs?.coerceAtLeast(clock()) ?: clock(), lastError = "")
                // Like the core's pruning, kept short: this library's backups beyond the newest 7.
                present.mapNotNull { BackupNames.parse(it) }
                    .filter { it.library == "Library" && it.name != newest }
                    .sortedByDescending { it.createdMs }
                    .drop(6)
                    .map { it.name }
            }

        override fun backUpNow(password: String): BackupEntry = synchronized(this@StubBackup) {
            val now = clock()
            if (settings.isFolder) throw IllegalStateException("invalid argument: the app copies the backups to this folder")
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
