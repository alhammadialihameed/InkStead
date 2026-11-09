// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.StubCore
import org.inkstead.app.ink.ViewTransform
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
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

    @Before
    fun setUp() {
        // As on a device where a pen was already used: one finger scrolls, the pen writes.
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Touch").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) })
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    private fun surface(): InkSurfaceView {
        fun find(v: View): InkSurfaceView? = v as? InkSurfaceView ?: (v as? ViewGroup)?.let { g -> (0 until g.childCount).firstNotNullOfOrNull { find(g.getChildAt(it)) } }
        return find(compose.activity.window.decorView)!!
    }

    private fun transform(): ViewTransform {
        var t: ViewTransform? = null
        compose.runOnUiThread { t = surface().currentTransform }
        return t!!
    }

    /** A point on the ink surface, as fractions of its size, in screen pixels. */
    private fun at(fx: Float, fy: Float): Pair<Float, Float> {
        val bounds = compose.onNodeWithTag("inkSurface").fetchSemanticsNode().boundsInWindow
        val origin = IntArray(2).also { compose.activity.window.decorView.getLocationOnScreen(it) }
        return origin[0] + bounds.left + bounds.width * fx to origin[1] + bounds.top + bounds.height * fy
    }

    /**
     * Sends a drag of [points] pointers (all the same tool) from [from] to [to], each pointer
     * [spread] px to the right of the one before; [major] is the contact size in px.
     */
    private fun drag(
        from: Pair<Float, Float>,
        to: Pair<Float, Float>,
        tool: Int = MotionEvent.TOOL_TYPE_FINGER,
        points: Int = 1,
        spread: Float = 120f,
        major: Float = 12f,
        steps: Int = 20,
        stepMs: Long = 10,
        rest: Boolean = true,
        idle: Boolean = true,
    ) {
        val props = Array(points) { k -> MotionEvent.PointerProperties().apply { id = k; toolType = tool } }
        val down = SystemClock.uptimeMillis()
        val source = if (tool == MotionEvent.TOOL_TYPE_STYLUS) InputDevice.SOURCE_STYLUS else InputDevice.SOURCE_TOUCHSCREEN
        fun send(action: Int, t: Long, x: Float, y: Float, count: Int) {
            val coords = Array(count) { k ->
                MotionEvent.PointerCoords().apply { this.x = x + k * spread; this.y = y; pressure = 0.6f; touchMajor = major; touchMinor = major }
            }
            val e = MotionEvent.obtain(down, t, action, count, props.copyOf(count).requireNoNulls(), coords, 0, 0, 1f, 1f, 0, 0, source, 0)
            InstrumentationRegistry.getInstrumentation().sendPointerSync(e)
            e.recycle()
        }
        var t = down
        send(MotionEvent.ACTION_DOWN, t, from.first, from.second, 1)
        for (k in 1 until points) send(MotionEvent.ACTION_POINTER_DOWN or (k shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), t, from.first, from.second, k + 1)
        for (i in 1..steps) {
            t += stepMs
            val f = i / steps.toFloat()
            send(MotionEvent.ACTION_MOVE, t, from.first + (to.first - from.first) * f, from.second + (to.second - from.second) * f, points)
        }
        if (rest) {
            // Rest before lifting, so the page does not glide on.
            t += 120
            send(MotionEvent.ACTION_MOVE, t, to.first, to.second, points)
        }
        for (k in points - 1 downTo 1) send(MotionEvent.ACTION_POINTER_UP or (k shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), t, to.first, to.second, k + 1)
        send(MotionEvent.ACTION_UP, t, to.first, to.second, 1)
        if (idle) compose.waitForIdle()
    }

    @Test
    fun aOneFingerDragScrollsAndCreatesNoStroke() {
        val before = transform()
        drag(at(0.5f, 0.7f), at(0.5f, 0.3f))
        val after = transform()
        compose.runOnUiThread { assertEquals("a finger drag drew", 0, controller.scene.size) }
        assertTrue("the page did not scroll: $before → $after", after.offsetY < before.offsetY - 50f)
        assertEquals(before.scale, after.scale, 0.0001f)
    }

    @Test
    fun aPalmDragNeitherScrollsNorDraws() {
        val before = transform()
        // A contact 120 dp wide: a palm at every palm size.
        val major = 120f * compose.activity.resources.displayMetrics.density
        drag(at(0.5f, 0.7f), at(0.5f, 0.3f), major = major)
        compose.runOnUiThread { assertEquals(0, controller.scene.size) }
        assertEquals(before.offsetY, transform().offsetY, 0.5f)
    }

    @Test
    fun thePenDrawsAndATwoFingerTapUndoesIt() {
        drag(at(0.3f, 0.4f), at(0.7f, 0.4f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        compose.runOnUiThread { assertEquals(1, controller.scene.size) }
        // Past the pen's guard, then a quick two-finger tap.
        SystemClock.sleep(400)
        drag(at(0.4f, 0.5f), at(0.4f, 0.5f), points = 2, steps = 1, stepMs = 20)
        compose.runOnUiThread { assertEquals("the two-finger tap did not undo", 0, controller.scene.size) }
    }

    @Test
    fun aFlickGlidesOnAfterTheFingerLifts() {
        val before = transform()
        val from = at(0.5f, 0.6f)
        val to = at(0.5f, 0.5f)
        drag(from, to, steps = 5, stepMs = 8, rest = false)
        SystemClock.sleep(600)
        val after = transform()
        compose.runOnUiThread { assertEquals(0, controller.scene.size) }
        // The page went on past where the finger lifted.
        val finger = from.second - to.second
        assertTrue("the page did not glide on: $before → $after, finger $finger px", before.offsetY - after.offsetY > finger * 1.5f)
    }

    @Test
    fun aDoubleTapSwitchesBetweenPageWidthAndThePreviousZoom() {
        val width = transform().scale
        // Ctrl and the mouse wheel zoom in around the middle (#197).
        val (x, y) = at(0.5f, 0.5f)
        val now = SystemClock.uptimeMillis()
        val props = arrayOf(MotionEvent.PointerProperties().apply { id = 0; toolType = MotionEvent.TOOL_TYPE_MOUSE })
        val coords = arrayOf(MotionEvent.PointerCoords().apply { this.x = x; this.y = y; setAxisValue(MotionEvent.AXIS_VSCROLL, 4f) })
        val wheel = MotionEvent.obtain(now, now, MotionEvent.ACTION_SCROLL, 1, props, coords, android.view.KeyEvent.META_CTRL_ON, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_MOUSE, 0)
        compose.runOnUiThread { surface().dispatchGenericMotionEvent(wheel) }
        wheel.recycle()
        val zoomed = transform().scale
        assertTrue("Ctrl and the wheel did not zoom: $width → $zoomed", zoomed > width * 1.3f)
        // One finger, twice: page width.
        val middle = at(0.5f, 0.5f)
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
        assertEquals(width, transform().scale, width * 0.01f)
        // Again: back to the zoom before.
        doubleTap()
        assertEquals(zoomed, transform().scale, zoomed * 0.01f)
    }

    @Test
    fun aScrollMovesThePageWithoutBuildingItAgain() {
        // A full page: 300 strokes.
        compose.runOnUiThread {
            repeat(300) { k ->
                controller.commitStroke((0..30).map { j -> InkPoint(40f + j * 15f, 40f + k * 2.5f, 0.5f, Float.NaN, Float.NaN, j * 8) })
            }
        }
        // Until the page is quiet (saving and reading the new ink may draw it again).
        var builds = -1
        for (attempt in 1..10) {
            compose.waitForIdle()
            SystemClock.sleep(1000)
            var now = 0
            compose.runOnUiThread { now = surface().dryBuilds }
            if (now == builds) break
            builds = now
        }
        val before = transform()
        drag(at(0.5f, 0.7f), at(0.5f, 0.3f))
        assertTrue("the page did not scroll", transform().offsetY < before.offsetY - 50f)
        compose.runOnUiThread { assertEquals("a scroll built the page again", builds, surface().dryBuilds) }

        // On the main thread, per event: moving the page against building it (as every scroll
        // event did before #202).
        var moveMs = 0.0
        var buildMs = 0.0
        compose.runOnUiThread {
            val v = surface()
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
        assertTrue("moving ($moveMs ms) is not cheaper than building ($buildMs ms)", moveMs * 2 < buildMs)
    }
}
