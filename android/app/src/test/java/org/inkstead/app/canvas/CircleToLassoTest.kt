// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StrokeStyle
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCanvasGeometry
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import kotlin.math.cos
import kotlin.math.sin

/** Circle to lasso (PEN-35): a held loop around ink selects it instead of becoming ink. */
class CircleToLassoTest {

    private object NoSaver : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
        override fun flush() {}
        override fun shutdown() {}
    }

    private lateinit var editor: EditorController
    private lateinit var canvas: CanvasController
    private lateinit var gestures: CanvasGestures

    @Before
    fun setUp() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Circle").id)
        editor = EditorController(core, lib, nb, NoSaver, { it.run() }, canvas = StubCanvas)
        canvas = CanvasController(editor)
        gestures = CanvasGestures(canvas)
        canvas.refreshLayers()
    }

    /** A loop around ([cx], [cy]) turning [turnDeg] degrees: 350 nearly closes it. */
    private fun loop(cx: Float, cy: Float, rx: Float = 110f, ry: Float = 80f, turnDeg: Float = 350f): List<InkPoint> =
        (0..70).map { i ->
            val a = Math.toRadians((turnDeg * i / 70f).toDouble())
            InkPoint(cx + rx * cos(a).toFloat(), cy + ry * sin(a).toFloat(), 0.5f, Float.NaN, Float.NaN, i * 8)
        }

    private fun pen(tool: PenTool) = canvas.penStyle(StrokeStyle(tool, "#1A1A1AFF", 1.4f))

    /** The stub's seeded rectangle, at 360, 96 (150 × 90). */
    private fun rectangle() = editor.scene.strokes().single { it.shape != null }

    @Test
    fun aHeldLoopAroundAShapeSelectsItAndDrawsNothing() {
        val strokes = editor.scene.strokes().size
        val undo = editor.state.canUndo
        assertTrue(gestures.inkCircle(loop(435f, 141f), pen(PenTool.Ballpoint)))
        assertEquals(listOf(rectangle().id), editor.state.selection?.ids)
        // The loop's ink is never committed: nothing new, nothing to undo.
        assertEquals(strokes, editor.scene.strokes().size)
        assertEquals(undo, editor.state.canUndo)
        assertEquals(CanvasNotice.CircleSelectTip, canvas.state.notice)
        assertEquals(1, canvas.state.prefs.circleTipsShown)
    }

    @Test
    fun theTipShowsThreeTimes() {
        repeat(5) { k ->
            canvas.noticeShown()
            editor.clearSelection()
            assertTrue(gestures.inkCircle(loop(435f, 141f), pen(PenTool.Pencil)))
            if (k < CIRCLE_TIPS) assertEquals(CanvasNotice.CircleSelectTip, canvas.state.notice) else assertNull(canvas.state.notice)
        }
        assertEquals(CIRCLE_TIPS, canvas.state.prefs.circleTipsShown)
    }

    @Test
    fun anEmptyLoopAnOpenStrokeOrTheSwitchOffGoOnToHoldToShape() {
        // Around nothing: hold to shape makes it a circle as before.
        assertFalse(gestures.inkCircle(loop(150f, 650f), pen(PenTool.Ballpoint)))
        // Not closed: a hook around the shape.
        assertFalse(gestures.inkCircle(loop(435f, 141f, turnDeg = 200f), pen(PenTool.Ballpoint)))
        canvas.setPrefs(canvas.state.prefs.copy(circleToSelect = false))
        assertFalse(gestures.inkCircle(loop(435f, 141f), pen(PenTool.Ballpoint)))
        assertNull(editor.state.selection)
    }

    @Test
    fun tapeAndTheFillingHighlighterNeverSelect() {
        assertFalse(gestures.inkCircle(loop(435f, 141f), pen(PenTool.Tape)))
        editor.setHighlighterFill(true)
        assertFalse(gestures.inkCircle(loop(435f, 141f), pen(PenTool.Highlighter)))
        editor.setHighlighterFill(false)
        assertTrue(gestures.inkCircle(loop(435f, 141f), pen(PenTool.Highlighter)))
        assertTrue(StubCanvasGeometry.circleToLassoAllowed(PenTool.Watercolor, false))
    }

    @Test
    fun onlyRealLoopsCount() {
        fun flat(pts: List<InkPoint>) = FloatArray(pts.size * 2) { i -> if (i % 2 == 0) pts[i / 2].x else pts[i / 2].y }
        assertTrue(StubCanvasGeometry.isLoop(flat(loop(200f, 200f))))
        // Too small: an "o" in handwriting.
        assertFalse(StubCanvasGeometry.isLoop(flat(loop(200f, 200f, rx = 8f, ry = 6f))))
        // A straight line back and forth turns no way round.
        val zigzag = (0..20).map { i -> InkPoint(100f + (if (i <= 10) i else 20 - i) * 10f, 100f + (i % 2), 0.5f, 0f, 0f, i) }
        assertFalse(StubCanvasGeometry.isLoop(flat(zigzag)))
        assertEquals(22.68f, StubCanvasGeometry.circleToLassoClosePt(), 0.01f)
    }

    /** T12: "8 mm across" both ways, as the core: a small round loop or a long flat one is no circle. */
    @Test
    fun aLoopIsEightMillimetresAcrossBothWays() {
        val mm = 72f / 25.4f
        fun ellipse(w: Float, h: Float) = (0..80).flatMap { k ->
            val a = Math.PI * 2 * k / 80
            listOf(100f + w / 2 * cos(a).toFloat(), 100f + h / 2 * sin(a).toFloat())
        }.toFloatArray()
        assertTrue(StubCanvasGeometry.isLoop(ellipse(9 * mm, 9 * mm)))
        assertFalse(StubCanvasGeometry.isLoop(ellipse(6 * mm, 6 * mm)))
        assertFalse(StubCanvasGeometry.isLoop(ellipse(40 * mm, 5 * mm)))
    }
}
