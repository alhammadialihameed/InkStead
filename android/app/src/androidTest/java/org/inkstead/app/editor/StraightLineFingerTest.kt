// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Held finger T3 (PEN-31, #316): a finger resting on the page while the pen writes makes the rest
 * of the stroke a straight line in 15° steps. A wobbly line at about 20° comes out straight at 15°
 * with the finger held, and stays wobbly without it. Pen and finger go through the ink surface as
 * one multi-pointer stream, as on a tablet with a pen.
 */
@RunWith(AndroidJUnit4::class)
class StraightLineFingerTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController

    /**
     * Strokes already looked at: the stub's sample shape at first. The scene lists strokes in id
     * order as text ("s-10" before "s-9"), so the last one listed is not always the newest.
     */
    private val seen = HashSet<String>()

    @Before
    fun setUp() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        // Every setting at a new device's (Draw with finger: Automatic, a pen seen), so a held finger is the
        // second behavior whatever another test or run left on the emulator.
        TouchTestSettings.resetAll(context)
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Lines").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { LumenTestTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
        compose.runOnUiThread { seen += controller.scene.strokes().map { it.id } }
    }

    /** Writes from 20 % across, 25 % down, at 20° with a wobble; with [finger], a finger rests below first. */
    private fun write(finger: Boolean): Long {
        val bounds = compose.onNodeWithTag("inkSurface").fetchSemanticsNode().boundsInWindow
        val origin = IntArray(2).also { compose.activity.window.decorView.getLocationOnScreen(it) }
        val left = origin[0] + bounds.left
        val top = origin[1] + bounds.top
        val x0 = left + bounds.width * 0.2f
        val y0 = top + bounds.height * 0.25f
        val dx = bounds.width * 0.5f
        val slope = kotlin.math.tan(Math.toRadians(20.0)).toFloat()
        val fx = left + bounds.width * 0.5f
        val fy = top + bounds.height * 0.55f
        val down = SystemClock.uptimeMillis()
        val pen = MotionEvent.PointerProperties().apply { id = 0; toolType = MotionEvent.TOOL_TYPE_STYLUS }
        val hand = MotionEvent.PointerProperties().apply { id = 1; toolType = MotionEvent.TOOL_TYPE_FINGER }
        fun coords(x: Float, y: Float, size: Float) = MotionEvent.PointerCoords().apply {
            this.x = x; this.y = y; pressure = 0.6f; this.size = size; touchMajor = 8f; touchMinor = 8f
        }
        fun at(i: Int): Pair<Float, Float> {
            val x = dx * i / 30
            return (x0 + x) to (y0 + x * slope + 6f * kotlin.math.sin(i * 1.3f))
        }
        fun send(action: Int, t: Long, props: Array<MotionEvent.PointerProperties>, c: Array<MotionEvent.PointerCoords>) {
            val e = MotionEvent.obtain(down, t, action, props.size, props, c, 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN or InputDevice.SOURCE_STYLUS, 0)
            InstrumentationRegistry.getInstrumentation().sendPointerSync(e)
            e.recycle()
        }
        if (finger) {
            send(MotionEvent.ACTION_DOWN, down, arrayOf(hand), arrayOf(coords(fx, fy, 0.02f)))
            send(MotionEvent.ACTION_MOVE, down + 40, arrayOf(hand), arrayOf(coords(fx, fy, 0.02f)))
            val both = arrayOf(hand, pen)
            val pointerDown1 = MotionEvent.ACTION_POINTER_DOWN or (1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT)
            send(pointerDown1, down + 80, both, arrayOf(coords(fx, fy, 0.02f), at(0).let { coords(it.first, it.second, 0.01f) }))
            for (i in 1..30) {
                send(MotionEvent.ACTION_MOVE, down + 80 + i * 8, both, arrayOf(coords(fx, fy, 0.02f), at(i).let { coords(it.first, it.second, 0.01f) }))
            }
            val penUp = MotionEvent.ACTION_POINTER_UP or (1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT)
            send(penUp, down + 340, both, arrayOf(coords(fx, fy, 0.02f), at(30).let { coords(it.first, it.second, 0.01f) }))
            send(MotionEvent.ACTION_UP, down + 380, arrayOf(hand), arrayOf(coords(fx, fy, 0.02f)))
        } else {
            send(MotionEvent.ACTION_DOWN, down, arrayOf(pen), arrayOf(at(0).let { coords(it.first, it.second, 0.01f) }))
            for (i in 1..30) send(MotionEvent.ACTION_MOVE, down + i * 8, arrayOf(pen), arrayOf(at(i).let { coords(it.first, it.second, 0.01f) }))
            send(MotionEvent.ACTION_UP, down + 260, arrayOf(pen), arrayOf(at(30).let { coords(it.first, it.second, 0.01f) }))
        }
        compose.waitForIdle()
        // The pen's lift, by the events' own clock.
        return down + if (finger) 340 else 260
    }

    /** The new stroke's slope in degrees from its box (it runs down to the right), and its width in pt. */
    private fun lastStroke(): Pair<Double, Float> {
        var box: InkRect? = null
        var width = 0f
        compose.runOnUiThread {
            val s = controller.scene.strokes().singleOrNull { it.id !in seen }
            assertNotNull("no stroke was drawn", s)
            seen += s!!.id
            box = s!!.bbox
            width = s.style.width
        }
        val b = box!!
        return Math.toDegrees(kotlin.math.atan2((b.height - width).toDouble(), (b.width - width).toDouble())) to b.height
    }

    @Test
    fun aHeldFingerMakesTheLineStraightInFifteenDegreeSteps() {
        val lift = write(finger = false)
        val (plain, plainHeight) = lastStroke()
        assertTrue("without the finger the line keeps its wobble and slope: $plain°", plain > 18.0)

        // The palm guard (PEN_GUARD_MS, 300 ms): a hand landing right after a pen lifts is a palm, not a
        // held finger. Wait past it, as a person does before resting a finger. The events carry their
        // own times, which can run ahead of the clock, so the wait counts from the pen's lift.
        val wait = lift + 400 - SystemClock.uptimeMillis()
        if (wait > 0) SystemClock.sleep(wait)
        write(finger = true)
        val (held, heldHeight) = lastStroke()
        var tool = ""
        compose.runOnUiThread { tool = controller.state.tool.name }
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        assertEquals(
            "with the finger held the line snaps to 15°: $held° (tool $tool; settings ${TouchTestSettings.leftovers(context)})",
            15.0, held, 2.0,
        )
        assertTrue("the straight line is narrower than the wobbly one: $heldHeight < $plainHeight", heldHeight < plainHeight)
    }
}
