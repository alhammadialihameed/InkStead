// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import android.app.KeyguardManager
import android.content.Context
import android.os.SystemClock
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.runBlocking
import org.inkstead.app.MainActivity
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/**
 * The real MainActivity and the real system events: when a window is made again, when it is away, and after an unlock.
 * The check of the person is left out, so this needs a device without a screen lock. A real PIN, folding and two
 * windows side by side are checked on a device (Before release).
 */
class AppLockWindowsTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context: Context = instrumentation.targetContext
    private val lock get() = AppLockController.of(context)
    private lateinit var before: AppLockSettings
    private var scenario: ActivityScenario<MainActivity>? = null

    @Before
    fun openTheApp() {
        before = lock.settings
        assertFalse("This test needs a device without a screen lock", context.getSystemService(KeyguardManager::class.java).isDeviceSecure)
        unlock()
        instrumentation.runOnMainSync { lock.save(AppLockSettings(on = false)) }
        scenario = ActivityScenario.launch(MainActivity::class.java)
    }

    @After
    fun putBack() {
        runCatching { unlock() }
        instrumentation.runOnMainSync { lock.save(before) }
        scenario?.close()
    }

    private fun lockAfter(minutes: Int) = instrumentation.runOnMainSync { lock.save(AppLockSettings(on = true, afterMinutes = minutes)) }

    private fun unlock() = instrumentation.runOnMainSync { runBlocking { lock.unlock { true } } }

    /** This window's name for the lock. */
    private fun name(): String {
        var name = ""
        scenario!!.onActivity { name = it.windowKey() }
        return name
    }

    @Test
    fun aWindowThatIsMadeAgainIsNotAwayWithAnyChoice() {
        for (minutes in listOf(0, 1, 5, 15)) {
            lockAfter(minutes)
            val name = name()
            scenario!!.recreate()
            assertEquals("the same window", name, name())
            instrumentation.waitForIdleSync()
            assertFalse("$minutes", lock.locked)
            assertFalse("$minutes", lock.isLockedNow(name))
        }
    }

    /** Away for 0, 1 and 4 seconds, with Immediately: each one locks. With a delay, none does. */
    @Test
    fun everyTimeAwayCountsAndNoneIsExtra() {
        for (seconds in listOf(0L, 1L, 4L)) for (minutes in listOf(0, 1, 5, 15)) {
            unlock()
            lockAfter(minutes)
            val name = name()
            scenario!!.moveToState(Lifecycle.State.CREATED)
            SystemClock.sleep(seconds * 1_000)
            assertEquals("due, $minutes min, $seconds s", minutes == 0, lock.isLockedNow(name))
            scenario!!.moveToState(Lifecycle.State.RESUMED)
            assertEquals("locked, $minutes min, $seconds s", minutes == 0, lock.locked)
        }
    }

    @Test
    fun leavingRightAfterItWasMadeAgainCounts() {
        lockAfter(0)
        scenario!!.recreate()
        scenario!!.moveToState(Lifecycle.State.CREATED)
        assertTrue(lock.isLockedNow(name()))
        scenario!!.moveToState(Lifecycle.State.RESUMED)
        assertTrue(lock.locked)
    }

    /** It is made again while it is locked, and after the unlock it stays unlocked: the lock screen doesn't come back. */
    @Test
    fun anUnlockHoldsWhileTheWindowIsOnScreen() {
        lockAfter(0)
        scenario!!.moveToState(Lifecycle.State.CREATED)
        scenario!!.moveToState(Lifecycle.State.RESUMED)
        assertTrue(lock.locked)
        scenario!!.recreate()
        assertTrue("being made again unlocks nothing", lock.locked)
        val unlocks = lock.unlocks
        unlock()
        SystemClock.sleep(2_000)
        assertFalse(lock.locked)
        scenario!!.recreate()
        SystemClock.sleep(1_000)
        assertFalse("no second lock screen", lock.locked)
        assertEquals(unlocks + 1, lock.unlocks)
    }
}
