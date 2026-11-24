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
        TouchTestSettings.reset(context)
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

    /** The stroke drawn last is a line, and its points lie on the ruler's edge (within [slack] pt). */
    private fun assertLineOnEdge(pose: RulerPose, before: Int, slack: Float = 1.5f) {
        assertEquals("no stroke kept", before + 1, strokes())
        var shape: String? = null
        var far = 0f
        compose.runOnUiThread {
            val s = controller.scene.strokes().last()
            shape = s.shape
            // How far the stroke's box reaches across the edge's normal.
            val b = s.bbox
            val corners = listOf(b.x to b.y, b.x + b.width to b.y, b.x to b.y + b.height, b.x + b.width to b.y + b.height)
            val a = Math.toRadians(pose.angleDeg.toDouble())
            val (nx, ny) = -kotlin.math.sin(a).toFloat() to kotlin.math.cos(a).toFloat()
            val across = corners.map { (x, y) -> (x - pose.x) * nx + (y - pose.y) * ny }
            far = across.max() - across.min() - s.style.width
        }
        assertNotNull("the stroke along the ruler is not a line", shape)
        assertTrue("not a line: $shape", shape!!.contains("\"line\""))
        assertTrue("the line leaves the edge by $far pt", far <= slack)
    }

    /** Owner's feedback: with the ruler on, a stroke started near it (3 mm off, wandering) is straight along it. */
    @Test
    fun aWanderingStrokeStartedNearTheEdgeIsStraightAlongIt() {
        val pose = showRuler()
        val before = strokes()
        val middle = pose.x + RulerMath.RULER_LENGTH / 2
        val off = org.inkstead.app.ink.PenDefaults.mm(3f)
        val path = (0..30).map { i -> screen(middle - 150f + i * 10f, pose.y - off - i * 0.4f - kotlin.math.sin(i * 0.9f) * 4f) }
        touches.trace(path)
        assertLineOnEdge(pose, before)
    }

    /** T3: turned to 30°, the stroke follows the turned edge. */
    @Test
    fun aTurnedRulerGivesALineAtItsAngle() {
        var pose: RulerPose? = null
        compose.runOnUiThread {
            val v = touches.surface()
            val t = v.currentTransform
            val cx = t.toPageX(v.width / 2f)
            val cy = t.toPageY(v.height * 0.45f)
            val canvas = v.canvasController!!
            canvas.setRuler(RulerPose("ruler", cx - 150f, cy - 150f * kotlin.math.tan(Math.toRadians(30.0)).toFloat(), 30f))
            pose = canvas.state.ruler
        }
        compose.waitForIdle()
        val p = pose!!
        val before = strokes()
        val (ux, uy) = kotlin.math.cos(Math.toRadians(30.0)).toFloat() to kotlin.math.sin(Math.toRadians(30.0)).toFloat()
        // 2 pt on the drawing side (away from the body), along the edge, with a wobble.
        val path = (0..30).map { i ->
            val t = 60f + i * 8f
            val n = -2f - kotlin.math.sin(i * 0.7f) * 1.5f
            screen(p.x + ux * t - (-uy) * -n, p.y + uy * t + ux * n)
        }
        touches.trace(path)
        assertLineOnEdge(p, before)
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

    /** TalkBack: the ruler is a seek bar named "Ruler", its value the angle; a step turns it 15°. */
    @Test
    fun talkBackReadsTheRulerAndTurnsIt15Degrees() {
        showRuler()
        compose.waitForIdle()
        var found: Pair<Int, android.view.accessibility.AccessibilityNodeInfo>? = null
        compose.runOnUiThread {
            val provider = touches.surface().accessibilityNodeProvider
            val host = provider.createAccessibilityNodeInfo(android.view.accessibility.AccessibilityNodeProvider.HOST_VIEW_ID)!!
            found = (0 until host.childCount + 4).mapNotNull { id -> provider.createAccessibilityNodeInfo(id)?.let { id to it } }
                .firstOrNull { it.second.className == "android.widget.SeekBar" }
        }
        val (id, node) = found ?: error("no ruler node for TalkBack")
        assertEquals(context.getString(org.inkstead.app.R.string.cv_ruler), node.contentDescription.toString())
        assertEquals(0f, node.rangeInfo.current, 0.01f)
        assertTrue("no step forward", node.actionList.any { it.id == android.view.accessibility.AccessibilityNodeInfo.ACTION_SCROLL_FORWARD })
        compose.runOnUiThread {
            assertTrue(touches.surface().accessibilityNodeProvider.performAction(id, android.view.accessibility.AccessibilityNodeInfo.ACTION_SCROLL_FORWARD, null))
        }
        compose.waitForIdle()
        var angle = 0f
        compose.runOnUiThread { angle = touches.surface().canvasController!!.state.ruler!!.angleDeg }
        assertEquals(15f, angle, 0.01f)
    }
}
