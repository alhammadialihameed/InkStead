// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class EncryptionTest {
    private fun <T : Any> assertNotNull(value: T?): T {
        org.junit.Assert.assertNotNull(value)
        return value!!
    }

    private var now = 1_700_000_000_000L
    private val support = StubEncryption(clock = { now })
    private val library = StubCore().openLibrary("memory", null)
    private var treeChanges = 0
    private val model = EncryptionModel(support, { support.service(library) }, io = Dispatchers.Unconfined, onTreeChanged = { treeChanges++ })

    private val good = "correct horse battery"

    private fun item(kind: ItemKind, encrypted: Boolean = false) =
        LibraryItem(path = "x", name = "x", kind = kind, parent = "", modifiedMs = 0, createdMs = 0, size = 0, encrypted = encrypted)

    private fun setUp(recovery: Boolean = false): String? = runBlocking {
        model.startSetUp()
        assertTrue(model.setUp(good, good, recovery))
        (model.step as? EncryptionStep.RecoveryCode)?.code
    }

    private fun locked() = runBlocking {
        setUp()
        model.lockNow()
        assertFalse(model.status.unlocked)
    }

    @Test
    fun onlyAReadForTheCurrentNotificationCanUncoverAnEncryptedTab() = runBlocking {
        setUp()
        val native = checkNotNull(support.service(library))
        var revision = 1
        var duringRead: () -> Unit = {}
        val observed = object : EncryptionService by native {
            override fun status() = native.status().also { duringRead() }
        }
        val subject = EncryptionModel(support, { observed }, io = Dispatchers.Unconfined, encryptionRevision = { revision })
        subject.refresh()
        assertTrue(subject.unlockedAt(revision))
        duringRead = { native.lock(); revision++ }
        subject.refresh()
        assertFalse(subject.unlockedAt(revision))
        duringRead = {}
        subject.refresh()
        assertFalse(subject.unlockedAt(revision))
        native.unlock(good)
        revision++
        assertFalse(subject.unlockedAt(revision))
        subject.refresh()
        assertTrue(subject.unlockedAt(revision))
        // The first composition can also happen after the read has already completed.
        native.lock()
        revision++
        subject.refresh()
        native.unlock(good)
        revision++
        subject.refresh()
        assertTrue(subject.unlockedAt(revision))
    }

    @Test
    fun aFailedLockCoversTheEditorAndWarnsUntilSuccessfulUnlock() = runBlocking {
        setUp()
        val native = checkNotNull(support.service(library))
        val failing = object : EncryptionService by native {
            override fun lock() {
                native.lock()
                throw java.io.IOException()
            }
            override fun lockIfIdle(inBackground: Boolean): Boolean {
                lock()
                return true
            }
        }
        val subject = EncryptionModel(support, { failing }, io = Dispatchers.Unconfined)
        subject.refresh()
        for (manual in listOf(true, false)) {
            if (manual) subject.lockNow() else subject.lockIfIdle(true)
            assertFalse(subject.status.unlocked)
            assertTrue(subject.lockSaveFailed)
            subject.startUnlock()
            assertFalse(subject.unlock("wrong"))
            assertTrue(subject.lockSaveFailed)
            assertTrue(subject.unlock(good))
            assertFalse(subject.lockSaveFailed)
        }
        assertEquals(2, subject.lockCount)
    }

    @Test
    fun strengthLabelsFollowTheScore() {
        assertEquals(StrengthLabel.VeryWeak, EncryptionText.strengthLabel(0))
        assertEquals(StrengthLabel.Weak, EncryptionText.strengthLabel(1))
        assertEquals(StrengthLabel.Fair, EncryptionText.strengthLabel(2))
        assertEquals(StrengthLabel.Good, EncryptionText.strengthLabel(3))
        assertEquals(StrengthLabel.Strong, EncryptionText.strengthLabel(4))
        // Out of range values never break the bar.
        assertEquals(StrengthLabel.VeryWeak, EncryptionText.strengthLabel(-1))
        assertEquals(StrengthLabel.Strong, EncryptionText.strengthLabel(9))
        assertEquals(0f, EncryptionText.strengthFraction("", 3))
        assertEquals(1f, EncryptionText.strengthFraction("abc", 4))
        assertEquals(0.2f, EncryptionText.strengthFraction("a", 0))
    }

    @Test
    fun newPasswordNeedsFairAndAMatchingRepeat() {
        assertEquals(EncryptionText.NewPassword(canSave = false, showWeakHint = false, showMismatch = false), EncryptionText.newPassword("", "", 0))
        assertEquals(EncryptionText.NewPassword(canSave = false, showWeakHint = true, showMismatch = false), EncryptionText.newPassword("abc", "", 1))
        assertEquals(EncryptionText.NewPassword(canSave = false, showWeakHint = false, showMismatch = true), EncryptionText.newPassword("abcdefgh1", "abc", 2))
        assertEquals(EncryptionText.NewPassword(canSave = true, showWeakHint = false, showMismatch = false), EncryptionText.newPassword("abcdefgh1", "abcdefgh1", 2))
    }

    @Test
    fun theMenuOffersEncryptionOnNotesNotebooksAndFoldersOnly() {
        assertEquals(EncryptionMenuEntry.Encrypt, EncryptionText.menuEntry(item(ItemKind.Note), available = true))
        assertEquals(EncryptionMenuEntry.Encrypt, EncryptionText.menuEntry(item(ItemKind.Folder), available = true))
        assertEquals(EncryptionMenuEntry.Encrypt, EncryptionText.menuEntry(item(ItemKind.Notebook), available = true))
        assertEquals(EncryptionMenuEntry.RemoveEncryption, EncryptionText.menuEntry(item(ItemKind.Note, encrypted = true), available = true))
        assertEquals(EncryptionMenuEntry.RemoveEncryption, EncryptionText.menuEntry(item(ItemKind.Folder, encrypted = true), available = true))
        assertEquals(EncryptionMenuEntry.RemoveEncryption, EncryptionText.menuEntry(item(ItemKind.Notebook, encrypted = true), available = true))
        assertNull(EncryptionText.menuEntry(item(ItemKind.File), available = true))
        assertNull(EncryptionText.menuEntry(item(ItemKind.Note), available = false))
    }

    @Test
    fun theStubScoresLikeTheCoreRoughly() {
        assertEquals(0, support.passwordStrength(""))
        assertEquals(0, support.passwordStrength("abc"))
        assertTrue(support.passwordStrength("password1") < 4)
        assertTrue(support.passwordStrength(good) >= EncryptionText.MIN_STRENGTH)
        assertEquals(4, support.passwordStrength("Tr0ub4dor & three unrelated words"))
    }

    @Test
    fun encryptingANoteBeforeSetUpAsksForAPasswordThenEncrypts() = runBlocking {
        val note = library.createNote("", "Diary")
        model.encrypt(note)
        assertEquals(EncryptionStep.SetUp(PendingAction.Encrypt(note)), model.step)
        // Too weak or not repeated: nothing happens.
        assertFalse(model.setUp("abc", "abc", recoveryCode = false))
        assertFalse(model.setUp(good, "other", recoveryCode = false))
        assertTrue(model.setUp(good, good, recoveryCode = false))
        assertNull(model.step)
        assertTrue(model.status.setUp)
        assertTrue(model.status.unlocked)
        assertTrue(library.item(note.path).encrypted)
        assertEquals(EncryptionMessage.Encrypted, model.takeMessage())
        assertEquals(1, treeChanges)
    }

    @Test
    fun aRecoveryCodeIsShownOnceBeforeGoingOn() = runBlocking {
        val note = library.createNote("", "Diary")
        model.encrypt(note)
        assertTrue(model.setUp(good, good, recoveryCode = true))
        val step = model.step as EncryptionStep.RecoveryCode
        assertEquals(24 + 5, step.code.length)
        assertFalse(library.item(note.path).encrypted)
        model.recoveryCodeDone()
        assertNull(model.step)
        assertTrue(library.item(note.path).encrypted)
        assertTrue(model.status.hasRecoveryCode)
    }

    @Test
    fun aFolderAsksFirstAndCoversItsNotesNotebooksAndNewOnes() = runBlocking {
        setUp()
        val folder = library.createFolder("", "Private")
        val inside = library.createNote(folder.path, "One")
        val notebook = library.createNotebookIn(folder.path, "Sketches")
        model.encrypt(folder)
        assertEquals(EncryptionStep.ConfirmEncryptFolder(folder), model.step)
        model.confirm()
        assertTrue(library.item(folder.path).encrypted)
        assertTrue(library.item(inside.path).encrypted)
        assertTrue(library.item(notebook.path).encrypted)
        assertTrue(library.createNote(folder.path, "Later").encrypted)
        assertTrue(library.createNotebookIn(folder.path, "Later sketches").encrypted)
        model.refresh()
        assertEquals(listOf("Private"), EncryptionText.folderNames(model.status))
        assertEquals(2, model.status.encryptedNotes.size)
    }

    @Test
    fun aNotebookAsksFirstThenEncryptsAndOpensOnlyWhenUnlocked() = runBlocking {
        setUp()
        val notebook = library.createNotebookIn("", "Sketches")
        assertTrue(model.open(notebook))
        model.encrypt(notebook)
        assertEquals(EncryptionStep.ConfirmEncryptNotebook(notebook), model.step)
        model.confirm()
        assertNull(model.step)
        assertEquals(EncryptionMessage.Encrypted, model.takeMessage())
        val encrypted = library.item(notebook.path)
        assertTrue(encrypted.encrypted)
        assertTrue(EncryptionText.needsUnlockToOpen(encrypted))

        model.lockNow()
        assertEquals(1, model.lockCount)
        assertFalse(model.open(encrypted))
        assertEquals(EncryptionStep.Unlock(PendingAction.Open(encrypted)), model.step)
        assertTrue(model.unlock(good))
        assertEquals(encrypted, model.takeOpen())

        model.decrypt(encrypted)
        assertEquals(EncryptionStep.ConfirmRemove(encrypted), model.step)
        model.confirm()
        assertFalse(library.item(notebook.path).encrypted)
    }

    @Test
    fun pdfsAndOtherFilesNeverNeedTheLock() {
        assertFalse(EncryptionText.needsUnlockToOpen(item(ItemKind.File, encrypted = true)))
        assertFalse(EncryptionText.needsUnlockToOpen(item(ItemKind.Folder, encrypted = true)))
        assertFalse(EncryptionText.needsUnlockToOpen(item(ItemKind.Notebook)))
        assertTrue(EncryptionText.needsUnlockToOpen(item(ItemKind.Note, encrypted = true)))
    }

    @Test
    fun cancellingTheFolderConfirmChangesNothing() = runBlocking {
        val folder = library.createFolder("", "Private")
        model.encrypt(folder)
        model.dismiss()
        assertNull(model.step)
        assertFalse(library.item(folder.path).encrypted)
        assertFalse(model.status.setUp)
    }

    @Test
    fun encryptingWhileLockedUnlocksFirst() = runBlocking {
        locked()
        val note = library.createNote("", "Diary")
        model.encrypt(note)
        assertEquals(EncryptionStep.Unlock(PendingAction.Encrypt(note)), model.step)
        assertFalse(model.unlock("wrong password"))
        assertEquals(EncryptionProblem.Failure(EncryptionFailure.WrongPassword), model.problem)
        model.clearProblem()
        assertTrue(model.unlock(good))
        assertNull(model.step)
        assertTrue(library.item(note.path).encrypted)
    }

    @Test
    fun removingEncryptionAsksAndUnlocksFirst() = runBlocking {
        setUp()
        val note = library.createNote("", "Diary")
        model.encrypt(note)
        model.lockNow()
        val encrypted = library.item(note.path)
        model.decrypt(encrypted)
        assertEquals(EncryptionStep.ConfirmRemove(encrypted), model.step)
        model.confirm()
        assertEquals(EncryptionStep.Unlock(PendingAction.Decrypt(encrypted)), model.step)
        model.takeMessage()
        assertTrue(model.unlock(good))
        assertFalse(library.item(note.path).encrypted)
        assertEquals(EncryptionMessage.EncryptionRemoved, model.takeMessage())
    }

    @Test
    fun openingALockedNoteAsksForThePasswordThenOpensIt() = runBlocking {
        setUp()
        val note = library.createNote("", "Diary")
        model.encrypt(note)
        val encrypted = library.item(note.path)
        assertTrue(model.open(encrypted))
        assertTrue(model.open(library.createNote("", "Plain")))
        model.lockNow()
        assertFalse(model.open(encrypted))
        assertEquals(EncryptionStep.Unlock(PendingAction.Open(encrypted)), model.step)
        assertTrue(model.unlock(good))
        assertEquals(encrypted, model.takeOpen())
        assertNull(model.takeOpen())
    }

    @Test
    fun aLockIsCountedOnceAndAutoLockFollowsTheSetting() = runBlocking {
        setUp()
        assertEquals(0, model.lockCount)
        // Five minutes by default: not yet.
        now += 60_000
        model.lockIfIdle(inBackground = false)
        assertTrue(model.status.unlocked)
        now += 5 * 60_000
        model.lockIfIdle(inBackground = false)
        assertFalse(model.status.unlocked)
        assertEquals(1, model.lockCount)
        // Reading the status again does not count the same lock twice.
        model.refresh()
        assertEquals(1, model.lockCount)

        model.startUnlock()
        assertTrue(model.unlock(good))
        model.setAutoLock(0)
        assertEquals(0, model.status.autoLockMinutes)
        model.lockIfIdle(inBackground = false)
        assertTrue(model.status.unlocked)
        model.lockIfIdle(inBackground = true)
        assertFalse(model.status.unlocked)
        assertEquals(2, model.lockCount)
    }

    @Test
    fun autoLockOnlyTakesTheChoices() = runBlocking {
        setUp()
        model.setAutoLock(7)
        assertEquals(5, model.status.autoLockMinutes)
        model.setAutoLock(60)
        assertEquals(60, model.status.autoLockMinutes)
    }

    @Test
    fun theRecoveryCodeUnlocksAndSetsANewPassword() = runBlocking {
        val code = assertNotNull(setUp(recovery = true))
        model.recoveryCodeDone()
        model.lockNow()
        model.startUnlock()
        assertFalse(model.recover("0000-0000", "another long passphrase", "another long passphrase"))
        assertEquals(EncryptionProblem.Failure(EncryptionFailure.WrongPassword), model.problem)
        // Typed in lower case and with spaces still works.
        assertTrue(model.recover(" ${code.lowercase()} ", "another long passphrase", "another long passphrase"))
        assertTrue(model.status.unlocked)
        model.lockNow()
        model.startUnlock()
        assertFalse(model.unlock(good))
        assertTrue(model.unlock("another long passphrase"))
    }

    @Test
    fun changingThePasswordChecksTheOldOneAndTheStrength() = runBlocking {
        setUp()
        model.startChangePassword()
        assertFalse(model.changePassword("nope", "brand new passphrase", "brand new passphrase"))
        assertEquals(EncryptionProblem.Failure(EncryptionFailure.WrongPassword), model.problem)
        assertFalse(model.changePassword(good, "abc", "abc"))
        assertTrue(model.changePassword(good, "brand new passphrase", "brand new passphrase"))
        assertNull(model.step)
        model.lockNow()
        model.startUnlock()
        assertTrue(model.unlock("brand new passphrase"))
    }

    @Test
    fun aNewRecoveryCodeNeedsTheLibraryUnlocked() = runBlocking {
        locked()
        assertFalse(model.status.hasRecoveryCode)
        model.makeNewRecoveryCode()
        assertEquals(EncryptionStep.Unlock(PendingAction.NewRecoveryCode), model.step)
        assertTrue(model.unlock(good))
        assertTrue(model.step is EncryptionStep.RecoveryCode)
        model.recoveryCodeDone()
        assertNull(model.step)
        assertTrue(model.status.hasRecoveryCode)

        model.startRemoveRecoveryCode()
        assertEquals(EncryptionStep.ConfirmRemoveRecoveryCode, model.step)
        model.confirm()
        assertFalse(model.status.hasRecoveryCode)
    }

    @Test
    fun settingsShowsOffLockedOrUnlocked() = runBlocking {
        assertEquals(org.inkstead.app.R.string.enc_value_off, encryptionValue(model.status))
        setUp()
        assertEquals(org.inkstead.app.R.string.enc_value_unlocked, encryptionValue(model.status))
        model.lockNow()
        assertEquals(org.inkstead.app.R.string.enc_value_locked, encryptionValue(model.status))
        assertEquals(org.inkstead.app.R.string.enc_lock_leave, autoLockLabel(0))
        assertEquals(org.inkstead.app.R.string.enc_lock_60, autoLockLabel(60))
    }

    @Test
    fun anEncryptedNoteIsKnownByItsEndingOrTheStatus() {
        assertTrue(EncryptionText.isEncryptedNote(EncryptionStatus.NONE, "School/Diary.md.age"))
        assertFalse(EncryptionText.isEncryptedNote(EncryptionStatus.NONE, "School/Diary.md"))
        assertTrue(EncryptionText.isEncryptedNote(EncryptionStatus.NONE.copy(encryptedNotes = listOf("A.md")), "A.md"))
    }

    @Test
    fun textInAnEncryptedOrLockedPlaceStaysOnTheDevice() {
        fun pdf(path: String, encrypted: Boolean = false) = LibraryItem(
            path = path, name = path.substringAfterLast('/'), kind = ItemKind.File,
            parent = path.substringBeforeLast('/', ""), modifiedMs = 0, createdMs = 0, size = 0, encrypted = encrypted,
        )
        val status = EncryptionStatus.NONE.copy(encryptedFolders = listOf("Private"), lockedNotebooks = listOf("School/Biology.ink"))
        // A PDF in an encrypted folder, or deeper under one, or in a locked notebook: Look up stays out.
        assertTrue(EncryptionText.keepsTextOnDevice(status, pdf("Private/Report.pdf")))
        assertTrue(EncryptionText.keepsTextOnDevice(status, pdf("Private/2026/Report.pdf")))
        assertTrue(EncryptionText.keepsTextOnDevice(status, pdf("School/Biology.ink/Paper.pdf")))
        assertTrue(EncryptionText.keepsTextOnDevice(EncryptionStatus.NONE, pdf("Report.pdf", encrypted = true)))
        // Elsewhere it may go to a dictionary or the web; a folder with a name that only starts the same does not count.
        assertFalse(EncryptionText.keepsTextOnDevice(status, pdf("Report.pdf")))
        assertFalse(EncryptionText.keepsTextOnDevice(status, pdf("Private copy/Report.pdf")))
        assertFalse(EncryptionText.keepsTextOnDevice(status, pdf("School/Report.pdf")))
    }

    @Test
    fun aMissingAdapterGivesNoSupport() {
        assertNull(EncryptionBridge.load("org.inkstead.app.core.NoSuchEncryption"))
    }
}
