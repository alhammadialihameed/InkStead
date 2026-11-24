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
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FingerDrawing
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The owner's feedback on fingers (iPhone and iPad, the same core): "every time I want to scroll, it says straight
 * line", and "with the ruler on, drawing should give a straight line". A scroll never shows the held finger's chip,
 * with or without a pen seen; a finger that draws along the ruler draws straight. Each test starts from a new
 * device's settings.
 */
@RunWith(AndroidJUnit4::class)
class FingerHintsTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private val touches by lazy { SurfaceTouches(compose) }
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext

    /** Every held-finger chip the surface asked for during the test. */
    private val chips = mutableListOf<String>()

    /** Opens a notebook with [penSeen] and Draw with finger at [finger]. */
    private fun open(penSeen: Boolean, finger: FingerDrawing = FingerDrawing.Automatic) {
        TouchTestSettings.resetAll(context)
        context.getSharedPreferences("inkstead", android.content.Context.MODE_PRIVATE).edit().putBoolean("penSeen", penSeen).commit()
        AppSettings.prefs(context).edit().putString(AppSettings.KEY_FINGER, finger.stored).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Fingers").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
        compose.runOnUiThread {
            val v = touches.surface()
            val shown = v.onModifierChip
            v.onModifierChip = { b, x, y ->
                if (b != null) chips += b
                shown?.invoke(b, x, y)
            }
        }
    }

    private fun strokes(): Int {
        var n = 0
        compose.runOnUiThread { n = controller.scene.strokes().size }
        return n
    }

    @Test
    fun oneFingerScrollsWithoutAHintAfterAPen() {
        open(penSeen = true)
        val before = strokes()
        val start = touches.transform()
        touches.drag(touches.at(0.5f, 0.75f), touches.at(0.5f, 0.35f))
        assertTrue("the page didn't scroll", touches.transform().offsetY != start.offsetY)
        assertEquals("a scroll showed the held finger's chip", emptyList<String>(), chips)
        assertEquals("a scroll drew", before, strokes())
    }

    @Test
    fun twoFingersScrollWithoutAHintWhenFingersDraw() {
        // A phone with no pen yet: Automatic lets one finger write, so two scroll.
        open(penSeen = false)
        val before = strokes()
        val start = touches.transform()
        touches.drag(touches.at(0.35f, 0.75f), touches.at(0.35f, 0.35f), points = 2)
        val now = touches.transform()
        assertTrue("two fingers didn't move the page", now.offsetY != start.offsetY || now.scale != start.scale)
        assertEquals("two fingers showed the held finger's chip", emptyList<String>(), chips)
        assertEquals("two fingers drew", before, strokes())
    }

    @Test
    fun aSecondFingerLandingLateStillScrollsWithoutAHint() {
        // The second finger of a two-finger scroll lands a moment after the first, which has begun to write.
        open(penSeen = false)
        val before = strokes()
        val start = touches.transform()
        val a = touches.at(0.35f, 0.75f)
        val b = touches.at(0.6f, 0.75f)
        touches.twoFingers(a, b, dy = -400f, secondAfterMs = 60)
        val now = touches.transform()
        assertTrue("two fingers didn't move the page", now.offsetY != start.offsetY || now.scale != start.scale)
        assertEquals("the second finger showed the held finger's chip", emptyList<String>(), chips)
        assertEquals("the first finger's start was kept as a stroke", before, strokes())
    }

    @Test
    fun aFingerDrawingAlongTheRulerIsStraight() {
        open(penSeen = false, finger = FingerDrawing.Always)
        var pose: RulerPose? = null
        compose.runOnUiThread {
            val v = touches.surface()
            val t = v.currentTransform
            val canvas = v.canvasController!!
            canvas.setRuler(RulerPose("ruler", t.toPageX(v.width / 2f) - RulerMath.RULER_LENGTH / 2, t.toPageY(v.height * 0.55f), 0f))
            pose = canvas.state.ruler
        }
        compose.waitForIdle()
        val p = pose!!
        val before = strokes()
        val middle = p.x + RulerMath.RULER_LENGTH / 2
        val path = (0..30).map { i ->
            var s = 0f to 0f
            compose.runOnUiThread {
                val v = touches.surface()
                val loc = IntArray(2).also { v.getLocationOnScreen(it) }
                s = loc[0] + v.currentTransform.toScreenX(middle - 150f + i * 10f) to loc[1] + v.currentTransform.toScreenY(p.y - 3f - kotlin.math.sin(i * 0.7f) * 1.5f)
            }
            s
        }
        touches.trace(path, tool = MotionEvent.TOOL_TYPE_FINGER)
        var after: RulerPose? = null
        compose.runOnUiThread { after = touches.surface().canvasController?.state?.ruler }
        assertEquals("the finger moved the ruler", p, after)
        assertEquals("no stroke kept", before + 1, strokes())
        var shape: String? = null
        compose.runOnUiThread { shape = controller.scene.strokes().last().shape }
        assertNotNull("the finger's stroke along the ruler is not a line", shape)
        assertTrue("not a line: $shape", shape!!.contains("\"line\""))
        assertEquals("drawing showed the held finger's chip", emptyList<String>(), chips)
    }
}
