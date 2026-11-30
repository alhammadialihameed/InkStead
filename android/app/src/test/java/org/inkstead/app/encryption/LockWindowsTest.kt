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

        /** What waits for the end of the system's step, in which it makes a window again. */
        private val afterStep = ArrayList<() -> Unit>()
        val controller = AppLockController(FakePrefs(), rules, clock = { now }, afterStep = { afterStep += it }).also { it.save(AppLockSettings(on = true, afterMinutes = minutes)) }

        fun at(minute: Double): Lock = apply { now = (minute * 60_000).toLong() }
        fun start(vararg windows: String) = apply { windows.forEach { controller.returned(window = it) } }
        fun stop(vararg windows: String) = apply { windows.forEach { controller.left(window = it) } }
        fun turn(window: String) = apply { controller.left(window = window, madeAgain = true) }
        fun endStep() = apply {
            val done = afterStep.toList()
            afterStep.clear()
            done.forEach { it() }
        }
        fun close(window: String) = apply { controller.closed(window = window) }
        fun unlock() = apply { runBlocking { controller.unlock { true } } }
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

    /** AQ-8, LW-2: a rotation isn't leaving, however long the step takes, also with Lock after on Immediately. */
    @Test
    fun aWindowThatIsMadeAgainDidNotLeave() {
        for (minutes in listOf(0, 1, 5, 15)) for (takes in listOf(0L, 800L, 6_000L)) {
            val lock = Lock(minutes).start("a")
            lock.now += 1_000
            lock.turn("a")
            lock.now += takes
            lock.start("a").endStep()
            assertFalse("$minutes, $takes", lock.locked)
            assertFalse(lock.due("a"))
            // It's on screen as before, so leaving after that counts as always.
            lock.stop("a")
            lock.now += minutes * 60_000L
            assertTrue("$minutes, $takes", lock.start("a").locked)
        }
    }

    /** When the step is over and it isn't back, it left when it stopped. Not a single second is extra. */
    @Test
    fun oneThatIsNotBackWhenTheStepEndsDidLeave() {
        for (seconds in listOf(0L, 1L, 4L, 6L)) {
            val immediately = Lock(0).start("a").turn("a").endStep()
            immediately.now += seconds * 1_000
            assertTrue("$seconds", immediately.due("a"))
            assertTrue("$seconds", immediately.due(null))
            assertTrue("$seconds", immediately.start("a").locked)
        }
        val lock = Lock(5).start("a").turn("a").at(1.0).endStep()
        assertFalse(lock.at(4.9).due("a"))
        assertTrue("from when it stopped, not from when the step ended", lock.at(5.0).start("a").locked)
    }

    /** Home right after a rotation, and a rotation while another window is on screen. */
    @Test
    fun leavingRightAfterARotationCounts() {
        val home = Lock(0).start("a").turn("a").start("a").stop("a").endStep()
        assertTrue(home.due("a"))
        assertTrue(home.start("a").locked)

        val two = Lock(0).start("a", "b").turn("a").endStep()
        assertFalse("b is on screen", two.due("b"))
        assertTrue("a isn't", two.due("a"))
        assertTrue(two.start("a").locked)
    }

    @Test
    fun oneThatClosesWhileItIsMadeAgainKeepsItsTime() {
        val lock = Lock(5).start("a").turn("a").at(1.0).close("a").endStep()
        assertFalse(lock.at(4.9).due(null))
        assertTrue(lock.at(5.0).start("new").locked)
    }

    /** A rotation or fold doesn't clear a time that had started, also while it's away. */
    @Test
    fun beingMadeAgainDoesNotClearARealTime() {
        val lock = Lock(5).start("a").stop("a").at(6.0).turn("a").endStep()
        assertTrue(lock.due("a"))
        assertTrue(lock.start("a").locked)
        val sameStep = Lock(5).start("a").stop("a").at(6.0).turn("a").start("a")
        assertTrue(sameStep.locked)
        assertTrue(Lock(0).start("a").stop("a").turn("a").start("a").locked)
    }

    /** Without a signal that the step ended, it counts as away at once. */
    @Test
    fun withoutTheSystemsSignalItCountsAsAway() {
        val controller = AppLockController(FakePrefs(), rules, clock = { 0L })
        controller.save(AppLockSettings(on = true, afterMinutes = 0))
        controller.returned(window = "a")
        controller.left(window = "a", madeAgain = true)
        assertTrue(controller.isLockedNow("a"))
        controller.returned(window = "a")
        assertTrue(controller.locked)
    }

    /** Back from the device's own PIN screen before the unlock comes in: the window is on screen, so it stays unlocked. */
    @Test
    fun anUnlockInAWindowThatIsBackKeepsItUnlocked() {
        val lock = Lock(0).start("a").stop("a").at(1.0).start("a")
        assertTrue(lock.locked)
        lock.stop("a").at(1.5).start("a").unlock()
        assertFalse(lock.locked)
        assertFalse(lock.due("a"))
        assertTrue("leaving after that locks as always", lock.stop("a").at(2.0).start("a").locked)
    }

    /** LW-2: an unlock gives no extra time, whichever window is away and however short that is. */
    @Test
    fun afterAnUnlockAWindowThatIsStillAwayHasNoExtraTime() {
        for (seconds in listOf(0L, 1L, 4L)) {
            val immediately = Lock(0).start("a", "b").stop("a", "b").at(1.0).start("a").unlock()
            assertFalse(immediately.locked)
            immediately.now += seconds * 1_000
            assertTrue("b after $seconds s", immediately.due("b"))
            assertTrue("all of them lock", immediately.start("b").locked)
            assertTrue(immediately.due("a"))
        }
        for (minutes in listOf(1, 5, 15)) for (over in listOf(false, true)) {
            val lock = Lock(minutes).start("a", "b").stop("a", "b").at(20.0).start("a").unlock()
            lock.now += minutes * 60_000L - if (over) 0 else 1
            assertTrue("$minutes, over: $over", lock.start("b").locked == over)
        }
    }

    /** An unlock that comes in while its own window is away: the time starts then, as for any other window. */
    @Test
    fun anUnlockWhileItsOwnWindowIsAwayGivesNoExtraTimeEither() {
        val immediately = Lock(0).start("a").stop("a").start("a").stop("a").unlock()
        assertFalse(immediately.locked)
        assertTrue(immediately.start("a").locked)
        val lock = Lock(1).start("a").stop("a").at(1.0).start("a").stop("a").at(2.0).unlock()
        lock.now += 4_000
        assertFalse(lock.start("a").locked)
    }

    @Test
    fun aCancelledCheckUnlocksNothing() {
        val lock = Lock(0).start("a").stop("a").start("a")
        runBlocking { lock.controller.unlock { false } }
        assertTrue(lock.locked)
        assertEquals(0, lock.controller.unlocks)
    }

    /** An unlock starts the time of the windows that are still away again, and only then. */
    @Test
    fun afterAnUnlockTheOtherWindowsStartAgain() {
        val lock = Lock(5).start("a", "b").stop("a", "b").at(6.0).start("a")
        assertTrue(lock.locked)
        lock.at(7.0).unlock()
        assertFalse("b was away before the unlock", lock.at(11.0).due("b"))
        assertTrue("b is away for 5 minutes since then", lock.at(12.0).due("b"))
        assertFalse("a is in use", lock.due("a"))
        assertTrue(lock.start("b").locked)

        val immediately = Lock(0).start("a", "b").stop("a", "b").at(1.0).start("a").unlock()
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
        lock.controller.unlock { true }
        applied()
        waiting.join()
    }
}
