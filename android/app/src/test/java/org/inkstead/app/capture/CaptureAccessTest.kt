// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.AppLockSettings
import org.inkstead.app.encryption.FakePrefs
import org.inkstead.app.encryption.PlainAppLockRules
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.LibraryItem
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** What quick capture may show, and which captures belong to this lock. The real locks are tested on a device. */
class CaptureAccessTest {
    private fun locks(device: Boolean?, app: Boolean?, overDevice: Boolean = true, byApp: Boolean = true, unlocks: Int = 0) =
        CaptureLocks(device, app, overDevice, byApp, unlocks)

    private val library = StubCore().openLibrary("memory", null)
    private fun note(name: String): LibraryItem = library.createNote("", name)

    @Before
    @After
    fun nothingLocked() {
        for (screen in listOf(SCREEN, "second", "third")) LockedCaptures.hidden(screen, madeAgain = false)
        LockedCaptures.forgetAll()
        LockedCaptures.check(locks(device = false, app = false))
    }

    @Test
    fun onlyWithNothingLockedIsItTheFullEditor() {
        assertEquals(CaptureAccess.Full, locks(device = false, app = false).access)
        assertEquals(CaptureAccess.Full, locks(device = false, app = false, overDevice = false).access)
        for ((device, app) in listOf(true to false, false to true, true to true)) {
            assertEquals("$device $app", CaptureAccess.Limited, locks(device, app).access)
        }
    }

    @Test
    fun theSettingsStopIt() {
        assertEquals(CaptureAccess.Refused, locks(device = true, app = false, overDevice = false).access)
        assertEquals(CaptureAccess.Refused, locks(device = true, app = true, overDevice = false).access)
        for (device in listOf(true, false)) for (app in listOf(true, false)) {
            assertEquals(CaptureAccess.Refused, locks(device, app, byApp = false).access)
        }
    }

    @Test
    fun aLockThatCantBeReadRefuses() {
        assertEquals(CaptureAccess.Refused, CaptureLocks.UNREADABLE.access)
        for (known in listOf(true, false)) {
            assertEquals(CaptureAccess.Refused, locks(device = null, app = known).access)
            assertEquals(CaptureAccess.Refused, locks(device = known, app = null).access)
        }
    }

    @Test
    fun aLockThatIsDueCountsAndUnlocksAreCounted() {
        val controller = AppLockController(FakePrefs(), PlainAppLockRules)
        controller.save(AppLockSettings(on = true, afterMinutes = 1))
        controller.returned(nowMs = 0)
        controller.left(nowMs = 0)
        assertFalse(controller.isLockedNow(nowMs = 59_999))
        assertTrue(controller.isLockedNow(nowMs = 60_000))
        assertFalse("the lock screen isn't there yet", controller.locked)
        controller.returned(nowMs = 60_000)
        assertEquals(0, controller.unlocks)
        kotlinx.coroutines.runBlocking {
            controller.unlock { false }
            assertEquals(0, controller.unlocks)
            controller.unlock { true }
        }
        assertEquals(1, controller.unlocks)
    }

    /** A lock with one capture, made in a screen that is there. Returns its session. */
    private fun lockWithACapture(locks: CaptureLocks, screen: String = SCREEN): String {
        LockedCaptures.check(locks)
        LockedCaptures.shown(screen)
        val session = LockedCaptures.session
        assertTrue(LockedCaptures.add(Captured(note("Captured")), session, screen))
        LockedCaptures.check(locks)
        assertEquals(session, LockedCaptures.session)
        assertEquals(1, LockedCaptures.items.size)
        return session
    }

    private val device = locks(device = true, app = false)
    private val app = locks(device = false, app = true)
    private val both = locks(device = true, app = true)
    private val open = locks(device = false, app = false)

    @Test
    fun everyUnlockAndEveryNewLockEmptiesTheList() {
        for ((before, after) in listOf(
            device to open, app to open, both to open, both to device, both to app,
            app to both, device to app, app to app.copy(unlocks = 1), both to both.copy(unlocks = 1),
            device to CaptureLocks.UNREADABLE, app to app.copy(allowedByApp = false),
        )) {
            nothingLocked()
            val session = lockWithACapture(before)
            LockedCaptures.check(after)
            assertTrue("$before to $after", LockedCaptures.items.isEmpty())
            assertNotEquals("$before to $after", session, LockedCaptures.session)
        }
    }

    @Test
    fun inksteadsLockComingOnWhileTheDeviceStaysLockedIsTheSameLock() {
        val session = lockWithACapture(device)
        LockedCaptures.check(both)
        assertEquals(session, LockedCaptures.session)
        assertEquals(1, LockedCaptures.items.size)
    }

    /** The same locks before and after, and no message: an unlock in between can't be ruled out. */
    @Test
    fun whenNoLimitedScreenStaysTheListStartsOver() {
        val session = lockWithACapture(device)
        LockedCaptures.hidden(SCREEN, madeAgain = false)
        assertTrue("at once, not at the next check", LockedCaptures.items.isEmpty())
        LockedCaptures.shown(SCREEN)
        LockedCaptures.check(device)
        assertNotEquals(session, LockedCaptures.session)
    }

    @Test
    fun aSecondScreenDoesNotEndTheLockOfTheFirst() {
        val session = lockWithACapture(device)
        LockedCaptures.check(device)
        LockedCaptures.shown("second")
        LockedCaptures.hidden("second", madeAgain = false)
        LockedCaptures.check(device)
        assertEquals(session, LockedCaptures.session)
        // One that was never on screen doesn't count either.
        LockedCaptures.hidden("third", madeAgain = false)
        assertEquals(1, LockedCaptures.items.size)
    }

    @Test
    fun aScreenThatIsMadeAgainKeepsTheListOnlyInThatStep() {
        val session = lockWithACapture(device)
        var endStep = {}
        LockedCaptures.hidden(SCREEN, madeAgain = true) { endStep = it }
        // The new screen reads the locks, starts, and then the step is over.
        LockedCaptures.check(device)
        LockedCaptures.shown(SCREEN)
        endStep()
        LockedCaptures.check(device)
        assertEquals(session, LockedCaptures.session)
        assertEquals(1, LockedCaptures.items.size)

        LockedCaptures.hidden(SCREEN, madeAgain = true) { endStep = it }
        endStep()
        assertTrue("it isn't back when the step ends", LockedCaptures.items.isEmpty())
        assertNotEquals(session, LockedCaptures.session)
    }

    @Test
    fun anUnlockWhileAScreenIsMadeAgainStillEmptiesTheList() {
        val session = lockWithACapture(device)
        LockedCaptures.hidden(SCREEN, madeAgain = true) { }
        LockedCaptures.check(open)
        assertTrue(LockedCaptures.items.isEmpty())
        assertNotEquals(session, LockedCaptures.session)
    }

    @Test
    fun aCaptureThatEndsInAnotherLockIsNotListed() {
        val session = lockWithACapture(device)
        LockedCaptures.hidden(SCREEN, madeAgain = false)
        LockedCaptures.shown(SCREEN)
        LockedCaptures.check(device)
        assertFalse(LockedCaptures.add(Captured(note("Late")), session, SCREEN))
        assertTrue(LockedCaptures.items.isEmpty())
        LockedCaptures.check(open)
        assertFalse("nor with nothing locked", LockedCaptures.add(Captured(note("Late too")), LockedCaptures.session, SCREEN))
    }

    @Test
    fun onlyTheLastCaptureOpensOnceInItsOwnScreenAfterTheUnlock() {
        val session = lockWithACapture(device)
        val last = Captured(note("Last"))
        assertTrue(LockedCaptures.add(last, session, SCREEN))
        assertNull("the device is still locked", LockedCaptures.takeUnlocked(SCREEN))
        // A check empties the list before any message about the unlock.
        LockedCaptures.check(open)
        assertTrue(LockedCaptures.items.isEmpty())
        assertNull("not in another screen", LockedCaptures.takeUnlocked("second"))
        assertSame(last, LockedCaptures.takeUnlocked(SCREEN))
        assertNull("only once", LockedCaptures.takeUnlocked(SCREEN))
    }

    @Test
    fun itStillOpensWhenTheScreenWasOffBeforeTheUnlock() {
        lockWithACapture(device)
        LockedCaptures.hidden(SCREEN, madeAgain = false)
        assertTrue(LockedCaptures.waitsToOpen(SCREEN))
        LockedCaptures.check(app)
        assertEquals("Captured", LockedCaptures.takeUnlocked(SCREEN)?.item?.name)
    }

    @Test
    fun aNewLockAClosedScreenOrAnUnreadableLockOpensNothing() {
        val ends = listOf<Pair<String, () -> Unit>>(
            "a new lock" to { LockedCaptures.check(open); LockedCaptures.check(device) },
            "closed" to { LockedCaptures.forget(SCREEN) },
            "a new capture" to { LockedCaptures.forgetAll() },
            "unreadable" to { LockedCaptures.check(CaptureLocks.UNREADABLE) },
        )
        for ((what, end) in ends) {
            nothingLocked()
            lockWithACapture(device)
            end()
            LockedCaptures.check(open)
            assertNull(what, LockedCaptures.takeUnlocked(SCREEN))
        }
        // Only Inkstead was locked: there is no unlock of the device to open it after.
        nothingLocked()
        lockWithACapture(app)
        LockedCaptures.check(open)
        assertNull(LockedCaptures.takeUnlocked(SCREEN))
    }

    @Test
    fun onlyItsOwnTextOrAnEmptyNewNoteIsItsOwn() {
        val item = note("Monday 9.41")
        val new = Captured(item)
        for (own in listOf("", "\n", "# Monday 9.41\n", "# Monday 9.41")) assertTrue(own, new.isOwnText(own))
        assertTrue("its file has a number", Captured(item.copy(name = "Monday 9.41 (2)")).isOwnText("# Monday 9.41\n"))
        assertTrue("its file has a number", Captured(item.copy(name = "Monday 9.41 2")).isOwnText("# Monday 9.41\n"))
        for (other in listOf("CANARY-TEXT", "# CANARY-TEXT\n", "# Monday 9.41\nCANARY-TEXT", "# Monday 9.41\n\n", "# ", "Monday 9.41", "# Monday 9x41\n")) {
            assertFalse(other, new.isOwnText(other))
        }
        new.text = "Written here"
        assertTrue(new.isOwnText("Written here"))
        for (other in listOf("", "# Monday 9.41\n", "Written here and CANARY-TEXT")) assertFalse(other, new.isOwnText(other))
    }

    @Test
    fun onlyTheStrokesFromHereAreItsOwn() {
        val capture = Captured(note("Any"))
        assertTrue(capture.isOwnInk(1, emptyList()))
        assertFalse("ink from elsewhere", capture.isOwnInk(1, listOf("a")))
        assertFalse("another page", capture.isOwnInk(2, emptyList()))
        assertFalse(capture.isOwnInk(0, emptyList()))
    }

    @Test
    fun aChangedOrReplacedNoteIsNotTheSameOne() {
        val item = note("Captured")
        val handle = library.openNote(item.path)
        handle.replace(0, handle.text().length, "Written here")
        handle.save()
        val capture = Captured(item).apply { text = "Written here" }
        assertTrue(capture.isUnchanged(library))
        assertFalse(Captured(item).isUnchanged(library))
        handle.replace(0, 0, "CANARY-TEXT ")
        handle.save()
        assertFalse(capture.isUnchanged(library))
        library.trashItem(item.path)
        assertTrue("a deleted note can't be read", runCatching { capture.isUnchanged(library) }.getOrDefault(false).not())
    }

    private companion object {
        const val SCREEN = "screen"
    }
}
