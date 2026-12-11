// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.NotebookEditorScreen
import org.inkstead.app.editor.SurfaceTouches
import org.inkstead.app.editor.TouchTestSettings
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The Lumen notebook (LumenArea.Notebook) on a device: the pen tray floating in the middle of the page lets the pen
 * write right beside it, just above it and just below it, and stays put; the grip docks and folds it; the inspector
 * opens; with the flag off the editor keeps its classic tray. The stub library has no core store, so the tray's place
 * is the run's own (LumenTrayBridge.fallback); where it lands is still the core's answer when the core is in the build.
 */
@RunWith(AndroidJUnit4::class)
class LumenNotebookTrayTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private val touches by lazy { SurfaceTouches(compose) }

    private val deviceClass: LumenTrayDeviceClass
        get() = LumenTrayDeviceClass.of(InstrumentationRegistry.getInstrumentation().targetContext.resources.configuration.smallestScreenWidthDp)

    private fun open(lumen: Boolean, at: LumenTrayDock? = null) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        TouchTestSettings.reset(context)
        LumenTrayWrites.inline = true
        at?.let { LumenTrayBridge.fallback.setPosition(deviceClass, it) }
        val settings = AppSettings.inMemory()
        settings.lumen.set(LumenArea.Notebook, lumen)
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Tray").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme { NotebookEditorScreen(controller, onBack = {}) }
            }
        }
        compose.waitForIdle()
    }

    @After
    fun tearDown() {
        LumenTrayBridge.fallback.setPosition(deviceClass, LumenTrayDock.Bottom)
        LumenTrayWrites.inline = false
    }

    private fun bounds(tag: String): Rect = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow

    private fun strokes(): Int {
        var n = 0
        compose.runOnUiThread { n = controller.scene.size }
        return n
    }

    /** A stylus line from ([x0], [y0]) to ([x1], [y1]) in window pixels, sent as the system would. */
    private fun penLine(x0: Float, y0: Float, x1: Float, y1: Float) {
        val origin = IntArray(2).also { compose.activity.window.decorView.getLocationOnScreen(it) }
        touches.drag(origin[0] + x0 to origin[1] + y0, origin[0] + x1 to origin[1] + y1, tool = MotionEvent.TOOL_TYPE_STYLUS)
    }

    /** The page's left edge in window pixels: the pen writes nothing on the grey beside the page. */
    private fun pageLeft(): Float = bounds("inkSurface").left + touches.transform().toScreenX(0f)

    /** The page's right edge in window pixels. */
    private fun pageRight(): Float {
        var width = 0f
        compose.runOnUiThread { width = controller.state.pages.firstOrNull()?.width ?: 0f }
        return bounds("inkSurface").left + touches.transform().toScreenX(width)
    }

    @Test
    fun penInputReachesTheCanvasAroundAFloatingTray() {
        open(lumen = true, at = LumenTrayDock.Floating(0.5, 0.5))
        compose.onNodeWithTag("lumen.tray").assertIsDisplayed()
        val tray = bounds("lumen.tray")
        val surface = bounds("inkSurface")
        val gap = 12f * compose.activity.resources.displayMetrics.density
        // The tray sits in the middle of the page, with room on every side.
        assertTrue("tray $tray inside $surface", tray.left > surface.left && tray.right < surface.right && tray.top > surface.top + gap * 3)
        var count = strokes()
        // Beside it, down its whole height, on the side with more page: a tablet has room there; on a phone the tray
        // is as wide as the page, and there is no page beside it to write on.
        val pageLeft = maxOf(surface.left, pageLeft())
        val pageRight = minOf(surface.right, pageRight())
        val left = tray.left - pageLeft
        val right = pageRight - tray.right
        if (maxOf(left, right) >= gap * 3) {
            val x = if (left >= right) (pageLeft + tray.left) / 2 else (tray.right + pageRight) / 2
            penLine(x, tray.top, x, tray.bottom)
            assertEquals("a stroke beside the tray", ++count, strokes())
        }
        // Just above it, along its whole length.
        penLine(tray.left + gap, tray.top - gap, tray.right - gap, tray.top - gap)
        assertEquals("a stroke just above the tray", ++count, strokes())
        // Just below it.
        penLine(tray.left + gap, tray.bottom + gap, tray.right - gap, tray.bottom + gap)
        assertEquals("a stroke just below the tray", ++count, strokes())
        // The tray stayed where it was, still floating.
        assertEquals(tray, bounds("lumen.tray"))
        assertEquals(LumenTrayDock.Floating(0.5, 0.5), LumenTrayBridge.fallback.position(deviceClass))
    }

    @Test
    fun theGripDocksTheTrayAtAnEdgeAndFoldsIt() {
        open(lumen = true, at = LumenTrayDock.Bottom)
        val surface = bounds("inkSurface")
        val grip = bounds("lumen.tray.grip")
        // Drag the grip to the left edge: the core docks the tray there.
        compose.onNodeWithTag("lumen.tray.grip").performTouchInput {
            swipe(center, androidx.compose.ui.geometry.Offset(center.x - (grip.center.x - surface.left) + 4f, center.y - (grip.center.y - surface.center.y)), 400)
        }
        compose.waitForIdle()
        if (LumenTrayBridge.core != null) {
            assertEquals(LumenTrayDock.Left, LumenTrayBridge.fallback.position(deviceClass))
            val tray = bounds("lumen.tray")
            assertTrue("a rail at the left: $tray", tray.height > tray.width && tray.left < surface.left + surface.width / 4)
        }
        // A tap on the grip folds the tray into its tool; a tap on that brings it back.
        compose.onNodeWithTag("lumen.tray.grip").performClick()
        compose.onNodeWithTag("lumen.tray.mini").assertIsDisplayed()
        compose.onNodeWithTag("lumen.tray.mini").performClick()
        compose.onNodeWithTag("lumen.tray.grip").assertIsDisplayed()
    }

    @Test
    fun theInspectorOpensWithPenPageAndInfo() {
        open(lumen = true)
        compose.onNodeWithTag("lumen.titlePill").assertIsDisplayed()
        compose.onNodeWithTag("editor.inspector").performClick()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("inspector.tabs").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("penBox").assertIsDisplayed()
        compose.onNodeWithTag("inspector.page").performClick()
        compose.onNodeWithTag("inspector.pageTab").assertIsDisplayed()
        compose.onNodeWithTag("inspector.info").performClick()
        compose.onNodeWithTag("notebookInfoPanel").assertIsDisplayed()
    }

    @Test
    fun withTheFlagOffTheEditorKeepsItsClassicTray() {
        open(lumen = false)
        compose.onNodeWithTag("toolTray").assertIsDisplayed()
        listOf("lumen.tray", "lumen.titlePill", "editor.inspector").forEach { tag ->
            assertTrue(tag, compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isEmpty())
        }
    }
}
