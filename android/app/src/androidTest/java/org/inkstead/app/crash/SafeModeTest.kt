// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.crash

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.lumen.LumenTestTheme
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Safe mode after two early crashes in a row (PLT-14), with the real core. Each "launch" runs
 * what Application.onCreate runs (catchCrashes, then start) and then dies of an injected
 * exception through the app's own handler, which writes the pending file as in a real crash.
 * Only the system's handler behind it, which would end the process and this test with it, is
 * replaced by one that does nothing. The third launch opens in safe mode with the prompt.
 */
@RunWith(AndroidJUnit4::class)
class SafeModeTest {
    @get:Rule
    val compose = createComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val app = instrumentation.targetContext.applicationContext
    private var system: Thread.UncaughtExceptionHandler? = null

    @Before
    fun setUp() {
        assumeTrue("needs the core (scripts/build-core.sh)", CrashBridge.support != null)
        system = Thread.getDefaultUncaughtExceptionHandler()
        CrashCenter.folder(app).deleteRecursively()
    }

    @After
    fun tearDown() {
        Thread.setDefaultUncaughtExceptionHandler(system)
        CrashCenter.folder(app).deleteRecursively()
        SafeMode.active = false
        CrashCenter.promptDue = false
        CrashCenter.safeModeShown = false
    }

    private fun launch() {
        Thread.setDefaultUncaughtExceptionHandler { _, _ -> }
        CrashCenter.catchCrashes(app)
        CrashCenter.start(app)
    }

    private fun crash() {
        val main = Thread { throw IllegalStateException("injected early crash") }
        main.start()
        main.join()
    }

    @Test
    fun twoEarlyCrashesInARowStartSafeModeWithThePrompt() {
        launch()
        assertFalse(SafeMode.active)
        crash()
        launch()
        assertFalse("one early crash is not enough", SafeMode.active)
        crash()
        launch()
        assertTrue("safe mode after two", SafeMode.active)
        assertEquals(2, CrashCenter.service!!.reports().count { it.kind == "kotlin-exception" && it.early })

        instrumentation.waitForIdleSync()
        compose.setContent { LumenTestTheme { CrashPromptGate() } }
        compose.onNodeWithText(app.getString(R.string.crash_prompt_safe_mode)).assertIsDisplayed()
        compose.onNodeWithTag("crashSend").assertIsDisplayed()
        compose.onNodeWithTag("crashNotNow").performClick()
        compose.waitForIdle()
        assertFalse(CrashCenter.promptDue)
    }

    @Test
    fun aCorePanicNamesTheCoreLibraryByItsBuildId() {
        launch()
        runCatching { CrashBridge.support!!.testPanic() }
        val service = CrashCenter.service!!
        val panic = service.reports().first { it.kind == "rust-panic" }
        val event = org.json.JSONObject(service.view(panic.id))
        val images = event.getJSONObject("debug_meta").getJSONArray("images")
        val core = (0 until images.length()).map { images.getJSONObject(it) }
            .first { it.getString("code_file") == "libinkstead_ffi.so" }
        assertEquals("elf", core.getString("type"))
        assertTrue(core.getString("code_id").matches(Regex("[0-9a-f]{40}")))
        assertTrue(core.getString("image_addr") != "0x0")
        android.util.Log.i("SafeModeTest", "core image ${core}")
    }
}
