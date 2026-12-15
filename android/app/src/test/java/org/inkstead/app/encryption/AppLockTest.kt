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

/** The app lock rules and locked notebooks (M9, UI-26 and PAG-25), on the stub core. */
class AppLockTest {
    private val rules = PlainAppLockRules
    private val support = StubEncryption()
    private val library = StubCore().openLibrary("memory", null)
    /** The stub's locks, which can be made unreadable. */
    private class Breakable(private val inner: LockedNotebookService) : LockedNotebookService by inner {
        var broken = false
        var titlesBroken = false
        var afterRemove: () -> Unit = {}
        override fun access(path: String): NotebookAccess = if (broken) throw IllegalStateException("can't read the lock") else inner.access(path)
        override fun showsTitles(): Boolean = if (titlesBroken) throw IllegalStateException("can't read the setting") else inner.showsTitles()
        override fun removeLock(path: String): LibraryItem = inner.removeLock(path).also { afterRemove() }
    }

    private val locks = Breakable(StubAppLock.StubLocks(support.service(library)!!))
    private var checks = mutableListOf<CheckPurpose>()
    private var checkedNames = mutableListOf<String?>()
    private var passes = true

    /** Another notebook takes the path when this is set, as a rename or sync could do. */
    private var swapped = false
    private var serviceGone = false
    private val model = EncryptionModel(
        support,
        { support.service(library) },
        io = Dispatchers.Unconfined,
        locks = { if (serviceGone) null else locks },
        locksInBuild = true,
        itemAt = { path -> library.item(path).let { if (swapped) it.copy(notebookId = "someone-else") else it } },
    ).also {
        it.systemCheck = SystemCheck { purpose, name ->
            checks += purpose
            checkedNames += name
            passes
        }
    }
    private val good = "correct horse battery"

    private fun setUp() = runBlocking {
        model.startSetUp()
        assertTrue(model.setUp(good, good, false))
    }

    /** A notebook locked through the menu, as the person does it. */
    private fun lockedNotebook(): LibraryItem = runBlocking {
        val book = library.createNotebookIn("", "Diary")
        setUp()
        model.lockNotebook(book)
        assertEquals(EncryptionStep.ConfirmLock(book), model.step)
        model.confirm()
        assertNull(model.step)
        assertEquals(EncryptionMessage.NotebookLocked, model.takeMessage())
        assertEquals(listOf(book.path), model.status.lockedNotebooks)
        book
    }

    @Test
    fun theSettingReadsBackAndStartsOff() {
        assertEquals(AppLockSettings(), rules.parse(null))
        assertEquals(AppLockSettings(), rules.parse("[1]"))
        val on = AppLockSettings(on = true, afterMinutes = 5, quickCapture = false)
        assertEquals(on, rules.parse(rules.json(on)))
        // A choice that isn't offered rounds down, never up.
        assertEquals(5, rules.parse("{\"on\":true,\"after\":10}").afterMinutes)
        assertEquals(0, rules.json(AppLockSettings(on = true, afterMinutes = 7)).let { rules.parse(it).afterMinutes })
        assertEquals(listOf(0, 1, 5, 15), AppLockSettings.AFTER_CHOICES)
        assertEquals("privacy.appLock", AppLockSettings.KEY)
    }

    @Test
    fun itLocksOnStartAndAfterTheTimeAway() {
        assertFalse(rules.locksOnReturn(AppLockSettings(), null, 0))
        val now = AppLockSettings(on = true)
        assertTrue(rules.locksOnReturn(now, null, 0))
        assertTrue(rules.locksOnReturn(now, 1_000, 1_000))
        val one = now.copy(afterMinutes = 1)
        assertFalse(rules.locksOnReturn(one, 0, 59_999))
        assertTrue(rules.locksOnReturn(one, 0, 60_000))
        // A clock that went back locks.
        assertTrue(rules.locksOnReturn(one, 10_000, 5_000))
        assertTrue(rules.hidesInAppSwitcher(AppLockSettings(), lockedNotebookOpen = true))
        assertFalse(rules.hidesInAppSwitcher(AppLockSettings(), lockedNotebookOpen = false))
        assertFalse(rules.capturesWhileLocked(now.copy(quickCapture = false)))
    }

    @Test
    fun theControllerLocksWhenItComesBackLate() {
        val prefs = FakePrefs()
        val controller = AppLockController(prefs, rules)
        assertFalse(controller.locked)
        controller.save(AppLockSettings(on = true, afterMinutes = 1))
        assertTrue(prefs.getString(AppLockSettings.KEY, null)!!.contains("\"on\":true"))
        controller.left(nowMs = 0)
        controller.returned(nowMs = 30_000)
        assertFalse(controller.locked)
        controller.left(nowMs = 0)
        controller.returned(nowMs = 61_000)
        assertTrue(controller.locked)
        runBlocking { controller.unlock { false } }
        assertTrue(controller.locked)
        runBlocking { controller.unlock { true } }
        assertFalse(controller.locked)
        // A new controller over the same preferences starts locked.
        assertTrue(AppLockController(prefs, rules).locked)
    }

    @Test
    fun theMenuOffersLockOrRemoveLock() {
        val book = lockedNotebook()
        val other = library.createNotebookIn("", "Plain")
        assertEquals(LockMenuEntry.RemoveLock, LockedNotebookText.menuEntry(book, model.status, available = true))
        assertEquals(LockMenuEntry.Lock, LockedNotebookText.menuEntry(other, model.status, available = true))
        assertNull(LockedNotebookText.menuEntry(other, model.status, available = false))
        val note = library.createNote("", "Note")
        assertNull(LockedNotebookText.menuEntry(note, model.status, available = true))
    }

    @Test
    fun aLockedNotebookAsksEachTimeAfterLockNow() = runBlocking {
        val book = lockedNotebook()
        assertTrue(model.open(book))
        assertTrue(checks.isEmpty())
        model.lockNotebooksNow()
        assertTrue(model.mustClose(book.path))
        // A failed check keeps it closed.
        passes = false
        assertFalse(model.open(book))
        assertEquals(listOf(CheckPurpose.OpenNotebook), checks)
        passes = true
        assertTrue(model.open(book))
        assertFalse(model.mustClose(book.path))
    }

    @Test
    fun theSystemCheckKeepsAHiddenTitleOut() = runBlocking {
        val book = lockedNotebook()
        model.lockNotebooksNow()
        model.open(book)
        // The system's prompt shows before anyone is checked, so it doesn't name the notebook.
        assertEquals(listOf<String?>(null), checkedNames)
        model.lockNotebooksNow()
        locks.setShowTitles(true)
        model.open(book)
        assertEquals(listOf(null, "Diary"), checkedNames)
    }

    @Test
    fun aClosedLockedNotebookHidesItsTitleUntilItOpens() = runBlocking {
        val book = lockedNotebook()
        library.markOpened(book.path)
        assertFalse(library.item(book.path).titleHidden)
        model.lockNotebooksNow()
        assertTrue(library.item(book.path).titleHidden)
        assertTrue(library.recent(10).single { it.path == book.path }.titleHidden)
        // Typing its name doesn't find it: that would give the title away.
        assertTrue(library.quickSwitch("Diary", 10).none { it.path == book.path })
        assertFalse(model.status.showLockedTitles)
        model.setShowLockedTitles(true)
        assertTrue(model.status.showLockedTitles)
        assertFalse(library.item(book.path).titleHidden)
        model.setShowLockedTitles(false)
        assertTrue(model.open(book))
        assertFalse(library.item(book.path).titleHidden)
    }

    @Test
    fun theLockedLibraryAsksForThePasswordAndThenOpensWithoutAnotherCheck() = runBlocking {
        val book = lockedNotebook()
        model.lockNow()
        assertFalse(model.open(book))
        assertEquals(EncryptionStep.Unlock(PendingAction.Open(book)), model.step)
        assertTrue(model.unlock(good))
        assertEquals(book, model.takeOpen())
        assertTrue(checks.isEmpty())
        assertEquals(NotebookAccess.Open, model.access(book))
    }

    @Test
    fun removingTheLockAsksThenChecksAndBringsThePlainNotebookBack() = runBlocking {
        val book = lockedNotebook()
        model.lockNotebooksNow()
        // The question comes first and gives no grant.
        model.removeNotebookLock(book)
        assertEquals(EncryptionStep.ConfirmRemoveLock(book), model.step)
        assertTrue(checks.isEmpty())
        passes = false
        model.confirm()
        assertTrue("a failed check removes nothing", book.path in model.status.lockedNotebooks)
        passes = true
        model.removeNotebookLock(book)
        model.confirm()
        assertEquals(EncryptionMessage.LockRemoved, model.takeMessage())
        assertTrue(model.status.lockedNotebooks.isEmpty())
        assertEquals(listOf(CheckPurpose.RemoveLock, CheckPurpose.RemoveLock), checks)
    }

    @Test
    fun aLockThatCantBeReadIsNeverOpen() = runBlocking {
        val book = lockedNotebook()
        model.lockNotebooksNow()
        locks.broken = true
        assertEquals(NotebookAccess.Unknown, model.access(book))
        model.removeNotebookLock(book)
        assertNull(model.step)
        assertEquals(EncryptionMessage.LockUnknown, model.takeMessage())
        assertTrue("nothing was checked or granted", checks.isEmpty())
        locks.broken = false
        assertTrue(book.path in model.status.lockedNotebooks)
        assertEquals(NotebookAccess.Authenticate, model.access(book))
    }

    @Test
    fun aMissingServiceIsUnknownWhenTheBuildHasLocks() = runBlocking {
        val book = lockedNotebook()
        serviceGone = true
        assertEquals(NotebookAccess.Unknown, model.access(book))
        // Not closed: an unknown lock covers the open notebook, so unsaved ink stays in memory.
        assertEquals(OpenNotebookCheck.Cover, model.lockCheck(book.path))
        assertFalse(model.mustClose(book.path))
        serviceGone = false
    }

    @Test
    fun anOpenNotebookWhoseLockCantBeReadIsCoveredNotClosed() = runBlocking {
        val book = lockedNotebook()
        assertTrue(model.open(book))
        locks.broken = true
        val check = model.lockCheck(book.path)
        assertEquals(OpenNotebookCheck.Cover, check)
        model.applyCheck(book.path, check)
        assertTrue(book.path in model.covered)
        // Try again while it still can't be read: still covered, and it says so.
        assertEquals(OpenNotebookCheck.Cover, model.retryCover(book.path))
        assertTrue(book.path in model.covered)
        assertEquals(EncryptionMessage.LockUnknown, model.takeMessage())
        // Readable and open to the person again: the cover goes, nothing closed.
        locks.broken = false
        assertEquals(OpenNotebookCheck.Keep, model.retryCover(book.path))
        assertFalse(book.path in model.covered)
        // Readable and locked: it closes as before.
        model.applyCheck(book.path, OpenNotebookCheck.Cover)
        model.lockNotebooksNow()
        assertEquals(OpenNotebookCheck.Close, model.retryCover(book.path))
        assertFalse(book.path in model.covered)
    }

    @Test
    fun openingWithAnUnknownLockGrantsNothing() = runBlocking {
        val book = lockedNotebook()
        model.lockNotebooksNow()
        locks.broken = true
        assertTrue("the core's own open decides", model.open(book))
        assertTrue("no system check, no grant", checks.isEmpty())
        locks.broken = false
        assertEquals(NotebookAccess.Authenticate, model.access(book))
    }

    @Test
    fun aTitleSettingThatCantBeReadStopsTheCheck() = runBlocking {
        val book = lockedNotebook()
        model.lockNotebooksNow()
        locks.titlesBroken = true
        assertFalse(model.open(book))
        assertEquals(EncryptionMessage.LockUnknown, model.takeMessage())
        assertTrue(checks.isEmpty())
        locks.titlesBroken = false
    }

    @Test
    fun anotherNotebookAtThePathAfterTheRemovalIsNotCertain() = runBlocking {
        val book = lockedNotebook()
        model.lockNotebooksNow()
        checks.clear()
        model.removeNotebookLock(book)
        locks.afterRemove = { swapped = true }
        model.confirm()
        assertEquals(EncryptionMessage.LockNotCertain, model.takeMessage())
        swapped = false
        locks.afterRemove = {}
    }

    @Test
    fun anotherNotebookAtThePathStopsTheRemoval() = runBlocking {
        val book = lockedNotebook()
        model.lockNotebooksNow()
        model.removeNotebookLock(book)
        swapped = true
        model.confirm()
        assertEquals(EncryptionMessage.LockUnknown, model.takeMessage())
        assertTrue("its lock is still there", book.path in model.status.lockedNotebooks)
        swapped = false
    }

    @Test
    fun aLockThatCantBeReadChangesNothingWhenLocking() = runBlocking {
        val book = library.createNotebookIn("", "Plans")
        setUp()
        model.lockNotebook(book)
        locks.broken = true
        model.confirm()
        assertEquals(EncryptionMessage.LockUnknown, model.takeMessage())
        locks.broken = false
        assertFalse(book.path in model.status.lockedNotebooks)
    }

    @Test
    fun lockingNeedsAPasswordFirst() = runBlocking {
        val book = library.createNotebookIn("", "Diary")
        model.lockNotebook(book)
        assertEquals(EncryptionStep.SetUp(PendingAction.Lock(book)), model.step)
        assertTrue(model.setUp(good, good, false))
        // The warning still comes before the lock.
        assertEquals(EncryptionStep.ConfirmLock(book), model.step)
        model.confirm()
        assertTrue(model.status.lockedNotebooks.contains(book.path))
    }

    @Test
    fun pairingAndJoinRequestsWaitForUnlockAndRecheckBeforeAnswering() {
        assertFalse(AppLockGuards.canShowPairingRequest(appLocked = true, hasRequest = true, addDeviceOpen = false))
        assertTrue(AppLockGuards.canShowPairingRequest(appLocked = false, hasRequest = true, addDeviceOpen = false))
        assertFalse(AppLockGuards.canShowPairingRequest(appLocked = false, hasRequest = true, addDeviceOpen = true))
        assertFalse(AppLockGuards.canShowPairingRequest(appLocked = false, hasRequest = false, addDeviceOpen = false))

        assertFalse(AppLockGuards.canAnswerRequest(appLocked = true))
        assertTrue(AppLockGuards.canAnswerRequest(appLocked = false))
    }

    @Test
    fun externalDisplayFollowsTheAppLock() {
        assertFalse(AppLockGuards.canShowExternalDisplay(externalEnabled = true, appLocked = true))
        assertTrue(AppLockGuards.canShowExternalDisplay(externalEnabled = true, appLocked = false))
        assertFalse(AppLockGuards.canShowExternalDisplay(externalEnabled = false, appLocked = false))
    }

    @Test
    fun exportsDeferredWhileLockedRunOnlyAfterUnlock() {
        val prefs = FakePrefs()
        val controller = AppLockController(prefs, rules)
        controller.save(AppLockSettings(on = true, afterMinutes = 0))
        controller.left(nowMs = 0)
        controller.returned(nowMs = 1_000)
        assertTrue(controller.locked)

        val ran = mutableListOf<String>()
        assertFalse(controller.runOrDeferWhileLocked { ran += "pdf" })
        assertFalse(controller.runOrDeferWhileLocked { ran += "zip" })
        assertTrue(ran.isEmpty())
        assertEquals(0, controller.flushDeferredIfUnlocked())
        assertTrue(ran.isEmpty())

        runBlocking { controller.unlock { true } }
        assertFalse(controller.locked)
        assertEquals(2, controller.flushDeferredIfUnlocked())
        assertEquals(listOf("pdf", "zip"), ran)

        // When already unlocked, an export launches immediately.
        assertTrue(controller.runOrDeferWhileLocked { ran += "png" })
        assertEquals(listOf("pdf", "zip", "png"), ran)
    }

    @Test
    fun reLockingMidFlushKeepsRemainingDeferredExportsHeld() {
        val prefs = FakePrefs()
        val controller = AppLockController(prefs, rules)
        controller.save(AppLockSettings(on = true, afterMinutes = 0))
        controller.left(nowMs = 0)
        controller.returned(nowMs = 1_000)
        assertTrue(controller.locked)

        val ran = mutableListOf<String>()
        controller.runOrDeferWhileLocked {
            ran += "first"
            controller.left(nowMs = 2_000)
            controller.returned(nowMs = 3_000)
        }
        controller.runOrDeferWhileLocked { ran += "second" }

        runBlocking { controller.unlock { true } }
        assertEquals(1, controller.flushDeferredIfUnlocked())
        assertEquals(listOf("first"), ran)
        assertTrue(controller.locked)

        runBlocking { controller.unlock { true } }
        assertEquals(1, controller.flushDeferredIfUnlocked())
        assertEquals(listOf("first", "second"), ran)
    }

    @Test
    fun everyOverlayWindowRespectsLocalAppLocked() {
        val mainDir = java.io.File("src/main/java")
        val inkWindows = java.io.File(mainDir, "org/inkstead/app/design/InkWindows.kt").readText()
        assertTrue(inkWindows.contains("val LocalAppLocked"))
        val windowFns = listOf("fun InkAlertDialog(", "fun InkDialog(", "fun InkBottomSheet(", "fun InkDropdownMenu(")
        for (fn in windowFns) {
            val start = inkWindows.indexOf(fn)
            assertTrue("Missing $fn in InkWindows.kt", start >= 0)
            val body = inkWindows.substring(start, (start + 900).coerceAtMost(inkWindows.length))
            assertTrue("$fn must check LocalAppLocked", body.contains("LocalAppLocked.current"))
        }

        val rawPopup = Regex("""\bPopup\(""")
        val unguarded = mainDir.walkTopDown()
            .filter { it.isFile && it.extension == "kt" }
            .filter { file ->
                val text = file.readText()
                rawPopup.containsMatchIn(text) && !text.contains("LocalAppLocked")
            }
            .map { it.path }
            .toList()
        assertTrue("Raw Popup windows must guard against LocalAppLocked: $unguarded", unguarded.isEmpty())
    }
}

/** In-memory SharedPreferences for the controller. */
internal class FakePrefs : android.content.SharedPreferences {
    private val values = mutableMapOf<String, Any?>()

    override fun getAll(): MutableMap<String, *> = values
    override fun getString(key: String, defValue: String?): String? = values[key] as? String ?: defValue
    override fun getStringSet(key: String, defValues: MutableSet<String>?): MutableSet<String>? = defValues
    override fun getInt(key: String, defValue: Int): Int = defValue
    override fun getLong(key: String, defValue: Long): Long = defValue
    override fun getFloat(key: String, defValue: Float): Float = defValue
    override fun getBoolean(key: String, defValue: Boolean): Boolean = defValue
    override fun contains(key: String): Boolean = key in values
    override fun registerOnSharedPreferenceChangeListener(listener: android.content.SharedPreferences.OnSharedPreferenceChangeListener?) = Unit
    override fun unregisterOnSharedPreferenceChangeListener(listener: android.content.SharedPreferences.OnSharedPreferenceChangeListener?) = Unit

    override fun edit(): android.content.SharedPreferences.Editor = object : android.content.SharedPreferences.Editor {
        override fun putString(key: String, value: String?): android.content.SharedPreferences.Editor {
            values[key] = value
            return this
        }
        override fun putStringSet(key: String, values: MutableSet<String>?) = this
        override fun putInt(key: String, value: Int) = this
        override fun putLong(key: String, value: Long) = this
        override fun putFloat(key: String, value: Float) = this
        override fun putBoolean(key: String, value: Boolean) = this
        override fun remove(key: String): android.content.SharedPreferences.Editor {
            values.remove(key)
            return this
        }
        override fun clear(): android.content.SharedPreferences.Editor {
            values.clear()
            return this
        }
        override fun commit() = true
        override fun apply() = Unit
    }
}
