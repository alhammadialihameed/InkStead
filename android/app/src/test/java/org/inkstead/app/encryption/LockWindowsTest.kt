// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.yield
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Each window has its own time away, and one that has been away too long locks them all. */
class LockWindowsTest {
    private val rules = PlainAppLockRules

    /** A lock after [minutes], with a clock the test sets. */
    private inner class Lock(minutes: Int) {
        var now = 0L
        val controller = AppLockController(FakePrefs(), rules) { now }.also { it.save(AppLockSettings(on = true, afterMinutes = minutes)) }

        fun at(minute: Double): Lock = apply { now = (minute * 60_000).toLong() }
        fun start(vararg windows: String) = apply { windows.forEach { controller.returned(window = it) } }
        fun stop(vararg windows: String) = apply { windows.forEach { controller.left(window = it) } }
        fun turn(window: String) = apply { controller.left(window = window, madeAgain = true) }
        fun close(window: String) = apply { controller.closed(window = window) }
        fun unlock(window: String?) = apply { runBlocking { controller.unlock(window) { true } } }
        val locked get() = controller.locked
        fun due(window: String?) = controller.isLockedNow(window)
    }

    /** AQ-1: a capture that opens and closes in between doesn't put off the main window's lock. */
    @Test
    fun anotherWindowDoesNotPutOffALock() {
        val lock = Lock(5).start("main").at(1.0).stop("main")
        lock.at(3.0).start("capture")
        assertFalse(lock.locked)
        lock.at(4.0).stop("capture").at(6.0)
        assertTrue("main's own time is due", lock.due("main"))
        assertFalse("the capture's isn't", lock.due("capture"))
        lock.start("main")
        assertTrue(lock.locked)
    }

    @Test
    fun repeatingThatDoesNotPutItOffEither() {
        val lock = Lock(5).start("main").at(0.0).stop("main")
        for (i in 1..9) lock.at(i * 0.5).start("capture$i").at(i * 0.5 + 0.1).close("capture$i")
        assertFalse(lock.locked)
        assertTrue(lock.at(5.0).start("main").locked)
    }

    /** LA-9: away for an hour while another window was in use. */
    @Test
    fun aWindowThatWasAwayTooLongLocksThemAll() {
        val lock = Lock(5).start("a", "b").stop("a").at(60.0)
        assertFalse("b is in use", lock.locked)
        assertFalse("and may go on", lock.due("b"))
        assertTrue("a may not", lock.due("a"))
        assertTrue(lock.start("a").locked)
        assertTrue("all of them", lock.due("b"))
    }

    @Test
    fun inEveryOrderAWindowKeepsItsOwnTime() {
        for (first in listOf("a", "b")) {
            val second = if (first == "a") "b" else "a"
            val lock = Lock(5).start("a", "b").at(1.0).stop(first).at(3.0).stop(second)
            // The one that left last comes back first, in time.
            lock.at(5.5).start(second)
            assertFalse("$second was away for 2.5 minutes", lock.locked)
            assertTrue("$first is due", lock.at(6.0).due(first))
            assertTrue(lock.start(first).locked)
        }
    }

    @Test
    fun aSecondStopDoesNotMoveTheTime() {
        val lock = Lock(5).start("a").stop("a").at(4.0).stop("a").at(5.0)
        assertTrue(lock.start("a").locked)
    }

    /** Closing the window that was away, or opening another, doesn't lose a lock that is due. */
    @Test
    fun aClosedWindowDoesNotLoseALockThatIsDue() {
        val closed = Lock(5).start("a").stop("a").close("a").at(6.0)
        assertTrue(closed.due(null))
        assertTrue("a new window", closed.start("new").locked)

        val inFront = Lock(5).start("a").close("a").at(6.0)
        assertTrue("it closed while it was on screen", inFront.start("new").locked)

        val inTime = Lock(5).start("a").stop("a").close("a").at(4.0)
        assertFalse(inTime.start("new").locked)
    }

    @Test
    fun anOldWindowDoesNotKeepTheAppLocked() {
        val lock = Lock(5).start("a", "b").stop("a").at(6.0).close("a")
        assertFalse(lock.locked)
        assertFalse("b goes on", lock.due("b"))
        assertFalse("and so does a new one", lock.start("new").locked)
        // One that never comes back doesn't lock the others.
        val away = Lock(5).start("a", "b").stop("a").at(60.0).start("new")
        assertFalse(away.locked)
    }

    /** AQ-8: a rotation isn't leaving, also with Lock after on Immediately. */
    @Test
    fun aWindowThatIsMadeAgainDidNotLeave() {
        for (minutes in listOf(0, 1)) {
            val lock = Lock(minutes).start("a")
            lock.now += 1_000
            lock.turn("a")
            lock.now += 800
            assertFalse(lock.due("a"))
            assertFalse("$minutes", lock.start("a").locked)
        }
    }

    @Test
    fun oneThatIsNotBackSoonDidLeave() {
        val lock = Lock(0).start("a").turn("a")
        lock.now += LockWindows.BRIEF_MS + 1
        assertTrue(lock.due("a"))
        assertTrue(lock.due(null))
        assertTrue(lock.start("a").locked)
    }

    /** But a rotation doesn't clear a time that had started. */
    @Test
    fun beingMadeAgainDoesNotClearARealTime() {
        val lock = Lock(5).start("a").stop("a").at(6.0).turn("a")
        assertTrue(lock.due("a"))
        assertTrue(lock.start("a").locked)
        val now = Lock(0).start("a").stop("a").turn("a")
        assertTrue(now.start("a").locked)
    }

    /** The device's own PIN screen stops the window. The unlock may come before or after it is back. */
    @Test
    fun theDevicesPinScreenDoesNotLockItAgain() {
        for (unlockFirst in listOf(true, false)) {
            val lock = Lock(0).start("a").stop("a").at(1.0).start("a")
            assertTrue(lock.locked)
            lock.stop("a").at(1.5)
            if (unlockFirst) {
                lock.unlock("a")
                assertFalse(lock.locked)
                lock.now += 300
                lock.start("a")
            } else {
                lock.start("a")
                assertTrue(lock.locked)
                lock.unlock("a")
            }
            assertFalse("unlocked first: $unlockFirst", lock.locked)
            assertFalse(lock.due("a"))
            // Leaving after that locks as always.
            assertTrue(lock.stop("a").at(2.0).start("a").locked)
        }
    }

    @Test
    fun aCancelledCheckUnlocksNothing() {
        val lock = Lock(0).start("a").stop("a").start("a")
        runBlocking { lock.controller.unlock("a") { false } }
        assertTrue(lock.locked)
        assertEquals(0, lock.controller.unlocks)
    }

    /** An unlock starts the time of the windows that are still away again, and only then. */
    @Test
    fun afterAnUnlockTheOtherWindowsStartAgain() {
        val lock = Lock(5).start("a", "b").stop("a", "b").at(6.0).start("a")
        assertTrue(lock.locked)
        lock.at(7.0).unlock("a")
        assertFalse("b was away before the unlock", lock.at(11.0).due("b"))
        assertTrue("b is away for 5 minutes since then", lock.at(12.0).due("b"))
        assertFalse("a is in use", lock.due("a"))
        assertTrue(lock.start("b").locked)

        val immediately = Lock(0).start("a", "b").stop("a", "b").at(1.0).start("a").unlock("a")
        assertTrue("with no delay, b locks when it comes back", immediately.due("b"))
    }

    /** It is told at once, in whichever window it locked, and only when it locks. */
    @Test
    fun everyoneIsToldWhenItLocks() {
        val lock = Lock(5).start("a", "b").stop("a")
        var told = 0
        lock.controller.onLock += { told++ }
        lock.at(2.0).start("a").stop("a")
        assertEquals(0, told)
        lock.at(8.0).start("a")
        assertEquals(1, told)
        lock.stop("b").at(20.0).start("b")
        assertEquals("it was locked already", 1, told)
    }

    @Test
    fun aClockThatGoesBackLocks() {
        val lock = Lock(5).at(10.0).start("a").stop("a").at(9.0)
        assertTrue(lock.due("a"))
        assertTrue(lock.start("a").locked)
    }

    @Test
    fun waitingForTheUnlockWaitsForTheWindowToComeBackFirst() = runBlocking {
        fun applied() = androidx.compose.runtime.snapshots.Snapshot.sendApplyNotifications()
        val lock = Lock(0).start("a")
        lock.controller.awaitUnlock("a")
        lock.stop("a")
        lock.now += 1
        applied()
        val waiting = launch { lock.controller.awaitUnlock("a") }
        repeat(20) { yield() }
        assertTrue("the lock is due", waiting.isActive)
        lock.start("a")
        applied()
        repeat(20) { yield() }
        assertTrue("it is back, but locked", waiting.isActive)
        lock.controller.unlock("a") { true }
        applied()
        waiting.join()
    }
}
