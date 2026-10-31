// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.library.LibraryItem

/** What the person asked for before a password was needed; it goes on once there is one. */
sealed interface PendingAction {
    data class Encrypt(val item: LibraryItem) : PendingAction
    data class Decrypt(val item: LibraryItem) : PendingAction

    /** Opening an encrypted note while locked. */
    data class Open(val item: LibraryItem) : PendingAction

    /** Settings › Make a new recovery code while locked. */
    data object NewRecoveryCode : PendingAction
}

/** The dialog or sheet on screen, if any. */
sealed interface EncryptionStep {
    /** "Encrypt this folder?" */
    data class ConfirmEncryptFolder(val item: LibraryItem) : EncryptionStep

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
}

/** Why the open sheet could not go on, for the screen to word. */
sealed interface EncryptionProblem {
    data class Failure(val failure: EncryptionFailure) : EncryptionProblem

    /** The core's message for anything else. */
    data class Message(val text: String) : EncryptionProblem

    data object Unknown : EncryptionProblem
}

/** A short message for the toast (snackbar). */
enum class EncryptionMessage { Encrypted, EncryptionRemoved, Failed }

/**
 * The encryption state of the open library and the flows that need a password: the item
 * menu's Encrypt and Remove encryption, opening an encrypted note while locked, and Settings ›
 * Encrypted notes. The calls run on [io]; the state is Compose state, read on the main thread.
 *
 * [service] is asked again for every call, so a library switch (join, restore) is followed.
 * [onTreeChanged] runs after an item was encrypted or decrypted, so lists reload.
 */
class EncryptionModel(
    private val support: EncryptionSupport,
    private val service: () -> EncryptionService?,
    private val io: CoroutineDispatcher = Dispatchers.IO,
    private val onTreeChanged: () -> Unit = {},
) {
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

    val available: Boolean get() = service() != null

    fun strength(password: String): Int = runCatching { support.passwordStrength(password) }.getOrDefault(0)

    fun takeMessage(): EncryptionMessage? = message.also { message = null }

    fun takeOpen(): LibraryItem? = openRequest.also { openRequest = null }

    /** Reads the status again; notices a lock that happened elsewhere (the core's observer). */
    suspend fun refresh() {
        val s = service() ?: return
        val next = runCatching { withContext(io) { s.status() } }.getOrNull() ?: return
        apply(next)
    }

    private fun apply(next: EncryptionStatus) {
        val wasUnlocked = status.unlocked
        status = next
        if (wasUnlocked && !next.unlocked) lockCount++
    }

    // The item menu and opening notes.

    /** "Encrypt…": a folder asks first; then a password is chosen or entered if needed. */
    suspend fun encrypt(item: LibraryItem) {
        refresh()
        if (item.kind == org.inkstead.app.library.ItemKind.Folder) show(EncryptionStep.ConfirmEncryptFolder(item)) else go(PendingAction.Encrypt(item))
    }

    /** "Remove encryption": always asks first. */
    fun decrypt(item: LibraryItem) = show(EncryptionStep.ConfirmRemove(item))

    /**
     * Opens [item], asking for the password first when it is an encrypted note and the library
     * is locked. True when it can open at once.
     */
    suspend fun open(item: LibraryItem): Boolean {
        if (!item.encrypted || item.kind != org.inkstead.app.library.ItemKind.Note) return true
        refresh()
        if (status.unlocked) return true
        show(EncryptionStep.Unlock(PendingAction.Open(item)))
        return false
    }

    /** The confirm dialog's button. */
    suspend fun confirm() {
        when (val s = step) {
            is EncryptionStep.ConfirmEncryptFolder -> go(PendingAction.Encrypt(s.item))
            is EncryptionStep.ConfirmRemove -> go(PendingAction.Decrypt(s.item))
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
            action is PendingAction.Encrypt && !s.setUp -> show(EncryptionStep.SetUp(action))
            action != null && action !is PendingAction.Open && s.setUp && !s.unlocked -> show(EncryptionStep.Unlock(action))
            action is PendingAction.Open && !s.unlocked -> show(EncryptionStep.Unlock(action))
            else -> run(action)
        }
    }

    private suspend fun run(action: PendingAction?) {
        step = null
        problem = null
        when (action) {
            null -> Unit
            is PendingAction.Open -> openRequest = action.item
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
        step = next
    }

    // The sheets.

    /** "Encrypt" or "Save" in the set-up sheet. */
    suspend fun setUp(password: String, repeat: String, recoveryCode: Boolean): Boolean {
        val s = step as? EncryptionStep.SetUp ?: return false
        if (busy || !EncryptionText.newPassword(password, repeat, strength(password)).canSave) return false
        val code = sheetCall { setUp(password, recoveryCode) } ?: return false
        refresh()
        if (code.value != null) show(EncryptionStep.RecoveryCode(code.value, s.pending)) else run(s.pending)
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

    suspend fun lockNow() {
        runCatching { call { lock() } }
        refresh()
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
        val s = service() ?: return
        val locked = runCatching { withContext(io) { s.lockIfIdle(inBackground) } }.getOrDefault(false)
        if (locked) refresh()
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
