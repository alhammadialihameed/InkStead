// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.canvas.RulerMath
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.RulerPose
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
 * The ruler on the page (docs/spec/tools/ruler.md): a pen stroke along its edge is stored as a
 * line (T1), one finger moves it and a palm resting on it does not (T4). Synthetic events go
 * through the ink surface.
 */
@RunWith(AndroidJUnit4::class)
class RulerToolTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private val touches by lazy { SurfaceTouches(compose) }

    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Before
    fun setUp() {
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Ruler").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    /** Lays the ruler across the middle of the screen, level. */
    private fun showRuler(): RulerPose {
        var pose: RulerPose? = null
        compose.runOnUiThread {
            val v = touches.surface()
            val t = v.currentTransform
            val cx = t.toPageX(v.width / 2f)
            val cy = t.toPageY(v.height * 0.55f)
            val canvas = v.canvasController!!
            canvas.setRuler(RulerPose("ruler", cx - RulerMath.RULER_LENGTH / 2, cy, 0f))
            pose = canvas.state.ruler
        }
        compose.waitForIdle()
        return pose!!
    }

    private fun ruler(): RulerPose? {
        var pose: RulerPose? = null
        compose.runOnUiThread { pose = touches.surface().canvasController?.state?.ruler }
        return pose
    }

    /** A page point on the screen. */
    private fun screen(x: Float, y: Float): Pair<Float, Float> {
        var p = 0f to 0f
        compose.runOnUiThread {
            val v = touches.surface()
            val loc = IntArray(2).also { v.getLocationOnScreen(it) }
            p = loc[0] + v.currentTransform.toScreenX(x) to loc[1] + v.currentTransform.toScreenY(y)
        }
        return p
    }

    private fun strokes(): Int {
        var n = 0
        compose.runOnUiThread { n = controller.scene.strokes().size }
        return n
    }

    @Test
    fun aPenStrokeAlongTheEdgeIsStoredAsALine() {
        val pose = showRuler()
        val before = strokes()
        // Just outside the edge (the body lies below it), 2 pt off, with a wobble.
        // Around the middle of the ruler: on a phone the ruler is wider than the screen, so its
        // ends are off it.
        val middle = pose.x + RulerMath.RULER_LENGTH / 2
        val path = (0..30).map { i ->
            screen(middle - 150f + i * 10f, pose.y - 2f - kotlin.math.sin(i * 0.7f) * 1.5f)
        }
        touches.trace(path)
        assertEquals("no stroke kept", before + 1, strokes())
        var shape: String? = null
        compose.runOnUiThread { shape = controller.scene.strokes().last().shape }
        assertNotNull("the stroke along the ruler is not a line", shape)
        assertTrue(shape!!, shape!!.contains("\"line\""))
    }

    @Test
    fun oneFingerMovesTheRuler() {
        val pose = showRuler()
        val before = strokes()
        val (cx, cy) = RulerMath.center(pose)
        val from = screen(cx, cy)
        val to = from.first to from.second + 200f
        touches.drag(from, to)
        val moved = ruler()!!
        var scale = 1f
        compose.runOnUiThread { scale = touches.surface().currentTransform.scale }
        assertEquals("the ruler did not follow the finger", pose.y + 200f / scale, moved.y, 4f)
        assertEquals(before, strokes())
    }

    @Test
    fun aPalmOnTheRulerDoesNotMoveIt() {
        val pose = showRuler()
        val before = strokes()
        val (cx, cy) = RulerMath.center(pose)
        val from = screen(cx, cy)
        // A contact 120 dp wide: a palm at every palm size.
        val major = 120f * compose.activity.resources.displayMetrics.density
        touches.drag(from, from.first to from.second + 200f, major = major)
        assertEquals("a palm moved the ruler", pose, ruler())
        assertEquals("a palm drew", before, strokes())
        // The pen never moves it either: it draws.
        touches.drag(from, from.first + 100f to from.second, tool = MotionEvent.TOOL_TYPE_STYLUS)
        assertEquals("the pen moved the ruler", pose, ruler())
    }
}
