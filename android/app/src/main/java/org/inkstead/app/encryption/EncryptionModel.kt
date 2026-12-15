// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem

/** What the person asked for before a password was needed; it goes on once there is one. */
sealed interface PendingAction {
    data class Encrypt(val item: LibraryItem) : PendingAction
    data class Decrypt(val item: LibraryItem) : PendingAction

    /** Opening an encrypted note or notebook while locked. */
    data class Open(val item: LibraryItem) : PendingAction

    /** Settings › Make a new recovery code while locked. */
    data object NewRecoveryCode : PendingAction

    /** M9: "Lock notebook" and "Remove lock" (PAG-25). */
    data class Lock(val item: LibraryItem) : PendingAction
    data class RemoveLock(val item: LibraryItem) : PendingAction
}

/** Why the system is asked to check the person (fingerprint, face or screen lock). */
enum class CheckPurpose { OpenNotebook, RemoveLock }

/** Shows the system's check; true when it passed. Set by the screens, which own the prompt. */
fun interface SystemCheck {
    /** [name] is null while the notebook's title is hidden: the prompt shows before anyone is checked. */
    suspend fun check(purpose: CheckPurpose, name: String?): Boolean
}

/** The dialog or sheet on screen, if any. */
sealed interface EncryptionStep {
    /** "Encrypt this folder?" */
    data class ConfirmEncryptFolder(val item: LibraryItem) : EncryptionStep

    /** "Encrypt this notebook?" */
    data class ConfirmEncryptNotebook(val item: LibraryItem) : EncryptionStep

    /** "Remove encryption?" */
    data class ConfirmRemove(val item: LibraryItem) : EncryptionStep

    /** "Choose a password". [pending] is null when it came from Settings (button "Save"). */
    data class SetUp(val pending: PendingAction?) : EncryptionStep

    /** The lock screen; unlocking goes on with [pending]. */
    data class Unlock(val pending: PendingAction?) : EncryptionStep

    /** "Your recovery code", shown once; Done goes on with [pending]. */
    data class RecoveryCode(val code: String, val pending: PendingAction?) : EncryptionStep

    /** Settings › Change password. */
    data object ChangePassword : EncryptionStep

    /** "Remove the recovery code?" */
    data object ConfirmRemoveRecoveryCode : EncryptionStep

    /** M9: "Lock this notebook?" and "Remove the lock?" */
    data class ConfirmLock(val item: LibraryItem) : EncryptionStep
    data class ConfirmRemoveLock(val item: LibraryItem) : EncryptionStep
}

/** Why the open sheet could not go on, for the screen to word. */
sealed interface EncryptionProblem {
    data class Failure(val failure: EncryptionFailure) : EncryptionProblem

    /** The core's message for anything else. */
    data class Message(val text: String) : EncryptionProblem

    data object Unknown : EncryptionProblem
}

/** A short message for the toast (snackbar). */
enum class EncryptionMessage {
    Encrypted, EncryptionRemoved, Failed, NotebookLocked, LockRemoved,

    /** A notebook's lock couldn't be read: nothing was changed. */
    LockUnknown,

    /** The lock was removed, but the notebook at that place changed: the result isn't certain. */
    LockNotCertain,
}

/**
 * The encryption state of the open library and the flows that need a password: the item
 * menu's Encrypt and Remove encryption, opening an encrypted note or notebook while locked,
 * unlocking with fingerprint or face, and Settings › Encrypted notes. The calls run on [io]; the state is Compose state, read on the main thread.
 *
 * [service] is asked again for every call, so a library switch (join, restore) is followed.
 * [onTreeChanged] runs after an item was encrypted or decrypted, so lists reload.
 */
class EncryptionModel(
    private val support: EncryptionSupport,
    private val service: () -> EncryptionService?,
    private val io: CoroutineDispatcher = Dispatchers.IO,
    private val onTreeChanged: () -> Unit = {},
    /** M9: the locked notebooks of the library; null without them in this build. */
    private val locks: () -> LockedNotebookService? = { null },
    /** True when this build has locked notebooks: then a missing lock service means "not known", never "open". */
    private val locksInBuild: Boolean = false,
    /** The library item at a path in the library that's open now, or null when it can't be read. */
    private val itemAt: (suspend (String) -> LibraryItem?)? = null,
    private val encryptionRevision: () -> Int = { 0 },
) {
    /** M9: the system's check, set by the screen that can show it. Without one, nothing locked opens. */
    var systemCheck: SystemCheck? = null

    /** Bumped on every refresh, so screens can see whether an open locked notebook may stay. */
    var revision by mutableIntStateOf(0)
        private set

    val locksAvailable: Boolean get() = locks() != null
    var status by mutableStateOf(EncryptionStatus.NONE)
        private set

    var step by mutableStateOf<EncryptionStep?>(null)
        private set

    /** A slow call of the open sheet is running ("Unlocking…", "Encrypting…"). */
    var busy by mutableStateOf(false)
        private set

    /** Why the open sheet's last call failed, shown in it. */
    var problem by mutableStateOf<EncryptionProblem?>(null)
        private set

    /** Bumped every time the library goes from unlocked to locked: open encrypted notes close. */
    var lockCount by mutableIntStateOf(0)
        private set

    /** A toast to show, taken with [takeMessage]. */
    var message by mutableStateOf<EncryptionMessage?>(null)
        private set

    /** An item to open now that the library is unlocked, taken with [takeOpen]. */
    var openRequest by mutableStateOf<LibraryItem?>(null)
        private set

    /** Unlock with fingerprint or face on this device, for this library. */
    var biometric by mutableStateOf(BiometricState.NONE)
        private set

    /** The kept key stopped opening the library; the lock screen asks for the password instead. */
    var biometricInvalidated by mutableStateOf(false)
        private set

    /** The Settings toggle is waiting for the prompt. */
    var biometricBusy by mutableStateOf(false)
        private set

    val available: Boolean get() = service() != null

    fun strength(password: String): Int = runCatching { support.passwordStrength(password) }.getOrDefault(0)

    fun takeMessage(): EncryptionMessage? = message.also { message = null }

    fun takeOpen(): LibraryItem? = openRequest.also { openRequest = null }

    private var readSequence = 0L
    private var appliedSequence = 0L
    private var statusRevision by mutableIntStateOf(-1)

    /** A successful read must cover the exact notification the editor is handling. */
    fun unlockedAt(revision: Int): Boolean = statusRevision == revision && status.unlocked

    /** Reads the status again; notices a lock that happened elsewhere (the core's observer). */
    suspend fun refresh() {
        val observed = encryptionRevision()
        val sequence = ++readSequence
        val s = service() ?: return
        val l = locks()
        val next = runCatching {
            withContext(io) {
                val status = s.status()
                if (l == null) status else status.copy(lockedNotebooks = l.lockedPaths(), showLockedTitles = l.showsTitles())
            }
        }.getOrNull() ?: return
        if (observed != encryptionRevision() || sequence < appliedSequence) return
        appliedSequence = sequence
        apply(next)
        statusRevision = observed
        revision++
    }

    /**
     * What has to happen before [item] opens; Open for everything that isn't locked. A lock that can't be read is
     * [NotebookAccess.Unknown], never Open.
     */
    suspend fun access(item: LibraryItem): NotebookAccess = access(item.path)

    suspend fun access(path: String): NotebookAccess {
        val l = locks() ?: return if (locksInBuild) NotebookAccess.Unknown else NotebookAccess.Open
        return runCatching { withContext(io) { l.access(path) } }.getOrDefault(NotebookAccess.Unknown)
    }

    /** True only when the item at [item]'s path in the open library is still that same notebook. */
    private suspend fun sameNotebook(item: LibraryItem): Boolean {
        val id = item.notebookId ?: return false
        val read = itemAt ?: return false
        return runCatching { withContext(io) { read(item.path) } }.getOrNull()?.notebookId == id
    }

    private fun apply(next: EncryptionStatus) {
        val wasUnlocked = status.unlocked
        status = next
        if (wasUnlocked && !next.unlocked) lockCount++
        if (next.unlocked) lockSaveFailed = false
    }

    // The item menu and opening notes.

    /** "Encrypt…": a folder or notebook asks first; then a password is chosen or entered if needed. */
    suspend fun encrypt(item: LibraryItem) {
        refresh()
        when (item.kind) {
            ItemKind.Folder -> show(EncryptionStep.ConfirmEncryptFolder(item))
            ItemKind.Notebook -> show(EncryptionStep.ConfirmEncryptNotebook(item))
            else -> go(PendingAction.Encrypt(item))
        }
    }

    /** "Remove encryption": always asks first. */
    fun decrypt(item: LibraryItem) = show(EncryptionStep.ConfirmRemove(item))

    /**
     * Opens [item], asking for the password first when it is an encrypted note or notebook and
     * the library is locked. True when it can open at once.
     */
    suspend fun open(item: LibraryItem): Boolean {
        refresh()
        if (LockedNotebookText.isLocked(item, status)) {
            return when (access(item)) {
                NotebookAccess.Open -> true
                NotebookAccess.Unlock -> {
                    show(EncryptionStep.Unlock(PendingAction.Open(item)))
                    false
                }
                NotebookAccess.Authenticate -> checkAndGrant(CheckPurpose.OpenNotebook, item)
                // Not known: no grant. The core's own open decides, and refuses a closed notebook.
                NotebookAccess.Unknown -> true
            }
        }
        if (!EncryptionText.needsUnlockToOpen(item)) return true
        if (status.unlocked) return true
        show(EncryptionStep.Unlock(PendingAction.Open(item)))
        return false
    }

    /** Asks the system for the person, then lets the locked notebook open. */
    private suspend fun checkAndGrant(purpose: CheckPurpose, item: LibraryItem): Boolean {
        val check = systemCheck ?: return false
        val shown = shownName(item).getOrElse {
            message = EncryptionMessage.LockUnknown
            return false
        }
        if (!check.check(purpose, shown)) return false
        return grant(item)
    }

    private suspend fun grant(item: LibraryItem): Boolean {
        val l = locks() ?: return false
        return runCatching { withContext(io) { l.grant(item.path) } }.isSuccess
    }

    // M9: locked notebooks.

    /** "Lock notebook": a password first if there is none, then the confirm. */
    suspend fun lockNotebook(item: LibraryItem) {
        refresh()
        val s = status
        when {
            !s.setUp -> show(EncryptionStep.SetUp(PendingAction.Lock(item)))
            !s.unlocked -> show(EncryptionStep.Unlock(PendingAction.Lock(item)))
            else -> show(EncryptionStep.ConfirmLock(item))
        }
    }

    /**
     * "Remove lock": the password first while the library is locked, then the question. The question never gives a
     * grant: confirming reads the state again and asks the system for the person right before the grant.
     */
    suspend fun removeNotebookLock(item: LibraryItem) {
        refresh()
        when (access(item)) {
            NotebookAccess.Unlock -> show(EncryptionStep.Unlock(PendingAction.RemoveLock(item)))
            NotebookAccess.Authenticate, NotebookAccess.Open -> show(EncryptionStep.ConfirmRemoveLock(item))
            NotebookAccess.Unknown -> message = EncryptionMessage.LockUnknown
        }
    }

    /**
     * Removes [item]'s lock after a fresh read and a new system check. The notebook's id is read again right before
     * the grant (if it differs, nothing happens) and right after the removal (if it differs, the result is not certain).
     */
    private suspend fun removeLockChecked(action: PendingAction.RemoveLock) {
        val item = action.item
        when (access(item)) {
            NotebookAccess.Unknown -> {
                message = EncryptionMessage.LockUnknown
                return
            }
            NotebookAccess.Unlock -> {
                show(EncryptionStep.Unlock(action))
                return
            }
            NotebookAccess.Open, NotebookAccess.Authenticate -> Unit
        }
        val check = systemCheck ?: run {
            message = EncryptionMessage.Failed
            return
        }
        val shown = shownName(item).getOrElse {
            message = EncryptionMessage.LockUnknown
            return
        }
        if (!check.check(CheckPurpose.RemoveLock, shown)) return
        if (!sameNotebook(item)) {
            message = EncryptionMessage.LockUnknown
            return
        }
        if (access(item) == NotebookAccess.Authenticate && !grant(item)) {
            message = EncryptionMessage.Failed
            return
        }
        lockCall(EncryptionMessage.LockRemoved, action) { removeLock(item.path) }
        if (message == EncryptionMessage.LockRemoved && !sameNotebook(item)) message = EncryptionMessage.LockNotCertain
    }

    /** "Lock now" in a locked notebook: it closes, and asks again next time. */
    suspend fun lockNotebooksNow() {
        val l = locks() ?: return
        runCatching { withContext(io) { l.lockAll() } }
        refresh()
    }

    /**
     * What an open notebook at [path] needs now. Locked: it closes. Its lock can't be read: it stays open in memory
     * but covered, so nothing unsaved is lost and nothing shows ([covered]); Try again reads the lock again.
     */
    suspend fun lockCheck(path: String): OpenNotebookCheck {
        if (path !in status.lockedNotebooks) return OpenNotebookCheck.Keep
        return when (runCatching { access(path) }.getOrDefault(NotebookAccess.Unknown)) {
            NotebookAccess.Open -> OpenNotebookCheck.Keep
            NotebookAccess.Unknown -> OpenNotebookCheck.Cover
            else -> OpenNotebookCheck.Close
        }
    }

    /** True when the open notebook at [path] is locked and may no longer show. One whose lock can't be read is covered. */
    suspend fun mustClose(path: String): Boolean = lockCheck(path) == OpenNotebookCheck.Close

    /** Open notebooks whose lock couldn't be read: kept in memory, with their content covered. */
    var covered by mutableStateOf(emptySet<String>())
        private set

    /** Applies [check] to the open notebook at [path]: covers it, or takes the cover away. */
    fun applyCheck(path: String, check: OpenNotebookCheck) {
        covered = if (check == OpenNotebookCheck.Cover) covered + path else covered - path
    }

    /** Forgets covers of notebooks that are no longer open in any tab. */
    fun keepCoversOf(openPaths: Set<String>) {
        if (covered.any { it !in openPaths }) covered = covered.filter { it in openPaths }.toSet()
    }

    /** Try again on a cover: reads the lock again. Still unreadable stays covered and says so. */
    suspend fun retryCover(path: String): OpenNotebookCheck {
        refresh()
        val check = lockCheck(path)
        applyCheck(path, check)
        if (check == OpenNotebookCheck.Cover) message = EncryptionMessage.LockUnknown
        return check
    }

    /** The name the system's prompt may show: null when titles are hidden; a failure when that can't be read. */
    private suspend fun shownName(item: LibraryItem): Result<String?> =
        runCatching { withContext(io) { locks()?.showsTitles() } }.map { if (it == true) item.name else null }

    /** The confirm dialog's button. */
    suspend fun confirm() {
        when (val s = step) {
            is EncryptionStep.ConfirmEncryptFolder -> go(PendingAction.Encrypt(s.item))
            is EncryptionStep.ConfirmEncryptNotebook -> go(PendingAction.Encrypt(s.item))
            is EncryptionStep.ConfirmRemove -> go(PendingAction.Decrypt(s.item))
            is EncryptionStep.ConfirmLock -> run(PendingAction.Lock(s.item))
            is EncryptionStep.ConfirmRemoveLock -> run(PendingAction.RemoveLock(s.item))
            EncryptionStep.ConfirmRemoveRecoveryCode -> {
                step = null
                call { removeRecoveryCode() }
                refresh()
            }
            else -> Unit
        }
    }

    /** Closes the open sheet or dialog; not while a call runs. */
    fun dismiss() {
        if (busy) return
        step = null
        problem = null
    }

    /** Clears the sheet's error once the person types again. */
    fun clearProblem() {
        problem = null
    }

    /** Takes [action] as far as the status allows: set up, unlock, or do it. */
    private suspend fun go(action: PendingAction?) {
        val s = status
        when {
            (action is PendingAction.Encrypt || action is PendingAction.Lock) && !s.setUp -> show(EncryptionStep.SetUp(action))
            action != null && action !is PendingAction.Open && s.setUp && !s.unlocked -> show(EncryptionStep.Unlock(action))
            action is PendingAction.Open && !s.unlocked -> show(EncryptionStep.Unlock(action))
            // After a new password or the lock screen, the confirm still comes first.
            action is PendingAction.Lock -> show(EncryptionStep.ConfirmLock(action.item))
            action is PendingAction.RemoveLock -> show(EncryptionStep.ConfirmRemoveLock(action.item))
            else -> run(action)
        }
    }

    private suspend fun run(action: PendingAction?) {
        step = null
        problem = null
        when (action) {
            null -> Unit
            is PendingAction.Open -> {
                // The password was just typed: a locked notebook doesn't ask again.
                if (LockedNotebookText.isLocked(action.item, status)) grant(action.item)
                openRequest = action.item
            }
            is PendingAction.Lock -> {
                // Read again right before the change: a lock that can't be read changes nothing.
                if (access(action.item) == NotebookAccess.Unknown) {
                    message = EncryptionMessage.LockUnknown
                } else {
                    lockCall(EncryptionMessage.NotebookLocked, action) { lock(action.item.path) }
                }
            }
            is PendingAction.RemoveLock -> removeLockChecked(action)
            is PendingAction.Encrypt -> itemCall(EncryptionMessage.Encrypted, action) { encrypt(action.item.path) }
            is PendingAction.Decrypt -> itemCall(EncryptionMessage.EncryptionRemoved, action) { decrypt(action.item.path) }
            PendingAction.NewRecoveryCode -> {
                val code = runCatching { call { newRecoveryCode() } }
                refresh()
                code.onSuccess { show(EncryptionStep.RecoveryCode(it, null)) }
                    .onFailure { failed(it, action) }
            }
        }
    }

    private suspend fun itemCall(done: EncryptionMessage, action: PendingAction, block: EncryptionService.() -> LibraryItem) {
        busy = true
        val result = runCatching { call(block) }
        busy = false
        refresh()
        result.onSuccess {
            onTreeChanged()
            message = done
        }.onFailure { failed(it, action) }
    }

    private suspend fun lockCall(done: EncryptionMessage, action: PendingAction, block: LockedNotebookService.() -> LibraryItem) {
        val l = locks() ?: return
        busy = true
        val result = runCatching { withContext(io) { l.block() } }
        busy = false
        refresh()
        result.onSuccess {
            onTreeChanged()
            message = done
        }.onFailure { failed(it, action) }
    }

    /** A lock between the check and the call asks for the password; anything else is a toast. */
    private fun failed(e: Throwable, action: PendingAction) {
        if ((e as? EncryptionException)?.failure == EncryptionFailure.Locked) {
            show(EncryptionStep.Unlock(action))
        } else {
            message = EncryptionMessage.Failed
        }
    }

    private fun show(next: EncryptionStep) {
        problem = null
        if (next is EncryptionStep.Unlock) biometricInvalidated = false
        step = next
    }

    // The sheets.

    /** "Encrypt" or "Save" in the set-up sheet. */
    suspend fun setUp(password: String, repeat: String, recoveryCode: Boolean): Boolean {
        val s = step as? EncryptionStep.SetUp ?: return false
        if (busy || !EncryptionText.newPassword(password, repeat, strength(password)).canSave) return false
        val code = sheetCall { setUp(password, recoveryCode) } ?: return false
        refresh()
        if (code.value != null) show(EncryptionStep.RecoveryCode(code.value, s.pending)) else go(s.pending)
        return true
    }

    /** "Unlock" in the lock screen. */
    suspend fun unlock(password: String): Boolean {
        val s = step as? EncryptionStep.Unlock ?: return false
        if (busy || password.isEmpty()) return false
        sheetCall { unlock(password) } ?: return false
        refresh()
        go(s.pending)
        return true
    }

    /** "Unlock and set password" in the lock screen's recovery form. */
    suspend fun recover(code: String, newPassword: String, repeat: String): Boolean {
        val s = step as? EncryptionStep.Unlock ?: return false
        if (busy || EncryptionText.cleanCode(code).isEmpty()) return false
        if (!EncryptionText.newPassword(newPassword, repeat, strength(newPassword)).canSave) return false
        sheetCall { recover(EncryptionText.cleanCode(code), newPassword) } ?: return false
        refresh()
        go(s.pending)
        return true
    }

    /** "Done" on the recovery code screen. */
    suspend fun recoveryCodeDone() {
        val s = step as? EncryptionStep.RecoveryCode ?: return
        go(s.pending)
    }

    /** "Change" in the change password sheet. */
    suspend fun changePassword(old: String, new: String, repeat: String): Boolean {
        if (step != EncryptionStep.ChangePassword || busy || old.isEmpty()) return false
        if (!EncryptionText.newPassword(new, repeat, strength(new)).canSave) return false
        sheetCall { changePassword(old, new) } ?: return false
        step = null
        refresh()
        return true
    }

    // Settings › Encrypted notes.

    fun startSetUp() = show(EncryptionStep.SetUp(null))

    fun startUnlock() = show(EncryptionStep.Unlock(null))

    fun startChangePassword() = show(EncryptionStep.ChangePassword)

    fun startRemoveRecoveryCode() = show(EncryptionStep.ConfirmRemoveRecoveryCode)

    /** "Make a new recovery code": needs the library unlocked, so it may ask for the password. */
    suspend fun makeNewRecoveryCode() {
        refresh()
        go(PendingAction.NewRecoveryCode)
    }

    var lockSaveFailed by mutableStateOf(false)
        private set

    suspend fun lockNow() {
        performLock { lock(); true }
    }

    private suspend fun performLock(block: EncryptionService.() -> Boolean) {
        val service = service() ?: return
        val locked = try {
            withContext(io) { service.block() }
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (_: Exception) {
            // Core drops keys even when persistence fails. Cover the editor
            // immediately, including when reading the status also fails.
            appliedSequence = ++readSequence
            statusRevision = -1
            apply(status.copy(unlocked = false))
            lockSaveFailed = true
            true
        }
        if (locked || status.lockedNotebooks.isNotEmpty()) refresh()
    }

    /** "Show titles of locked notebooks" (synced). Lists reload, as their names change. */
    suspend fun setShowLockedTitles(show: Boolean) {
        val l = locks() ?: return
        if (show == status.showLockedTitles) return
        val before = status
        status = status.copy(showLockedTitles = show)
        runCatching { withContext(io) { l.setShowTitles(show) } }
            .onSuccess { onTreeChanged() }
            .onFailure { status = before }
    }

    suspend fun setAutoLock(minutes: Int) {
        if (minutes == status.autoLockMinutes || minutes !in EncryptionStatus.AUTO_LOCK_CHOICES) return
        val before = status
        status = status.copy(autoLockMinutes = minutes)
        runCatching { call { setAutoLock(minutes) } }.onFailure { status = before }
    }

    /**
     * Auto-lock: every 30 seconds in front ([inBackground] false) and when the app leaves
     * (true). A lock closes open encrypted notes through [lockCount].
     */
    suspend fun lockIfIdle(inBackground: Boolean) {
        performLock { lockIfIdle(inBackground) }
    }

    // Unlock with fingerprint or face. The vault shows the prompt, so these run on the main thread.

    private suspend fun libraryId(): String? = runCatching { call { libraryId() } }.getOrNull()

    /** Reads whether the device has biometrics and whether a key is kept for this library. */
    suspend fun refreshBiometrics(vault: BiometricVault?) {
        val id = if (vault != null) libraryId() else null
        biometric = if (vault == null || id == null) {
            BiometricState.NONE
        } else {
            BiometricState(available = vault.available(), enabled = vault.isEnabled(id))
        }
    }

    /**
     * The Settings toggle. Turning it on needs the library unlocked: the core's key is kept
     * behind the fingerprint or face. Turning it off deletes the key. True when it ended as asked.
     */
    suspend fun setBiometricUnlock(vault: BiometricVault, on: Boolean): Boolean {
        if (biometricBusy) return false
        val id = libraryId() ?: return false
        if (!on) {
            vault.remove(id)
            refreshBiometrics(vault)
            return true
        }
        refresh()
        if (!status.unlocked) return false
        biometricBusy = true
        try {
            val key = runCatching { call { encryptionKey() } }.getOrElse {
                message = EncryptionMessage.Failed
                return false
            }
            return when (vault.store(id, key)) {
                is BiometricResult.Done -> {
                    biometricInvalidated = false
                    true
                }
                BiometricResult.Cancelled -> false
                else -> {
                    message = EncryptionMessage.Failed
                    false
                }
            }
        } finally {
            biometricBusy = false
            refreshBiometrics(vault)
        }
    }

    /**
     * "Use fingerprint or face" on the lock screen, and the prompt when it opens. A key that no
     * longer opens the library (a new fingerprint or face, or a library set up again) is deleted,
     * and the screen asks for the password. Cancelling leaves the password field.
     */
    suspend fun unlockWithBiometrics(vault: BiometricVault): Boolean {
        val s = step as? EncryptionStep.Unlock ?: return false
        if (busy) return false
        val id = libraryId() ?: return false
        if (!vault.isEnabled(id)) return false
        problem = null
        val outcome = vault.read(id)
        if (step != s) return false
        when (outcome) {
            is BiometricResult.Done -> {
                if (sheetCall { unlockWithKey(outcome.value) } == null) {
                    if ((problem as? EncryptionProblem.Failure)?.failure == EncryptionFailure.WrongPassword) {
                        problem = null
                        invalidated(vault, id)
                    }
                    return false
                }
                refresh()
                go(s.pending)
                return true
            }
            BiometricResult.Invalidated -> invalidated(vault, id)
            BiometricResult.Cancelled, is BiometricResult.Failed -> Unit
        }
        return false
    }

    private suspend fun invalidated(vault: BiometricVault, id: String) {
        vault.remove(id)
        biometricInvalidated = true
        refreshBiometrics(vault)
    }

    private suspend fun <T> call(block: EncryptionService.() -> T): T {
        val s = service() ?: throw IllegalStateException("No encryption in this build.")
        return withContext(io) { s.block() }
    }

    /** A wrapper so a call that returns null (no recovery code) still counts as done. */
    private class Done<T>(val value: T)

    /** Runs a call of the open sheet with its busy state; null when it failed ([problem] says why). */
    private suspend fun <T> sheetCall(block: EncryptionService.() -> T): Done<T>? {
        busy = true
        problem = null
        val result = runCatching { call(block) }
        busy = false
        return result.fold(
            onSuccess = { Done(it) },
            onFailure = { e ->
                problem = when (e) {
                    is EncryptionException -> EncryptionProblem.Failure(e.failure)
                    else -> e.message?.takeIf { it.isNotBlank() }?.let { EncryptionProblem.Message(it) } ?: EncryptionProblem.Unknown
                }
                null
            },
        )
    }
}
