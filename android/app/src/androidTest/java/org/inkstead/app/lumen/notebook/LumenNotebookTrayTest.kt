// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.performCustomAccessibilityActionWithLabel
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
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
import org.junit.Assert.assertFalse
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

    /** [blank] leaves out the stub canvas, which puts a text box and a drawn rectangle on every page. */
    private fun open(lumen: Boolean, at: LumenTrayDock? = null, blank: Boolean = false) {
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
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = if (blank) null else StubCanvas)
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
        // A tablet has the Inspector in its bar; a phone's bar leaves it to More, so the title has its room.
        if (compose.onAllNodesWithTag("editor.inspector").fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("editor.inspector").performClick()
        } else {
            compose.onNodeWithTag("more").performClick()
            compose.onNodeWithTag("moreInspector").performClick()
        }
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

    private val density: Float get() = compose.activity.resources.displayMetrics.density

    /** Docks the tray through the grip's TalkBack action named by [action] (the same place as a drag there). */
    @OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
    private fun dockBy(action: Int) {
        val label = compose.activity.getString(action)
        compose.onNodeWithTag("lumen.tray.grip").performCustomAccessibilityActionWithLabel(label)
        compose.waitForIdle()
    }

    @Test
    fun thePensStayWholeInsideTheTrayInEveryDock() {
        open(lumen = true, at = LumenTrayDock.Bottom)
        val inset = 4f * density
        listOf(
            R.string.lumen_nb_dock_bottom to "bottom",
            R.string.lumen_nb_dock_top to "top",
            R.string.lumen_nb_dock_left to "left",
            R.string.lumen_nb_dock_right to "right",
        ).forEach { (action, name) ->
            dockBy(action)
            val tray = bounds("lumen.tray")
            val pens = compose.onAllNodesWithTag("lumen.pen", useUnmergedTree = true).fetchSemanticsNodes()
            assertTrue("$name: the tray has its pens", pens.isNotEmpty())
            pens.forEach { node ->
                val pen = node.boundsInWindow
                // Visible pens (a rail scrolls the rest) end at least 4 dp inside the card on every side.
                if (pen.top >= tray.top && pen.bottom <= tray.bottom) {
                    assertTrue(
                        "$name: pen $pen within $tray",
                        pen.left >= tray.left + inset && pen.right <= tray.right - inset &&
                            pen.top >= tray.top + inset && pen.bottom <= tray.bottom - inset,
                    )
                }
            }
        }
    }

    /** Every system gesture exclusion rect of the window's views, in window pixels. */
    private fun exclusionRects(): List<android.graphics.Rect> {
        val out = mutableListOf<android.graphics.Rect>()
        compose.runOnUiThread {
            fun walk(v: android.view.View) {
                val at = IntArray(2).also { v.getLocationInWindow(it) }
                v.systemGestureExclusionRects.forEach { r -> out += android.graphics.Rect(r).apply { offset(at[0], at[1]) } }
                if (v is android.view.ViewGroup) for (i in 0 until v.childCount) walk(v.getChildAt(i))
            }
            walk(compose.activity.window.decorView)
        }
        return out
    }

    @Test
    fun theGripKeepsTheSystemBackGestureOffIt() {
        open(lumen = true, at = LumenTrayDock.Bottom)
        listOf(R.string.lumen_nb_dock_bottom, R.string.lumen_nb_dock_right, R.string.lumen_nb_dock_left).forEach { action ->
            dockBy(action)
            val grip = bounds("lumen.tray.grip")
            val rects = exclusionRects()
            assertTrue(
                "the grip $grip is in an exclusion rect: $rects",
                rects.any { r -> r.left <= grip.left + 1 && r.top <= grip.top + 1 && r.right >= grip.right - 1 && r.bottom >= grip.bottom - 1 },
            )
            // Within Android's 200 dp per edge: the grip's strip only, not the tray.
            assertTrue("only the grip: $rects", rects.all { it.height() <= 200 * density && it.width() <= 200 * density })
        }
    }

    @Test
    fun theFirstHintStaysClearOfTheTray() {
        open(lumen = true, at = LumenTrayDock.Top, blank = true)
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("firstNotebookHint").fetchSemanticsNodes().isNotEmpty() }
        listOf(
            R.string.lumen_nb_dock_top to "top",
            R.string.lumen_nb_dock_right to "right",
            R.string.lumen_nb_dock_left to "left",
            R.string.lumen_nb_dock_bottom to "bottom",
        ).forEach { (action, name) ->
            dockBy(action)
            val tray = bounds("lumen.tray")
            val hint = bounds("firstNotebookHint")
            assertFalse("$name: the hint $hint over the tray $tray", hint.overlaps(tray))
        }
    }

    @Test
    fun theWriteHintStaysClearOfThePagePillAndTheTray() {
        // Earlier tests can already have used the one tip allowed per app session.
        org.inkstead.app.ui.TipSession.app.newOpen()
        open(lumen = true, at = LumenTrayDock.Top)
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("writeHint").fetchSemanticsNodes().isNotEmpty() }
        val hint = bounds("writeHint")
        for (other in listOf("lumen.pagePill", "lumen.tray")) assertFalse("the hint $hint over $other ${bounds(other)}", hint.overlaps(bounds(other)))
    }

    @Test
    fun thePenCardGrowsOutOfTheTray() {
        open(lumen = true, at = LumenTrayDock.Bottom)
        // The stub's saved pens have short names; give them the core's, the ones that did not fit.
        compose.runOnUiThread {
            mapOf(
                "pen-ballpoint-black" to "Black ballpoint",
                "pen-ballpoint-blue" to "Blue ballpoint",
                "pen-ballpoint-red" to "Red ballpoint",
                "pen-fountain-black" to "Black fountain pen",
                "pen-pencil-gray" to "Gray pencil",
                "pen-highlighter-yellow" to "Yellow highlighter",
            ).forEach { (id, name) -> controller.renamePreset(id, name) }
        }
        // The color wheel at the tray's end opens the pen box: the card beside the tray, a phone's too.
        compose.onNodeWithTag("openPenBox").performClick()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("lumen.penCard").fetchSemanticsNodes().isNotEmpty() }
        val card = bounds("lumen.penCard")
        val tray = bounds("lumen.tray")
        val surface = bounds("inkSurface")
        assertFalse("the card $card covers the tray $tray", card.overlaps(tray))
        assertTrue("the card above the tray", card.bottom <= tray.top)
        assertTrue("the card $card on the page area $surface", card.left >= 0f && card.right <= compose.activity.window.decorView.width)
        compose.onNodeWithTag("penBox").assertIsDisplayed()
        // The saved pens' names read whole, in the card's width.
        var names = 0
        while (compose.onAllNodesWithTag("presetName-$names", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()) {
            val layout = penName(names)
            assertFalse("pen name \"${layout.layoutInput.text}\" is cut: ${describe(layout)}", cut(layout))
            names++
        }
        assertTrue("the pen box shows the saved pens", names > 0)
        // The check itself sees a cut name: one too long for its two lines.
        compose.runOnUiThread { controller.renamePreset("pen-ballpoint-black", "Black fountain pen for maps") }
        compose.waitForIdle()
        assertTrue("a name too long is cut: ${describe(penName(0))}", cut(penName(0)))
    }

    private fun penName(index: Int): TextLayoutResult {
        val node = compose.onNodeWithTag("presetName-$index", useUnmergedTree = true).fetchSemanticsNode()
        val layouts = mutableListOf<TextLayoutResult>()
        node.config[SemanticsActions.GetTextLayoutResult].action?.invoke(layouts)
        return layouts.single()
    }

    private fun lines(layout: TextLayoutResult): List<String> {
        val text = layout.layoutInput.text.text
        return (0 until layout.lineCount).map { text.substring(layout.getLineStart(it), layout.getLineEnd(it, visibleEnd = true)) }
    }

    /** Not whole: text missing at the end, or a word broken over the lines. */
    private fun cut(layout: TextLayoutResult): Boolean {
        val words = layout.layoutInput.text.text.split(" ")
        return lines(layout).flatMap { it.trim().split(" ") } != words
    }

    private fun describe(layout: TextLayoutResult) = "${lines(layout)} in ${layout.size}"
}
