// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.encryption.EncryptionException
import org.inkstead.app.encryption.EncryptionFailure
import org.inkstead.app.library.isInsecureTransport

/** What went wrong, for the screen to word. */
sealed interface BackupProblem {
    /** The core's message, without its "sync: " prefix. */
    data class Message(val text: String) : BackupProblem

    /** The stored app password is gone (for example after the Keystore was reset). */
    data object NoPassword : BackupProblem

    /** The password for encrypted notes (or recovery code) does not open the backup. */
    data object WrongPassword : BackupProblem

    /** A plain http:// address outside the person's own network (#877): the form offers "Edit address". */
    data object NeedsHttps : BackupProblem

    /** The core failed without a message. */
    data object Unknown : BackupProblem
}

/**
 * The state of Settings › Backup for one library, and what its buttons do. The calls that reach
 * the server run on [io]; the state is Compose state, read on the main thread. The app password
 * goes to [vault] under the library id and nowhere else.
 */
class BackupModel(
    private val service: BackupService,
    private val support: BackupSupport,
    private val vault: PasswordVault,
    private val io: CoroutineDispatcher = Dispatchers.IO,
    /** Told about every setup change, so background work starts or stops with it. */
    private val onSchedule: (BackupSchedule?) -> Unit = {},
    /** The picked backup folder, for backups to a folder (SYN-19); null without one. */
    private val store: TreeStore? = null,
    /** A folder of the app's where backups are made before they are copied, and copied back. */
    private val staging: java.io.File? = null,
) {
    var settings by mutableStateOf(BackupSettings.NONE)
        private set

    var connecting by mutableStateOf(false)
        private set

    /** Why connecting failed, shown under the form. */
    var connectProblem by mutableStateOf<BackupProblem?>(null)
        private set

    var backingUp by mutableStateOf(false)
        private set

    /** A failure of this session's "Back up now" that the core did not keep. */
    private var backUpProblem by mutableStateOf<BackupProblem?>(null)

    /** The backups on the server, newest first; null until listed. */
    var backups by mutableStateOf<List<BackupEntry>?>(null)
        private set

    var listing by mutableStateOf(false)
        private set

    var listProblem by mutableStateOf<BackupProblem?>(null)
        private set

    var restoring by mutableStateOf<BackupEntry?>(null)
        private set

    var restoreProblem by mutableStateOf<BackupProblem?>(null)
        private set

    /** Why "Encrypt backup" could not be changed. */
    var encryptProblem by mutableStateOf<BackupProblem?>(null)
        private set

    /** The password of an encrypted backup is being checked. */
    var checkingPassword by mutableStateOf(false)
        private set

    /** Why the password of an encrypted backup was not taken, shown in its dialog. */
    var passwordProblem by mutableStateOf<BackupProblem?>(null)
        private set

    /** The last error to show in the Server section: the core's, or this session's. */
    val lastProblem: BackupProblem?
        get() = BackupText.error(settings.lastError)?.let { BackupProblem.Message(it) } ?: backUpProblem

    suspend fun load() {
        settings = withContext(io) { service.settings() }
    }

    suspend fun connect(url: String, user: String, password: String): Boolean {
        if (connecting || !BackupText.canConnect(url, user, password)) return false
        connecting = true
        connectProblem = null
        val result = runCatching { withContext(io) { service.connect(url.trim(), user.trim(), password) } }
        connecting = false
        return result.fold(
            onSuccess = {
                vault.setPassword(service.libraryId, password)
                settings = it
                backUpProblem = null
                onSchedule(it.schedule)
                true
            },
            onFailure = {
                connectProblem = problem(it)
                false
            },
        )
    }

    /**
     * Backs up to the document tree [treeUri] instead of a server (the caller took its
     * permission); the server's password is forgotten.
     */
    suspend fun chooseFolder(treeUri: String, label: String): Boolean {
        connectProblem = null
        val result = runCatching { withContext(io) { service.setFolder(treeUri, label) } }
        return result.fold(
            onSuccess = {
                vault.setPassword(service.libraryId, null)
                settings = it
                backUpProblem = null
                backups = null
                onSchedule(it.schedule)
                true
            },
            onFailure = {
                connectProblem = problem(it)
                false
            },
        )
    }

    /** The server's app password, or "" for a folder; null when it is missing. */
    private fun password(): String? =
        if (settings.isFolder) "" else vault.password(service.libraryId)?.takeIf { it.isNotEmpty() }

    private fun tree(): Pair<TreeStore, java.io.File>? {
        val s = store ?: return null
        val dir = staging ?: return null
        return s to dir
    }

    suspend fun backUpNow(): Boolean {
        if (backingUp || !settings.isSetUp) return false
        val password = password()
        if (password == null) {
            backUpProblem = BackupProblem.NoPassword
            return false
        }
        backingUp = true
        backUpProblem = null
        val folder = settings.takeIf { it.isFolder }?.folder
        val result = runCatching {
            withContext(io) {
                if (folder != null) {
                    val (tree, dir) = tree() ?: throw IllegalStateException("sync: The backup folder can't be reached.")
                    FolderBackup.backUp(service, tree, folder, java.io.File(dir, "make"))
                } else {
                    service.backUpNow(password)
                }
            }
        }
        // The core keeps the time and the error in backup.json; read them back either way.
        runCatching { load() }
        backingUp = false
        result.exceptionOrNull()?.let { if (settings.lastError.isBlank()) backUpProblem = problem(it) }
        // A new backup belongs in the list too, when it was shown.
        if (result.isSuccess && backups != null) backups = null
        return result.isSuccess
    }

    suspend fun setSchedule(schedule: BackupSchedule) {
        if (schedule == settings.schedule) return
        val before = settings
        settings = settings.copy(schedule = schedule)
        runCatching { withContext(io) { service.setSchedule(schedule) } }
            .onSuccess { onSchedule(schedule) }
            .onFailure { settings = before }
    }

    /** "Encrypt backup". The app sets up the password for encrypted notes first when needed. */
    suspend fun setEncrypt(on: Boolean): Boolean {
        if (on == settings.encrypt) return true
        encryptProblem = null
        val result = runCatching { withContext(io) { service.setEncryption(on) } }
        result.fold(
            onSuccess = { settings = settings.copy(encrypt = on) },
            onFailure = { encryptProblem = problem(it) },
        )
        return result.isSuccess
    }

    /**
     * Checks the password (or recovery code) of the encrypted backup [entry] before the library
     * is switched. False with [passwordProblem] set when it does not fit.
     */
    suspend fun checkBackupPassword(entry: BackupEntry, backupPassword: String): Boolean {
        if (checkingPassword || backupPassword.isEmpty()) return false
        val password = password()
        if (password == null) {
            passwordProblem = BackupProblem.NoPassword
            return false
        }
        val s = settings
        checkingPassword = true
        passwordProblem = null
        val result = runCatching {
            withContext(io) {
                if (s.isFolder) {
                    val (tree, dir) = tree() ?: throw IllegalStateException("sync: The backup folder can't be reached.")
                    val keys = java.io.File(dir, "keys").apply { deleteRecursively(); mkdirs() }
                    for (key in BackupNames.keyFiles(entry.name)) tree.copyOut(s.folder, key, java.io.File(keys, key))
                    support.checkFolderPassword(keys.path, entry.name, backupPassword)
                } else {
                    support.checkPassword(s.url, s.user, password, entry.name, backupPassword)
                }
            }
        }
        checkingPassword = false
        result.exceptionOrNull()?.let { passwordProblem = problem(it) }
        return result.isSuccess
    }

    /** Clears the dialog's error when it closes. */
    fun clearPasswordProblem() {
        passwordProblem = null
    }

    suspend fun loadBackups() {
        if (listing) return
        val password = password()
        if (password == null) {
            listProblem = BackupProblem.NoPassword
            return
        }
        listing = true
        listProblem = null
        val s = settings
        runCatching {
            withContext(io) {
                if (s.isFolder) {
                    val (tree, _) = tree() ?: throw IllegalStateException("sync: The backup folder can't be reached.")
                    FolderBackup.list(tree, s.folder)
                } else {
                    service.listBackups(password)
                }
            }
        }
            .onSuccess { backups = it.sortedByDescending { e -> e.createdMs } }
            .onFailure { listProblem = problem(it) }
        listing = false
    }

    /**
     * Restores [entry] as a new library; an encrypted one with [backupPassword]. [openRestored]
     * makes the folder, runs the unpacking it is given there and switches the app to the result
     * (InkRepository.openRestored).
     */
    suspend fun restore(
        entry: BackupEntry,
        backupPassword: String? = null,
        openRestored: suspend ((String) -> Unit) -> Unit,
    ): Boolean {
        if (restoring != null) return false
        val password = password()
        if (password == null) {
            restoreProblem = BackupProblem.NoPassword
            return false
        }
        val s = settings
        restoring = entry
        restoreProblem = null
        val result = runCatching {
            openRestored { dir ->
                if (s.isFolder) {
                    val (tree, staged) = tree() ?: throw IllegalStateException("sync: The backup folder can't be reached.")
                    val local = FolderBackup.fetch(tree, s.folder, entry.name, java.io.File(staged, "restore"))
                    try {
                        support.restoreFromFolder(local.path, entry.name, backupPassword, dir)
                    } finally {
                        local.deleteRecursively()
                    }
                } else {
                    support.restore(s.url, s.user, password, entry.name, backupPassword, dir)
                }
            }
        }
        restoring = null
        result.exceptionOrNull()?.let { restoreProblem = problem(it) }
        return result.isSuccess
    }

    /** Forgets the server and the stored password; the backups on the server stay. */
    suspend fun disconnect() {
        runCatching { withContext(io) { service.disconnect() } }
        vault.setPassword(service.libraryId, null)
        settings = BackupSettings.NONE
        backups = null
        backUpProblem = null
        listProblem = null
        onSchedule(null)
        runCatching { load() }
    }

    private fun problem(e: Throwable): BackupProblem =
        if (e is EncryptionException && e.failure == EncryptionFailure.WrongPassword) {
            BackupProblem.WrongPassword
        } else if (e.isInsecureTransport()) {
            BackupProblem.NeedsHttps
        } else {
            BackupText.error(e.message)?.let { BackupProblem.Message(it) } ?: BackupProblem.Unknown
        }
}
