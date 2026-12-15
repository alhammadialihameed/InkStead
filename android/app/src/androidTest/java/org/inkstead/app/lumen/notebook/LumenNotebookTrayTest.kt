// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import org.inkstead.app.editor.assertAccessibleTray
import org.inkstead.app.lumen.lumenTestSettings
import android.app.UiAutomation
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.performCustomAccessibilityActionWithLabel
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.design.LocalAppLocked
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
import org.junit.AfterClass
import org.junit.BeforeClass
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The Lumen notebook (LumenArea.Notebook) on a device: the pen tray floating in the middle of the page lets the pen
 * write right beside it, just above it and just below it, and stays put; the grip docks and folds it; the inspector
 * opens; upgrades keep the Lumen tray. The stub library has no core store, so the tray's place
 * is the run's own (LumenTrayBridge.fallback); where it lands is still the core's answer when the core is in the build.
 */
@RunWith(AndroidJUnit4::class)
class LumenNotebookTrayTest {
    companion object {
        // The review tablet's natural orientation is landscape. Rotate before launching any activity.
        private val portrait get() = InstrumentationRegistry.getArguments().getString("lumenPortrait") == "true"

        @BeforeClass @JvmStatic
        fun rotateTablet() {
            if (portrait) {
                val runner = InstrumentationRegistry.getInstrumentation()
                check(runner.uiAutomation.setRotation(UiAutomation.ROTATION_FREEZE_90))
                runner.waitForIdleSync()
                val until = android.os.SystemClock.elapsedRealtime() + 8_000
                while (runner.targetContext.resources.configuration.orientation != android.content.res.Configuration.ORIENTATION_PORTRAIT) {
                    check(android.os.SystemClock.elapsedRealtime() < until) { "Tablet did not rotate to portrait" }
                    android.os.SystemClock.sleep(100)
                }
            }
        }

        @AfterClass @JvmStatic
        fun restoreTablet() {
            if (portrait) {
                val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
                try {
                    automation.setRotation(UiAutomation.ROTATION_FREEZE_0)
                } finally {
                    automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
                }
            }
        }
    }

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val locked = mutableStateOf(false)
    private lateinit var controller: EditorController
    private val touches by lazy { SurfaceTouches(compose) }

    private val deviceClass: LumenTrayDeviceClass
        get() = LumenTrayDeviceClass.of(InstrumentationRegistry.getInstrumentation().targetContext.resources.configuration.smallestScreenWidthDp)

    /** [blank] leaves out the stub canvas, which puts a text box and a drawn rectangle on every page. */
    private fun open(cleanInstall: Boolean, at: LumenTrayDock? = null, blank: Boolean = false) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        TouchTestSettings.reset(context)
        LumenTrayWrites.inline = true
        at?.let { LumenTrayBridge.fallback.setPosition(deviceClass, it) }
        val settings = lumenTestSettings(cleanInstall)
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Tray").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = if (blank) null else StubCanvas)
        }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalAppLocked provides locked.value) {
                InksteadTheme { NotebookEditorScreen(controller, onBack = {}) }
            }
        }
        compose.waitForIdle()
    }

    private var library: FlowLibrary? = null
    private var reviewResources: android.content.res.Resources? = null

    /** Exercise the native notebook with saved ink and a non-first page in each writing direction. */
    private fun review(theme: ReadingShot) {
        val shots = InstrumentationRegistry.getArguments().getString("lumenShots") == "true"
        val captureHint = shots && theme == ReadingShot.Light
        if (captureHint) org.inkstead.app.ui.TipSession.app.newOpen()
        val notes = FlowLibrary("lumen-notebook")
        library = notes
        val repo = notes.repository
        val id = repo.createNotebook("Lecture 14 — Thermodynamics").id
        val settings = AppSettings.inMemory().apply {
            if (!captureHint) tips.turnOff()
        }
        compose.runOnIdle {
            controller = repo.openEditor(id)
            repeat(11) { controller.addPage("lined") }
            controller.goToPage(2)
            writeLecture(controller)
            controller.saveAll()
        }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides repo) {
                theme.Theme {
                    reviewResources = androidx.compose.ui.platform.LocalResources.current
                    NotebookEditorScreen(controller, onBack = {})
                }
            }
        }
        compose.waitForIdle()
        assertTrue(strokes() >= 18)
        assertEquals(2, compose.runOnIdle { controller.state.currentIndex })
        fun checkState(name: String) {
            compose.waitForIdle()
            if (shots) {
                // SurfaceView and Compose are separate layers in the system screenshot.
                android.os.SystemClock.sleep(850)
                theme.save("notebook", name)
            }
        }
        dockBy(R.string.lumen_nb_dock_bottom)
        if (captureHint) {
            compose.waitUntil(5_000) { compose.onAllNodesWithTag("writeHint").fetchSemanticsNodes().isNotEmpty() }
            checkState("hint")
            compose.runOnIdle { settings.tips.turnOff() }
            compose.waitUntil(5_000) { compose.onAllNodesWithTag("writeHint").fetchSemanticsNodes().isEmpty() }
        }
        checkState("bottom")
        val favorites = compose.runOnIdle { trayFavorites(controller.state.lastPen, controller.state.presets) }
        favorites.take(2).forEach { compose.onNodeWithTag("lumen.color.$it").performScrollTo().assertIsDisplayed() }
        compose.onNodeWithTag("openPenBox").performScrollTo().assertIsDisplayed()
        compose.onNodeWithTag("editor.fingerDrawing").assertIsDisplayed()
        compose.onNodeWithTag("tool-Fountain").performScrollTo().performClick()
        compose.onNodeWithTag("lumen.penCard").assertIsDisplayed()
        checkState("card")
        compose.onNodeWithTag("lumen.penCard.close").performClick()
        if (shots) {
            compose.runOnIdle { controller.selectTool(EditorTool.Watercolor) }
            compose.onNodeWithTag("tool-Watercolor").performScrollTo().performClick()
            compose.onNodeWithTag("watercolorWetness").assertExists()
            checkState("watercolor")
            compose.onNodeWithTag("lumen.penCard.close").performClick()
            compose.runOnIdle { controller.selectTool(EditorTool.Fountain) }
        }
        compose.onNodeWithTag("lumen.tray.grip").performClick()
        compose.onNodeWithTag("lumen.tray.mini").assertIsDisplayed()
        checkState("folded")
        compose.onNodeWithTag("lumen.tray.mini").performClick()
        dockBy(R.string.lumen_nb_dock_left)
        assertTrue(bounds("lumen.tray").center.x < bounds("inkSurface").center.x)
        checkState("left")
        dockBy(R.string.lumen_nb_dock_right)
        assertTrue(bounds("lumen.tray").center.x > bounds("inkSurface").center.x)
        checkState("right")
        dockBy(R.string.lumen_nb_dock_top)
        assertTrue(bounds("lumen.tray").center.y < bounds("inkSurface").center.y)
        checkState("top")
    }

    @Test fun nativeNotebookLight() = review(ReadingShot.Light)
    @Test fun nativeNotebookDark() = review(ReadingShot.Dark)
    @Test fun nativeNotebookArabic() = review(ReadingShot.Arabic)

    @After
    fun tearDown() {
        LumenTrayBridge.fallback.setPosition(deviceClass, LumenTrayDock.Bottom)
        LumenTrayWrites.inline = false
        library?.let {
            if (::controller.isInitialized) compose.runOnUiThread { controller.close() }
            it.delete()
        }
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
        open(cleanInstall = true, at = LumenTrayDock.Floating(0.5, 0.5))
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
        open(cleanInstall = true, at = LumenTrayDock.Bottom)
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
        open(cleanInstall = true)
        compose.onNodeWithTag("lumen.title").assertIsDisplayed()
        // The inspector remains reachable through More.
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
    fun upgradedNotebookTrayUsesLumen() {
        open(cleanInstall = false)
        compose.assertAccessibleTray()
        compose.onNodeWithTag("toolTray").assertIsDisplayed()
        listOf("lumen.tray", "lumen.title", "tool-Highlighter", "tool-Eraser", "tool-Lasso").forEach { tag ->
            assertTrue(tag, compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty())
        }
    }

    private val density: Float get() = compose.activity.resources.displayMetrics.density

    /** Docks the tray through the grip's TalkBack action named by [action] (the same place as a drag there). */
    @OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
    private fun dockBy(action: Int) {
        val label = (reviewResources ?: compose.activity.resources).getString(action)
        compose.onNodeWithTag("lumen.tray.grip").performCustomAccessibilityActionWithLabel(label)
        compose.waitForIdle()
    }

    @Test
    fun theTrayCropsBarrelsAtItsOuterEdgeInEveryDock() {
        open(cleanInstall = true, at = LumenTrayDock.Bottom)
        val depth = 68f * density
        listOf(
            R.string.lumen_nb_dock_bottom to "bottom",
            R.string.lumen_nb_dock_top to "top",
            R.string.lumen_nb_dock_left to "left",
            R.string.lumen_nb_dock_right to "right",
        ).forEach { (action, name) ->
            dockBy(action)
            val tray = bounds("lumen.tray")
            val vertical = name == "left" || name == "right"
            assertEquals("depth at $name", depth, if (vertical) tray.width else tray.height, 1f)
            compose.onNodeWithTag("tool-Highlighter").performScrollTo()
            val slot = bounds("tool-Highlighter")
            assertEquals("barrel reaches the $name edge", depth, if (vertical) slot.width else slot.height, 1f)
            val target = minOf(slot.width, slot.height)
            assertTrue("48 dp target at $name: $slot", target >= 48 * density - 1)
            compose.onNodeWithTag("lumen.tray.grip").performClick()
            compose.onNodeWithTag("lumen.tray.mini").performClick()
        }
    }

    @Test
    fun fullWidthPaperMapsThePenToBothEdges() {
        open(cleanInstall = true, at = LumenTrayDock.Bottom, blank = true)
        val surface = bounds("inkSurface")
        assertEquals(surface.left, pageLeft(), 1f)
        assertEquals(surface.right, pageRight(), 1f)
        compose.onNodeWithTag("lumen.pagePill").assertDoesNotExist()
        val y = surface.top + 60f * density
        val from = surface.left + 8f * density
        val to = surface.right - 8f * density
        penLine(from, y, to, y)
        val stroke = compose.runOnIdle { controller.scene.strokes().single().bbox }
        val transform = touches.transform()
        val tolerance = 4f * density
        assertEquals(from - surface.left, transform.toScreenX(stroke.x), tolerance)
        assertEquals(to - surface.left, transform.toScreenX(stroke.right), tolerance)
        assertEquals(y - surface.top, transform.toScreenY(stroke.y + stroke.height / 2), tolerance)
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
        open(cleanInstall = true, at = LumenTrayDock.Bottom)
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
        open(cleanInstall = true, at = LumenTrayDock.Top, blank = true)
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
    fun theWriteHintStaysClearOfTheTray() {
        // Earlier tests can already have used the one tip allowed per app session.
        org.inkstead.app.ui.TipSession.app.newOpen()
        open(cleanInstall = true, at = LumenTrayDock.Top)
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("writeHint").fetchSemanticsNodes().isNotEmpty() }
        val hint = bounds("writeHint")
        assertFalse("the hint $hint over the tray", hint.overlaps(bounds("lumen.tray")))
    }

    @Test
    fun onlyWatercolorOffersTextureAndWetness() {
        open(cleanInstall = true, at = LumenTrayDock.Bottom)
        compose.runOnIdle { controller.selectTool(EditorTool.Watercolor) }
        compose.onNodeWithTag("tool-Watercolor").performScrollTo().performClick()
        compose.onNodeWithTag("watercolorWetness").performScrollTo().assertIsDisplayed()
        compose.onNodeWithTag("watercolorTexture").performScrollTo().assertIsDisplayed()
        compose.onNodeWithTag("highlighterMode").assertDoesNotExist()
        compose.onNodeWithTag("lumen.penCard.close").performClick()
        compose.onNodeWithTag("tool-Highlighter").performScrollTo().performClick()
        compose.onNodeWithTag("tool-Highlighter").performScrollTo().performClick()
        compose.onNodeWithTag("watercolorTexture").assertDoesNotExist()
        compose.onNodeWithTag("watercolorWetness").assertDoesNotExist()
    }

    @Test
    fun lockingDismissesThePenCardUntilExplicitlyReopened() {
        open(cleanInstall = true, at = LumenTrayDock.Bottom)
        val button = compose.onNodeWithTag("openPenBox")
        button.performScrollTo().performClick()
        val card = compose.onNodeWithTag("lumen.penCard")
        card.assertIsDisplayed()
        compose.runOnIdle { locked.value = true }
        card.assertDoesNotExist()
        compose.runOnIdle { locked.value = false }
        card.assertDoesNotExist()
        button.performScrollTo().performClick()
        card.assertIsDisplayed()
    }

    @Test
    fun thePenSheetKeepsSavedPensReachable() {
        open(cleanInstall = true, at = LumenTrayDock.Bottom)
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
        compose.onNodeWithTag("editor.fingerDrawing").assertIsDisplayed()
        compose.onNodeWithTag("openPenBox").performScrollTo().assertIsDisplayed().performClick()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("lumen.penCard").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("widthPicker").assertIsDisplayed()
        compose.onNodeWithTag("watercolorWetness").assertDoesNotExist()
        compose.onNodeWithTag("penTypes").performScrollTo().assertIsDisplayed()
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
