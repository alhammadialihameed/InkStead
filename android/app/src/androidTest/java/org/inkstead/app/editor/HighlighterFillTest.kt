// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.canvas.CanvasController
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.Json
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Fill within lines with the real core (docs/spec/tools/highlighter.md): a finger held still while
 * the highlighter draws shows the Fill chip and leaves one fill object, not a stroke (T4); the
 * lasso selects that fill and a new color applies to it (T6). Skipped with the stub core, which
 * cannot fill.
 */
@RunWith(AndroidJUnit4::class)
class HighlighterFillTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private lateinit var base: File
    private val touches by lazy { SurfaceTouches(compose) }

    @Before
    fun setUp() {
        val core = CoreBridge.core
        assumeTrue("needs the native core", core.isNative)
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        // Draw with finger: Automatic, so a held finger is the second behavior (another test may have left it on).
        org.inkstead.app.ui.AppSettings.prefs(context).edit().remove(org.inkstead.app.ui.AppSettings.KEY_FINGER).commit()
        base = File(context.cacheDir, "highlighter-fill-${System.nanoTime()}")
        val root = File(base, "lib").apply { mkdirs() }
        val data = File(base, "data").apply { mkdirs() }
        val lib = core.openLibraryWith(root.path, data.path, core.newDeviceId())
        val nb = lib.openNotebook(lib.createNotebook("Fill").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = CanvasBridge.support)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    @After
    fun tearDown() {
        if (::base.isInitialized) base.deleteRecursively()
    }

    private fun fills(): List<CanvasObject> {
        var list: List<CanvasObject> = emptyList()
        compose.runOnUiThread { list = controller.scene.objects().filter { Json.obj(it.json)["type"] == "fill" } }
        return list
    }

    private fun strokes(): Int {
        var n = 0
        compose.runOnUiThread { n = controller.scene.size }
        return n
    }

    /** A box in ink with the pen, from 30 % to 70 % across and 25 % to 55 % down; returns the last lift's event time. */
    private fun drawBox(): Long {
        val corners = listOf(0.3f to 0.25f, 0.7f to 0.25f, 0.7f to 0.55f, 0.3f to 0.55f, 0.3f to 0.25f)
        var lift = 0L
        for (k in 0 until 4) {
            lift = touches.drag(touches.at(corners[k].first, corners[k].second), touches.at(corners[k + 1].first, corners[k + 1].second), tool = MotionEvent.TOOL_TYPE_STYLUS)
        }
        return lift
    }

    /**
     * A finger rests on the page left of the box, then the pen draws across the inside of the box.
     * [whilePen] runs halfway, with both still down. The finger stays clear of the bars at the
     * bottom of the editor: a touch that lands on them never reaches the page.
     */
    private fun fillWithAHeldFinger(whilePen: () -> Unit) {
        val (fx, fy) = touches.at(0.12f, 0.4f)
        val (x0, y) = touches.at(0.38f, 0.4f)
        val (x1, _) = touches.at(0.62f, 0.4f)
        val down = SystemClock.uptimeMillis()
        val pen = MotionEvent.PointerProperties().apply { id = 0; toolType = MotionEvent.TOOL_TYPE_STYLUS }
        val hand = MotionEvent.PointerProperties().apply { id = 1; toolType = MotionEvent.TOOL_TYPE_FINGER }
        fun coords(x: Float, yy: Float, size: Float) = MotionEvent.PointerCoords().apply {
            this.x = x; this.y = yy; pressure = 0.6f; this.size = size; touchMajor = 8f; touchMinor = 8f
        }
        fun send(action: Int, t: Long, props: Array<MotionEvent.PointerProperties>, c: Array<MotionEvent.PointerCoords>) {
            val e = MotionEvent.obtain(down, t, action, props.size, props, c, 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN or InputDevice.SOURCE_STYLUS, 0)
            InstrumentationRegistry.getInstrumentation().sendPointerSync(e)
            e.recycle()
        }
        val finger = coords(fx, fy, 0.02f)
        fun penAt(i: Int) = coords(x0 + (x1 - x0) * i / 30, y, 0.01f)
        send(MotionEvent.ACTION_DOWN, down, arrayOf(hand), arrayOf(finger))
        send(MotionEvent.ACTION_MOVE, down + 40, arrayOf(hand), arrayOf(finger))
        val both = arrayOf(hand, pen)
        send(MotionEvent.ACTION_POINTER_DOWN or (1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), down + 80, both, arrayOf(finger, penAt(0)))
        for (i in 1..30) {
            send(MotionEvent.ACTION_MOVE, down + 80 + i * 8, both, arrayOf(finger, penAt(i)))
            if (i == 15) {
                compose.waitForIdle()
                whilePen()
            }
        }
        send(MotionEvent.ACTION_POINTER_UP or (1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), down + 340, both, arrayOf(finger, penAt(30)))
        send(MotionEvent.ACTION_UP, down + 380, arrayOf(hand), arrayOf(finger))
        compose.waitForIdle()
    }

    @Test
    fun aHeldFingerWithTheHighlighterMakesAFillAndShowsTheFillChip() {
        val lift = drawBox()
        val ink = strokes()
        assertEquals("the box is not four strokes", 4, ink)
        compose.runOnUiThread { controller.selectTool(EditorTool.Highlighter) }
        // Past the palm guard after the pen's last stroke.
        touches.waitAfter(lift)
        val label = compose.activity.getString(R.string.finger_fill)
        var chip = false
        // The chip by its tag: the highlighter's own options also name "Fill".
        fillWithAHeldFinger { chip = compose.onAllNodes(hasTestTag("fingerChip") and hasAnyDescendant(hasText(label))).fetchSemanticsNodes().isNotEmpty() }
        assertTrue("no \"$label\" chip while the finger was held", chip)
        assertEquals("the fill was kept as a stroke", ink, strokes())
        assertEquals("no fill object", 1, fills().size)
    }

    @Test
    fun theLassoSelectsAFillAndANewColorAppliesToIt() {
        val lift = drawBox()
        compose.runOnUiThread { controller.selectTool(EditorTool.Highlighter) }
        touches.waitAfter(lift)
        fillWithAHeldFinger {}
        val fill = fills().singleOrNull()
        assertNotNull("no fill to select", fill)
        val before = Json.obj(fill!!.json)["color"] as? String
        val canvas = CanvasController(controller)
        compose.runOnUiThread {
            // A loop around the whole page.
            assertTrue("the lasso selected nothing", controller.lasso(floatArrayOf(-10f, -10f, 5000f, -10f, 5000f, 5000f, -10f, 5000f)))
            assertTrue("the fill is not in the selection", fill.id in controller.state.selection!!.objects)
            canvas.setStyle("#3FA7E0FF", null)
        }
        compose.waitForIdle()
        val after = Json.obj(fills().single().json)["color"] as? String
        assertEquals("the fill kept its color $before", "#3FA7E0", after?.uppercase())
    }
}
