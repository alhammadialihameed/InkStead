// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.inkstead.app.ink.ViewTransform
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.After
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** The touch rules on the page (#179, #202): what fingers, a palm and the pen do. */
@RunWith(AndroidJUnit4::class)
class TouchRulesTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private val touches by lazy { SurfaceTouches(compose) }

    @Before
    fun setUp() {
        // As on a device where a pen was already used: one finger scrolls, the pen writes.
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        TouchTestSettings.reset(context)
        org.inkstead.app.ui.AppSettings.prefs(context).edit().remove(org.inkstead.app.ui.AppSettings.KEY_FINGER).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Touch").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { LumenTestTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    /**
     * Zooms well in, so the page is taller than the view and can scroll both ways: on a phone the
     * whole page fits at page width, and nothing moves (#270). Ctrl and the wheel zoom, as in the
     * double tap test.
     */
    private fun zoomIn() {
        val (zx, zy) = touches.at(0.5f, 0.5f)
        val now = SystemClock.uptimeMillis()
        val props = arrayOf(MotionEvent.PointerProperties().apply { id = 0; toolType = MotionEvent.TOOL_TYPE_MOUSE })
        val coords = arrayOf(MotionEvent.PointerCoords().apply { this.x = zx; this.y = zy; setAxisValue(MotionEvent.AXIS_VSCROLL, 10f) })
        val wheel = MotionEvent.obtain(now, now, MotionEvent.ACTION_SCROLL, 1, props, coords, android.view.KeyEvent.META_CTRL_ON, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_MOUSE, 0)
        compose.runOnUiThread { touches.surface().dispatchGenericMotionEvent(wheel) }
        wheel.recycle()
        compose.waitForIdle()
    }

    /** The strokes on the page; the stub's page starts with a shape on it. */
    private fun strokes(): Int {
        var n = 0
        compose.runOnUiThread { n = controller.scene.size }
        return n
    }

    @Test
    fun aOneFingerDragScrollsAndCreatesNoStroke() {
        zoomIn()
        val ink = strokes()
        val before = touches.transform()
        // Towards the side with room: down the page at its top, back up at its bottom.
        if (before.offsetY > 0f) touches.drag(touches.at(0.5f, 0.7f), touches.at(0.5f, 0.3f))
        else touches.drag(touches.at(0.5f, 0.3f), touches.at(0.5f, 0.7f))
        val after = touches.transform()
        assertEquals("a finger drag drew", ink, strokes())
        assertTrue("the page did not scroll: $before → $after", kotlin.math.abs(after.offsetY - before.offsetY) > 50f)
        assertEquals(before.scale, after.scale, 0.0001f)
    }

    @Test
    fun aPalmDragNeitherScrollsNorDraws() {
        val ink = strokes()
        val before = touches.transform()
        // A contact 120 dp wide: a palm at every palm size.
        val major = 120f * compose.activity.resources.displayMetrics.density
        touches.drag(touches.at(0.5f, 0.7f), touches.at(0.5f, 0.3f), major = major)
        assertEquals(ink, strokes())
        assertEquals(before.offsetY, touches.transform().offsetY, 0.5f)
    }

    @Test
    fun thePenDrawsAndATwoFingerTapUndoesIt() {
        val ink = strokes()
        val penUp = touches.drag(touches.at(0.3f, 0.4f), touches.at(0.7f, 0.4f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        assertEquals(ink + 1, strokes())
        // Past the pen's guard (300 ms after the pen's lift, by the event times), then a quick
        // two-finger tap.
        SystemClock.sleep(maxOf(0L, penUp + 400 - SystemClock.uptimeMillis()))
        touches.drag(touches.at(0.4f, 0.5f), touches.at(0.4f, 0.5f), points = 2, steps = 1, stepMs = 20)
        assertEquals("the two-finger tap did not undo", ink, strokes())
    }

    @Test
    fun aFlickGlidesOnAfterTheFingerLifts() {
        zoomIn()
        val ink = strokes()
        val before = touches.transform()
        // Towards the side with room: down the page at its top, back up at its bottom.
        val up = before.offsetY > 0f
        val from = touches.at(0.5f, if (up) 0.6f else 0.5f)
        val to = touches.at(0.5f, if (up) 0.5f else 0.6f)
        touches.drag(from, to, steps = 5, stepMs = 8, rest = false)
        SystemClock.sleep(600)
        val after = touches.transform()
        assertEquals(ink, strokes())
        // The page went on past where the finger lifted.
        val finger = kotlin.math.abs(from.second - to.second)
        assertTrue("the page did not glide on: $before → $after, finger $finger px", kotlin.math.abs(before.offsetY - after.offsetY) > finger * 1.5f)
    }

    /** Two fingers that move together scroll the page and keep its zoom (#192); see the pinch test below. */
    @Test
    fun twoFingersTogetherScrollThePage() {
        zoomIn()
        val before = touches.transform()
        // Toward the top of the zoomed page: the zoom may have left the view at its bottom edge.
        touches.drag(touches.at(0.4f, 0.4f), touches.at(0.4f, 0.7f), points = 2, spread = 160f)
        val after = touches.transform()
        assertTrue("two fingers did not scroll: ${before.offsetY} → ${after.offsetY}", after.offsetY > before.offsetY + 50f)
        assertTrue("two fingers that kept their distance zoomed: ${before.scale} → ${after.scale}", kotlin.math.abs(after.scale / before.scale - 1f) < 0.05f)
    }

    /**
     * Two fingers moving apart zoom in, and together zoom back out (#181), on a phone as on a tablet. On the phone
     * emulator argent's two-finger input gave no page frame (24 November 2026): this is the system's own input.
     */
    @Test
    fun twoFingersApartZoomInAndTogetherZoomOut() {
        val width = touches.transform().scale
        val middle = touches.at(0.5f, 0.45f)
        touches.pinch(middle, from = 200f, to = 640f)
        val zoomed = touches.transform().scale
        assertTrue("two fingers apart did not zoom in: $width → $zoomed", zoomed > width * 1.5f)
        touches.pinch(middle, from = 640f, to = 220f)
        val back = touches.transform().scale
        assertTrue("two fingers together did not zoom out: $zoomed → $back", back < zoomed / 1.5f)
    }

    @Test
    fun aDoubleTapSwitchesBetweenPageWidthAndThePreviousZoom() {
        val width = touches.transform().scale
        // Ctrl and the mouse wheel zoom in around the middle (#197).
        val (x, y) = touches.at(0.5f, 0.5f)
        val now = SystemClock.uptimeMillis()
        val props = arrayOf(MotionEvent.PointerProperties().apply { id = 0; toolType = MotionEvent.TOOL_TYPE_MOUSE })
        val coords = arrayOf(MotionEvent.PointerCoords().apply { this.x = x; this.y = y; setAxisValue(MotionEvent.AXIS_VSCROLL, 4f) })
        val wheel = MotionEvent.obtain(now, now, MotionEvent.ACTION_SCROLL, 1, props, coords, android.view.KeyEvent.META_CTRL_ON, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_MOUSE, 0)
        compose.runOnUiThread { touches.surface().dispatchGenericMotionEvent(wheel) }
        wheel.recycle()
        val zoomed = touches.transform().scale
        assertTrue("Ctrl and the wheel did not zoom: $width → $zoomed", zoomed > width * 1.3f)
        // One finger, twice: page width.
        val middle = touches.at(0.5f, 0.5f)
        fun doubleTap() {
            // Two quick taps, 120 ms apart as the events say.
            val props = arrayOf(MotionEvent.PointerProperties().apply { id = 0; toolType = MotionEvent.TOOL_TYPE_FINGER })
            val t0 = SystemClock.uptimeMillis()
            for ((down, up) in listOf(t0 to t0 + 40, t0 + 160 to t0 + 200)) {
                for ((action, t) in listOf(MotionEvent.ACTION_DOWN to down, MotionEvent.ACTION_UP to up)) {
                    val coords = arrayOf(MotionEvent.PointerCoords().apply { this.x = middle.first; this.y = middle.second; touchMajor = 12f; touchMinor = 12f })
                    val e = MotionEvent.obtain(down, t, action, 1, props, coords, 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0)
                    InstrumentationRegistry.getInstrumentation().sendPointerSync(e)
                    e.recycle()
                }
            }
            SystemClock.sleep(500)
            compose.waitForIdle()
        }
        SystemClock.sleep(400)
        doubleTap()
        assertEquals(width, touches.transform().scale, width * 0.01f)
        // Again: back to the zoom before.
        doubleTap()
        assertEquals(zoomed, touches.transform().scale, zoomed * 0.01f)
    }

    @Test
    fun aScrollMovesThePageWithoutBuildingItAgain() {
        // A full page: 300 strokes.
        compose.runOnUiThread {
            repeat(300) { k ->
                controller.commitStroke((0..30).map { j -> InkPoint(40f + j * 15f, 40f + k * 2.5f, 0.5f, Float.NaN, Float.NaN, j * 8) })
            }
        }
        zoomIn()
        // Until the page is quiet (saving and reading the new ink may draw it again).
        var builds = -1
        for (attempt in 1..10) {
            compose.waitForIdle()
            SystemClock.sleep(1000)
            var now = 0
            compose.runOnUiThread { now = touches.surface().dryBuilds }
            if (now == builds) break
            builds = now
        }
        val before = touches.transform()
        // Towards the side with room: down the page at its top (a tablet), back up at its bottom.
        if (before.offsetY > 0f) touches.drag(touches.at(0.5f, 0.7f), touches.at(0.5f, 0.3f))
        else touches.drag(touches.at(0.5f, 0.3f), touches.at(0.5f, 0.7f))
        val after = touches.transform()
        assertTrue("the page did not scroll: $before → $after", kotlin.math.abs(after.offsetY - before.offsetY) > 50f)
        compose.runOnUiThread { assertEquals("a scroll built the page again", builds, touches.surface().dryBuilds) }

        // On the main thread, per event: moving the page against building it (as every scroll
        // event did before #202), for the record.
        var moveMs = 0.0
        var buildMs = 0.0
        compose.runOnUiThread {
            val v = touches.surface()
            // Once each first, so both are measured warm.
            v.centreOn(300f, 300f)
            v.refresh()
            val start = System.nanoTime()
            repeat(100) { k -> v.centreOn(300f, 300f + (k % 10) * 20f) }
            moveMs = (System.nanoTime() - start) / 1e6 / 100
            val start2 = System.nanoTime()
            repeat(100) { v.refresh() }
            buildMs = (System.nanoTime() - start2) / 1e6 / 100
        }
        android.util.Log.i("TouchRulesTest", "per scroll event: move %.3f ms, build %.3f ms".format(moveMs, buildMs))
        // Logged, not asserted: on a busy emulator the numbers swing; the build count above is the check.
    }

    private fun objects(kind: ObjectKind): Int {
        var n = 0
        compose.runOnUiThread { n = controller.scene.objects().count { it.kind == kind } }
        return n
    }

    @Test
    fun aLongPressOnAnEmptySpotOffersATextBoxThereAndAFingerTapEditsIt() {
        // Left of the stub's shape and below its text box.
        val spot = touches.at(0.2f, 0.7f)
        val ink = strokes()
        val texts = objects(ObjectKind.Text)
        touches.press(spot, 900)
        compose.onNodeWithTag("longPress-text").performClick()
        compose.onNodeWithTag("textBoxEditor").assertExists()
        compose.onNodeWithTag("textBoxField").performTextInput("Hello")
        compose.onNodeWithTag("textDone").performClick()
        compose.waitForIdle()
        assertEquals("no text box at the spot", texts + 1, objects(ObjectKind.Text))
        compose.onNodeWithTag("textBoxEditor").assertDoesNotExist()
        // A quick finger tap on it edits it again (#193), and draws nothing; once the keyboard
        // has gone, so the tap reaches the page.
        val insets = { androidx.core.view.ViewCompat.getRootWindowInsets(compose.activity.window.decorView)?.isVisible(androidx.core.view.WindowInsetsCompat.Type.ime()) == true }
        for (attempt in 1..30) {
            var shown = true
            compose.runOnUiThread { shown = insets() }
            if (!shown) break
            SystemClock.sleep(100)
        }
        SystemClock.sleep(400)
        touches.drag(spot, spot, steps = 1, stepMs = 10, rest = false)
        compose.onNodeWithTag("textBoxEditor").assertExists()
        assertEquals(ink, strokes())
    }

    /**
     * Flow 2, decision 9 (Ali 2026-11-26): holding an object opens its own menu at the spot, Delete last. A text box
     * offers Edit text, Copy and Duplicate; Duplicate and Delete act on it.
     */
    @Test
    fun aLongPressOnATextBoxOpensItsOwnMenu() {
        val spot = touches.at(0.2f, 0.7f)
        touches.press(spot, 900)
        compose.onNodeWithTag("longPress-text").performClick()
        compose.onNodeWithTag("textBoxField").performTextInput("Hello")
        compose.onNodeWithTag("textDone").performClick()
        compose.waitForIdle()
        val texts = objects(ObjectKind.Text)
        val insets = { androidx.core.view.ViewCompat.getRootWindowInsets(compose.activity.window.decorView)?.isVisible(androidx.core.view.WindowInsetsCompat.Type.ime()) == true }
        for (attempt in 1..30) {
            var shown = true
            compose.runOnUiThread { shown = insets() }
            if (!shown) break
            SystemClock.sleep(100)
        }
        SystemClock.sleep(400)

        touches.press(spot, 900)
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("objectMenu-editText").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("objectMenu-copy").assertExists()
        // Not the empty spot's menu.
        compose.onNodeWithTag("longPress-text").assertDoesNotExist()
        compose.onNodeWithTag("objectMenu-duplicate").performClick()
        compose.waitUntil(5_000) { objects(ObjectKind.Text) == texts + 1 }
        // The copy is selected; with a selection a long press isn't one, so let it go first.
        compose.runOnUiThread { controller.clearSelection() }
        compose.waitForIdle()

        touches.press(spot, 900)
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("objectMenu-delete").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("objectMenu-delete").performClick()
        compose.waitUntil(5_000) { objects(ObjectKind.Text) == texts }
    }

    /** The bar switch below stores Draw with finger; back to Automatic for the tests after this one. */
    @After
    fun tearDown() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        org.inkstead.app.ui.AppSettings.prefs(context).edit().remove(org.inkstead.app.ui.AppSettings.KEY_FINGER).commit()
    }

    @Test
    fun theBarSwitchLetsOneFingerDraw() {
        val ink = strokes()
        // On the page: a phone has grey below it, where nothing is written.
        var pageHeight = 0f
        compose.runOnUiThread { pageHeight = controller.scene.summary!!.height }
        val y = touches.onPage(0.6f, pageHeight, margin = 0.15f)
        // On a phone the switch is the last item of the tool tray, and the tray is too full: it is
        // squeezed out (#386). Skipped there until the tray is laid out again.
        val shown = compose.onNodeWithTag("editor.fingerDrawing").fetchSemanticsNode().boundsInWindow.width > 0f
        assumeTrue("the switch is squeezed out of the phone's tray (#386)", shown)
        compose.onNodeWithTag("editor.fingerDrawing").assertIsDisplayed()
        compose.onNodeWithTag("editor.fingerDrawing").performClick()
        touches.drag(touches.at(0.2f, y), touches.at(0.3f, y))
        assertEquals("one finger did not draw", ink + 1, strokes())
        compose.onNodeWithTag("editor.fingerDrawing").performClick()
        touches.drag(touches.at(0.2f, y + 0.1f), touches.at(0.3f, y + 0.1f))
        assertEquals("one finger still drew", ink + 1, strokes())
    }
}
