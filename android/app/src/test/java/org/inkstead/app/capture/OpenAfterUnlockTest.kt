// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import org.inkstead.app.ink.StubCore
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** "Open after unlocking": once, in the window that was started for it, and only after every real unlock. */
class OpenAfterUnlockTest {
    private fun locks(device: Boolean?, app: Boolean?, unlocks: Int = 3) =
        CaptureLocks(device, app, allowedOverDevice = true, allowedByApp = true, unlocks = unlocks)

    private val open = locks(device = false, app = false)
    private val appLocked = locks(device = false, app = true)
    private val capture = Captured(StubCore().openLibrary("memory", null).createNote("", "Captured"))

    @Before
    @After
    fun nothingWaits() = OpenAfterUnlock.drop()

    private fun offered(locks: CaptureLocks) {
        val name = OpenAfterUnlock.offer(capture, locks)
        assertNotNull(name)
        OpenAfterUnlock.arrived(name, WINDOW)
        assertTrue(OpenAfterUnlock.waitsIn(WINDOW))
    }

    private fun assertGone(why: String) {
        assertFalse(why, OpenAfterUnlock.waitsIn(WINDOW))
        for (unlocks in 3..5) assertNull(why, OpenAfterUnlock.take(WINDOW, locks(device = false, app = false, unlocks = unlocks)))
    }

    @Test
    fun withNothingLockedItOpensOnce() {
        offered(open)
        assertNull("not in another window", OpenAfterUnlock.take("other", open))
        assertSame(capture, OpenAfterUnlock.take(WINDOW, open))
        assertGone("only once")
    }

    @Test
    fun itWaitsForInksteadsOwnUnlock() {
        offered(appLocked)
        assertNull(OpenAfterUnlock.take(WINDOW, appLocked))
        assertTrue("it still waits", OpenAfterUnlock.waitsIn(WINDOW))
        assertSame(capture, OpenAfterUnlock.take(WINDOW, open.copy(unlocks = 4)))
        assertGone("only once")
    }

    /** The app's window was away longer than the capture's, so only that one has a due lock. */
    @Test
    fun aLockThatIsOnlyDueInTheAppsWindowComesFirst() {
        offered(open)
        assertNull(OpenAfterUnlock.take(WINDOW, appLocked))
        assertSame(capture, OpenAfterUnlock.take(WINDOW, open.copy(unlocks = 4)))
    }

    @Test
    fun withoutTheRightNumberOfUnlocksItNeverOpens() {
        offered(appLocked)
        assertNull("no unlock was counted", OpenAfterUnlock.take(WINDOW, open))
        assertGone("no unlock was counted")
        offered(appLocked)
        assertNull("unlocked, and locked again", OpenAfterUnlock.take(WINDOW, appLocked.copy(unlocks = 4)))
        assertGone("unlocked, and locked again")
        offered(open)
        assertNull("two unlocks", OpenAfterUnlock.take(WINDOW, open.copy(unlocks = 5)))
        assertGone("two unlocks")
    }

    @Test
    fun theDevicesLockOrOneThatCantBeReadEndsIt() {
        for (now in listOf(locks(true, false), locks(true, true), locks(null, false), locks(false, null), CaptureLocks.UNREADABLE)) {
            assertNull("$now", OpenAfterUnlock.offer(capture, now))
            offered(appLocked)
            assertNull("$now", OpenAfterUnlock.take(WINDOW, now))
            assertGone("$now")
        }
    }

    @Test
    fun onlyTheWindowWithTheRightNameGetsIt() {
        val old = OpenAfterUnlock.offer(capture, open)
        val name = OpenAfterUnlock.offer(capture, open)
        for (wrong in listOf(null, "", "guess", old)) {
            OpenAfterUnlock.arrived(wrong, WINDOW)
            assertFalse("$wrong", OpenAfterUnlock.waitsIn(WINDOW))
            assertNull(OpenAfterUnlock.take(WINDOW, open))
        }
        OpenAfterUnlock.arrived(name, WINDOW)
        assertSame(capture, OpenAfterUnlock.take(WINDOW, open))
        // As after a restart: the window still has the name, but nothing is offered.
        OpenAfterUnlock.arrived(name, WINDOW)
        assertGone("the name alone means nothing")
    }

    @Test
    fun leavingWithoutAnUnlockEndsIt() {
        offered(appLocked)
        OpenAfterUnlock.left("other", checking = false)
        assertTrue(OpenAfterUnlock.waitsIn(WINDOW))
        OpenAfterUnlock.left(WINDOW, checking = false)
        assertGone("left")
    }

    @Test
    fun theDevicesPinScreenIsNotLeaving() {
        offered(appLocked)
        OpenAfterUnlock.left(WINDOW, checking = true)
        OpenAfterUnlock.back(WINDOW, checking = true, locked = true)
        assertEquals(capture, OpenAfterUnlock.take(WINDOW, open.copy(unlocks = 4)))

        offered(appLocked)
        OpenAfterUnlock.left(WINDOW, checking = true)
        // Unlocked before the window was back.
        OpenAfterUnlock.back(WINDOW, checking = false, locked = false)
        assertEquals(capture, OpenAfterUnlock.take(WINDOW, open.copy(unlocks = 4)))

        offered(appLocked)
        OpenAfterUnlock.left(WINDOW, checking = true)
        OpenAfterUnlock.back(WINDOW, checking = false, locked = true)
        assertGone("cancelled")
    }

    private companion object {
        const val WINDOW = "window"
    }
}
