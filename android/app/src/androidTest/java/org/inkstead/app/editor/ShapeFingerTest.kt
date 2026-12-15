// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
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
 * The shape tool with a held finger (PEN-31): a finger resting on the page while the stylus drags a
 * rectangle keeps its proportions, so the rectangle comes out square. The events go through the ink
 * surface as one multi-pointer stream, a finger and a stylus, as on a tablet with a pen.
 */
@RunWith(AndroidJUnit4::class)
class ShapeFingerTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController

    @Before
    fun setUp() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        TouchTestSettings.reset(context)
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Shapes").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { LumenTestTheme { NotebookEditorScreen(controller, onBack = {}) } }
    }

    private fun pickRectangle() {
        // Shapes is in the tray on a phone and in the title bar's insert group on a tablet (e2-write).
        // The docked phone toolbar has no Shapes: Insert › Shape (A6).
        if (compose.onAllNodesWithTag("tool-Shapes").fetchSemanticsNodes().isEmpty() && compose.onAllNodesWithTag("insertShapes").fetchSemanticsNodes().isEmpty()) {
            compose.onNodeWithTag("insert").performClick()
            compose.waitUntil(5_000) { compose.onAllNodesWithTag("insertShape").fetchSemanticsNodes().isNotEmpty() }
        }
        val button = when {
            compose.onAllNodesWithTag("tool-Shapes").fetchSemanticsNodes().isNotEmpty() -> "tool-Shapes"
            compose.onAllNodesWithTag("insertShapes").fetchSemanticsNodes().isNotEmpty() -> "insertShapes"
            else -> "insertShape"
        }
        compose.onNodeWithTag(button).performClick()
        compose.onNodeWithTag("shapePanel").assertExists()
        compose.onNodeWithContentDescription("Rectangle").performClick()
        // Tapping the tool again closes the panel, so the page is free for the pen and the finger; from Insert, Back does.
        if (button == "insertShape") {
            androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
            compose.waitForIdle()
        } else compose.onNodeWithTag(button).performClick()
        compose.onNodeWithTag("shapePanel").assertDoesNotExist()
        compose.runOnUiThread { assertEquals(EditorTool.Shapes, controller.state.tool) }
    }

    /**
     * Drags the stylus from 30 % to 60 % of the surface's width and 10 % of it down; with [finger],
     * a finger rests further down the page from before the pen lands until after it lifts.
     */
    private fun dragShape(finger: Boolean) {
        val bounds = compose.onNodeWithTag("inkSurface").fetchSemanticsNode().boundsInWindow
        val origin = IntArray(2).also { compose.activity.window.decorView.getLocationOnScreen(it) }
        val left = origin[0] + bounds.left
        val top = origin[1] + bounds.top
        val x0 = left + bounds.width * 0.3f
        val y0 = top + bounds.height * 0.25f
        val dx = bounds.width * 0.3f
        val dy = bounds.width * 0.1f
        val fx = left + bounds.width * 0.5f
        val fy = top + bounds.height * 0.55f
        val down = SystemClock.uptimeMillis()
        val pen = MotionEvent.PointerProperties().apply { id = 0; toolType = MotionEvent.TOOL_TYPE_STYLUS }
        val hand = MotionEvent.PointerProperties().apply { id = 1; toolType = MotionEvent.TOOL_TYPE_FINGER }
        fun coords(x: Float, y: Float, size: Float) = MotionEvent.PointerCoords().apply {
            this.x = x; this.y = y; pressure = 0.6f; this.size = size; touchMajor = 8f; touchMinor = 8f
        }
        fun send(action: Int, t: Long, props: Array<MotionEvent.PointerProperties>, c: Array<MotionEvent.PointerCoords>) {
            val e = MotionEvent.obtain(down, t, action, props.size, props, c, 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN or InputDevice.SOURCE_STYLUS, 0)
            InstrumentationRegistry.getInstrumentation().sendPointerSync(e)
            e.recycle()
        }
        val pointerDown1 = MotionEvent.ACTION_POINTER_DOWN or (1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT)
        if (finger) {
            // The finger rests first, then the pen lands beside it: the pen is pointer index 0 after it.
            send(MotionEvent.ACTION_DOWN, down, arrayOf(hand), arrayOf(coords(fx, fy, 0.02f)))
            send(MotionEvent.ACTION_MOVE, down + 40, arrayOf(hand), arrayOf(coords(fx, fy, 0.02f)))
            val both = arrayOf(hand, pen)
            send(pointerDown1, down + 80, both, arrayOf(coords(fx, fy, 0.02f), coords(x0, y0, 0.01f)))
            for (i in 1..20) {
                send(MotionEvent.ACTION_MOVE, down + 80 + i * 8, both, arrayOf(coords(fx, fy, 0.02f), coords(x0 + dx * i / 20, y0 + dy * i / 20, 0.01f)))
            }
            val penUp = MotionEvent.ACTION_POINTER_UP or (1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT)
            send(penUp, down + 260, both, arrayOf(coords(fx, fy, 0.02f), coords(x0 + dx, y0 + dy, 0.01f)))
            send(MotionEvent.ACTION_UP, down + 300, arrayOf(hand), arrayOf(coords(fx, fy, 0.02f)))
        } else {
            send(MotionEvent.ACTION_DOWN, down, arrayOf(pen), arrayOf(coords(x0, y0, 0.01f)))
            for (i in 1..20) send(MotionEvent.ACTION_MOVE, down + i * 8, arrayOf(pen), arrayOf(coords(x0 + dx * i / 20, y0 + dy * i / 20, 0.01f)))
            send(MotionEvent.ACTION_UP, down + 180, arrayOf(pen), arrayOf(coords(x0 + dx, y0 + dy, 0.01f)))
        }
        compose.waitForIdle()
    }

    private fun lastShapeBox(): InkRect {
        var box: InkRect? = null
        compose.runOnUiThread {
            val s = controller.scene.strokes().lastOrNull { it.shape != null }
            assertNotNull("no shape was drawn", s)
            box = s!!.bbox
        }
        return box!!
    }

    @Test
    fun aHeldFingerMakesTheRectangleSquare() {
        pickRectangle()
        dragShape(finger = false)
        val plain = lastShapeBox()
        assertTrue("a plain drag stays a wide rectangle: $plain", plain.width > plain.height * 2)

        // Past the palm guard (PEN_GUARD_MS, 300 ms) after the plain drag's pen-up.
        SystemClock.sleep(400)
        dragShape(finger = true)
        val held = lastShapeBox()
        assertEquals("the held finger keeps proportions: $held", held.width, held.height, held.width * 0.05f)
        assertEquals(plain.width, held.width, plain.width * 0.05f)
    }
}
