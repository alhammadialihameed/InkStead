// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.settings

import org.inkstead.app.lumen.lumenTestSettings
import android.os.SystemClock
import androidx.compose.material3.Text
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.runBlocking
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.AppLockGate
import org.inkstead.app.encryption.AppLockSettings
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.testing.ContentFragmentActivity
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The Lumen lock cover (LumenArea.Settings), through the real AppLockGate in a FragmentActivity: the Lumen Arch tile and
 * Unlock, Quick note only when a capture is allowed while locked, and the cover stays until the check passes. The same applies after an upgrade.
 */
@RunWith(AndroidJUnit4::class)
class LumenLockCoverTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private val lock get() = AppLockController.of(context)
    private lateinit var before: AppLockSettings
    private var scenario: ActivityScenario<ContentFragmentActivity>? = null

    @Before
    fun keep() {
        before = lock.settings
    }

    @After
    fun putBack() {
        runCatching { unlock() }
        onMain { lock.save(before) }
        scenario?.close()
        ContentFragmentActivity.content = {}
    }

    private fun onMain(block: () -> Unit) = InstrumentationRegistry.getInstrumentation().runOnMainSync(block)

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun waitForTag(tag: String) = compose.waitUntil(10_000) { exists(tag) }

    /** As the system check passing; tried again while the gate's own check is still out (as ExportLockTest does). */
    private fun unlock() {
        val end = SystemClock.uptimeMillis() + 10_000
        while (lock.locked) {
            assertTrue("The app stays locked", SystemClock.uptimeMillis() < end)
            onMain { runBlocking { lock.unlock { true } } }
            SystemClock.sleep(100)
        }
    }

    private fun settings(cleanInstall: Boolean): AppSettings = lumenTestSettings(cleanInstall)

    /** The lock as AppLockGate draws it over [behind], with the Lumen settings flag [lumen]. */
    private fun locked(cleanInstall: Boolean, quickCapture: Boolean) {
        onMain {
            lock.save(AppLockSettings(on = true, afterMinutes = 0, quickCapture = quickCapture))
            val now = System.currentTimeMillis()
            lock.left(now - 1_000)
            lock.returned(now)
        }
        assertTrue(lock.locked)
        val settings = settings(cleanInstall)
        ContentFragmentActivity.content = {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme {
                    Text("Physics notes", Modifier.testTag("behind"))
                    AppLockGate()
                }
            }
        }
        scenario = ActivityScenario.launch(ContentFragmentActivity::class.java)
        waitForTag("appLockScreen")
    }

    @Test
    fun theLumenCoverHasTheArchUnlockAndQuickNoteWhenCapturesAreAllowed() {
        locked(cleanInstall = true, quickCapture = true)
        waitForTag("lumenLockCover")
        assertTrue(exists("lumenLockMark"))
        assertTrue(exists("appLockUnlock"))
        assertTrue("Quick note while captures are allowed", exists("appLockOther-0"))
        // Turning captures off while locked takes Quick note away at once.
        onMain { lock.save(lock.settings.copy(quickCapture = false)) }
        compose.waitUntil(5_000) { !exists("appLockOther-0") }
        assertTrue(lock.locked)
    }

    @Test
    fun theLumenCoverHasNoQuickNoteWhenCapturesWaitForTheUnlock() {
        locked(cleanInstall = true, quickCapture = false)
        waitForTag("lumenLockCover")
        SystemClock.sleep(500)
        assertFalse(exists("appLockOther-0"))
        assertTrue(lock.locked)
    }

    @Test
    fun upgradedLockCoverUsesLumen() {
        locked(cleanInstall = false, quickCapture = true)
        waitForTag("lumenLockCover")
        assertTrue(exists("lumenLockCover"))
        assertTrue(exists("appLockOther-0"))
    }

    @Test
    fun theLumenCoverStaysUntilTheCheckPasses() {
        locked(cleanInstall = true, quickCapture = true)
        waitForTag("lumenLockCover")
        // A failed check leaves it locked.
        onMain { runBlocking { lock.unlock { false } } }
        assertTrue(lock.locked)
        assertTrue(exists("lumenLockCover"))
        unlock()
        compose.waitUntil(5_000) { !exists("appLockScreen") }
        assertEquals(false, lock.locked)
    }
}
