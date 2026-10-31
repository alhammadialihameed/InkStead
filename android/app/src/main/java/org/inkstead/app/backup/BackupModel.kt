// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** What went wrong, for the screen to word. */
sealed interface BackupProblem {
    /** The core's message, without its "sync: " prefix. */
    data class Message(val text: String) : BackupProblem

    /** The stored app password is gone (for example after the Keystore was reset). */
    data object NoPassword : BackupProblem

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
    /** Told about every schedule, so background work starts or stops with it. */
    private val onSchedule: (BackupSchedule?) -> Unit = {},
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

    suspend fun backUpNow(): Boolean {
        if (backingUp || !settings.isSetUp) return false
        val password = vault.password(service.libraryId)
        if (password.isNullOrEmpty()) {
            backUpProblem = BackupProblem.NoPassword
            return false
        }
        backingUp = true
        backUpProblem = null
        val result = runCatching { withContext(io) { service.backUpNow(password) } }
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

    suspend fun loadBackups() {
        if (listing) return
        val password = vault.password(service.libraryId)
        if (password.isNullOrEmpty()) {
            listProblem = BackupProblem.NoPassword
            return
        }
        listing = true
        listProblem = null
        runCatching { withContext(io) { service.listBackups(password) } }
            .onSuccess { backups = it.sortedByDescending { e -> e.createdMs } }
            .onFailure { listProblem = problem(it) }
        listing = false
    }

    /**
     * Restores [entry] as a new library. [openRestored] makes the folder, runs the unpacking it
     * is given there and switches the app to the result (InkRepository.openRestored).
     */
    suspend fun restore(entry: BackupEntry, openRestored: suspend ((String) -> Unit) -> Unit): Boolean {
        if (restoring != null) return false
        val password = vault.password(service.libraryId)
        if (password.isNullOrEmpty()) {
            restoreProblem = BackupProblem.NoPassword
            return false
        }
        val s = settings
        restoring = entry
        restoreProblem = null
        val result = runCatching { openRestored { dir -> support.restore(s.url, s.user, password, entry.name, dir) } }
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
        BackupText.error(e.message)?.let { BackupProblem.Message(it) } ?: BackupProblem.Unknown
}
