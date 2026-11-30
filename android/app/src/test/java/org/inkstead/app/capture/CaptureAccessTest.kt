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
    fun nothingLocked() = LockedCaptures.check(locks(device = false, app = false))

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

    /** A lock with one capture. Returns its session. */
    private fun lockWithACapture(locks: CaptureLocks): Int {
        LockedCaptures.check(locks)
        val session = LockedCaptures.session
        assertTrue(LockedCaptures.add(note("Captured"), session))
        LockedCaptures.check(locks)
        assertEquals(session, LockedCaptures.session)
        assertEquals(1, LockedCaptures.items.size)
        return session
    }

    @Test
    fun everyUnlockAndEveryNewLockEmptiesTheList() {
        val device = locks(device = true, app = false)
        val app = locks(device = false, app = true)
        val both = locks(device = true, app = true)
        val open = locks(device = false, app = false)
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
        val session = lockWithACapture(locks(device = true, app = false))
        LockedCaptures.check(locks(device = true, app = true))
        assertEquals(session, LockedCaptures.session)
        assertEquals(1, LockedCaptures.items.size)
    }

    @Test
    fun aCaptureThatEndsInAnotherLockIsNotListed() {
        val device = locks(device = true, app = false)
        val session = lockWithACapture(device)
        // Unlocked and locked again, with no check in between.
        var told: LibraryItem? = null
        val screen: (LibraryItem?) -> Unit = { told = it }
        LockedCaptures.onDeviceUnlocked += screen
        LockedCaptures.deviceUnlocked()
        LockedCaptures.onDeviceUnlocked -= screen
        assertEquals("Captured", told?.name)
        assertTrue(LockedCaptures.items.isEmpty())
        assertFalse(LockedCaptures.add(note("Late"), session))
        LockedCaptures.check(device)
        assertFalse("not in the next lock either", LockedCaptures.add(note("Late too"), session))
        assertTrue(LockedCaptures.items.isEmpty())
    }
}
