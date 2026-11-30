// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.yield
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
    private val locks = StubAppLock.StubLocks(support.service(library)!!)
    private var checks = mutableListOf<CheckPurpose>()
    private var checkedNames = mutableListOf<String?>()
    private var passes = true
    private val model = EncryptionModel(support, { support.service(library) }, io = Dispatchers.Unconfined, locks = { locks }).also {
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
    fun removingTheLockChecksFirstAndBringsThePlainNotebookBack() = runBlocking {
        val book = lockedNotebook()
        model.lockNotebooksNow()
        passes = false
        model.removeNotebookLock(book)
        assertNull(model.step)
        passes = true
        model.removeNotebookLock(book)
        assertEquals(EncryptionStep.ConfirmRemoveLock(book), model.step)
        model.confirm()
        assertEquals(EncryptionMessage.LockRemoved, model.takeMessage())
        assertTrue(model.status.lockedNotebooks.isEmpty())
        assertEquals(listOf(CheckPurpose.RemoveLock, CheckPurpose.RemoveLock), checks)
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
}

/** In-memory SharedPreferences for the controller. */
private class FakePrefs : android.content.SharedPreferences {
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

    /** LA-1: between leaving and coming back, a lock that is due already counts. */
    @Test
    fun aLockThatIsDueCountsBeforeTheAppComesBack() {
        for ((minutes, due) in listOf(0 to 1_000L, 1 to 61_000L)) {
            val controller = AppLockController(FakePrefs(), rules)
            controller.save(AppLockSettings(on = true, afterMinutes = minutes))
            controller.returned(nowMs = 0)
            assertFalse(controller.isLockedNow(nowMs = due))
            controller.left(nowMs = 0)
            assertFalse("the lock screen isn't up yet", controller.locked)
            if (minutes > 0) assertFalse(controller.isLockedNow(nowMs = 59_999))
            assertTrue(controller.isLockedNow(nowMs = due))
            controller.returned(nowMs = due)
            assertTrue(controller.locked)
            assertTrue(controller.isLockedNow(nowMs = due))
            runBlocking { controller.unlock { true } }
            assertFalse(controller.isLockedNow(nowMs = due))
        }
    }

    @Test
    fun theAppIsAwayOnlyWhenNoWindowIsInFront() {
        val controller = AppLockController(FakePrefs(), rules)
        controller.save(AppLockSettings(on = true, afterMinutes = 0))
        val one = Any()
        val two = Any()
        controller.returned(0, one)
        controller.returned(0, two)
        controller.left(1_000, one)
        assertFalse("the other window is in use", controller.isLockedNow(nowMs = 2_000))
        controller.returned(2_000, one)
        assertFalse(controller.locked)
        controller.left(3_000, one)
        controller.left(4_000, two)
        assertTrue(controller.isLockedNow(nowMs = 4_000))
        // A window that says twice that it left doesn't move the time.
        controller.save(AppLockSettings(on = true, afterMinutes = 1))
        controller.left(60_000, two)
        assertTrue(controller.isLockedNow(nowMs = 64_000))
        controller.returned(64_000, two)
        assertTrue(controller.locked)
    }

    @Test
    fun waitingForTheUnlockFirstWaitsForTheAppToComeBack() = runBlocking {
        val controller = AppLockController(FakePrefs(), rules)
        controller.save(AppLockSettings(on = true, afterMinutes = 0))
        controller.returned()
        controller.awaitUnlock()
        controller.left()
        androidx.compose.runtime.snapshots.Snapshot.sendApplyNotifications()
        val waiting = launch { controller.awaitUnlock() }
        repeat(20) { yield() }
        assertTrue("the lock is due, so it waits", waiting.isActive)
        controller.returned()
        androidx.compose.runtime.snapshots.Snapshot.sendApplyNotifications()
        repeat(20) { yield() }
        assertTrue("back, but locked", waiting.isActive)
        controller.unlock { true }
        androidx.compose.runtime.snapshots.Snapshot.sendApplyNotifications()
        waiting.join()
    }
}
