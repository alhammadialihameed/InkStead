// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import android.view.HapticFeedbackConstants
import org.inkstead.app.R
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCanvasGeometry
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** More shapes (PEN-33): the panel's groups, shapes made tap by tap and the shapes' own handles. */
class MoreShapesTest {

    private object NoSaver : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
        override fun flush() {}
        override fun shutdown() {}
    }

    private lateinit var editor: EditorController
    private lateinit var canvas: CanvasController
    private lateinit var gestures: CanvasGestures
    private var clock = 0L

    @Before
    fun setUp() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Shapes").id)
        editor = EditorController(core, lib, nb, NoSaver, { it.run() }, canvas = StubCanvas)
        canvas = CanvasController(editor)
        gestures = CanvasGestures(canvas)
        canvas.refreshLayers()
    }

    /** A pen tap with the shape tool; taps are 1 s apart unless [gapMs] says otherwise. */
    private fun tap(x: Float, y: Float, gapMs: Long = 1000) {
        clock += gapMs
        gestures.down(EditorTool.Shapes, x, y, clock)
        gestures.up(x, y, clock + 30)
    }

    private fun shapes() = editor.scene.strokes().filter { it.shape != null }

    @Test
    fun thePanelHasThreeGroupsWithEveryNewShapeAndAName() {
        val groups = canvas.shapePanelGroups()
        assertEquals(listOf("basic", "lines", "marks"), groups.map { it.id })
        assertEquals(listOf("polyline", "polygon", "curve", "arc", "sine", "axes"), groups[1].kinds)
        assertEquals(listOf("pie", "brace", "callout", "speechBubble"), groups[2].kinds)
        val all = groups.flatMap { it.kinds }
        assertEquals(all.size, all.toSet().size)
        assertTrue(all.containsAll(canvas.shapeNewKinds()))
        assertEquals(8, canvas.shapeNewKinds().size)
        // Every shape has its own name, and each draws a glyph.
        for (k in all) {
            assertTrue(k, k == "axes" || shapeLabel(k) != R.string.cv_shape_axes)
            assertTrue(k, StubCanvasGeometry.panelShape(k, InkRect(0f, 0f, 30f, 30f)).outline.size >= 4)
        }
        assertEquals(R.string.cv_shape_group_lines, shapeGroupLabel("lines"))
        assertEquals(R.string.cv_shape_group_marks, shapeGroupLabel("marks"))
    }

    @Test
    fun aClosedPolylineIsMadeTapByTapAndClosesOnItsFirstPoint() {
        editor.selectTool(EditorTool.Shapes)
        canvas.setShapeKind("polygon")
        assertTrue(canvas.pointKindPicked)
        val before = shapes().size
        tap(100f, 100f)
        tap(220f, 100f)
        // The shape follows at once: two points already draw it, between taps too.
        assertNotNull(canvas.pointShapePreview())
        assertTrue(gestures.guides().items.any { it is OverlayItem.Line })
        tap(220f, 220f)
        assertEquals(6, canvas.state.pointShape.size)
        tap(104f, 102f)
        assertTrue(canvas.state.pointShape.isEmpty())
        assertEquals(before + 1, shapes().size)
        val m = Json.obj(shapes().last().shape!!)
        assertEquals("polygon", m["type"])
        assertEquals(true, m["closed"])
        assertEquals(3, (m["points"] as List<*>).size)
    }

    @Test
    fun aTapOnTheLastPointOrADoubleTapFinishesAndOnePointMakesNothing() {
        editor.selectTool(EditorTool.Shapes)
        canvas.setShapeKind("polyline")
        val before = shapes().size
        tap(100f, 300f)
        tap(200f, 360f)
        tap(203f, 362f)
        assertEquals(before + 1, shapes().size)
        assertEquals("polyline", Json.obj(shapes().last().shape!!)["type"])

        tap(100f, 500f)
        tap(300f, 500f)
        tap(300f, 520f, gapMs = 120)
        assertEquals(before + 2, shapes().size)
        assertTrue(canvas.state.pointShape.isEmpty())

        // One point: finishing makes nothing.
        tap(400f, 600f)
        canvas.finishPointShape()
        assertEquals(before + 2, shapes().size)
    }

    @Test
    fun switchingToolsOrShapesFinishesTheShapeAtItsLastPoint() {
        editor.selectTool(EditorTool.Shapes)
        canvas.setShapeKind("curve")
        val before = shapes().size
        tap(100f, 100f)
        tap(200f, 160f)
        tap(300f, 100f)
        editor.selectTool(EditorTool.Ballpoint)
        assertEquals(before + 1, shapes().size)
        assertEquals("curve", Json.obj(shapes().last().shape!!)["type"])
        assertTrue(canvas.state.pointShape.isEmpty())

        editor.selectTool(EditorTool.Shapes)
        tap(100f, 400f)
        tap(200f, 460f)
        canvas.setShapeKind("rectangle")
        assertEquals(before + 2, shapes().size)
        assertFalse(canvas.pointKindPicked)
    }

    /** T10 across pages: another page finishes the shape in hand on its own page; it never goes away. */
    @Test
    fun anotherPageFinishesTheShapeOnItsOwnPage() {
        editor.selectTool(EditorTool.Shapes)
        canvas.setShapeKind("polyline")
        val polylines = { shapes().count { Json.obj(it.shape!!)["type"] == "polyline" } }
        tap(100f, 100f)
        tap(200f, 160f)
        tap(300f, 100f)
        editor.addPage("blank")
        assertTrue(canvas.state.pointShape.isEmpty())
        assertEquals(1, editor.state.currentIndex)
        assertEquals("not on the new page", 0, polylines())
        editor.goToPage(0)
        assertEquals(1, polylines())
    }

    @Test
    fun overFiveHundredPointsAreThinnedAndSaidOnce() {
        editor.selectTool(EditorTool.Shapes)
        canvas.setShapeKind("polyline")
        for (i in 0 until 520) canvas.pointTap(40f + 30f * (i % 20), 100f + 40f * (i / 20), false)
        assertEquals(1040, canvas.state.pointShape.size)
        canvas.finishPointShape()
        assertEquals(CanvasNotice.PointsThinned, canvas.state.notice)
        val m = Json.obj(shapes().last().shape!!)
        assertEquals(StubCanvasGeometry.MAX_SHAPE_POINTS, (m["points"] as List<*>).size)
        // Once: a second thinned shape says nothing.
        canvas.noticeShown()
        for (i in 0 until 520) canvas.pointTap(40f + 30f * (i % 20), 600f + 40f * (i / 20), false)
        canvas.finishPointShape()
        assertNull(canvas.state.notice)
    }

    @Test
    fun aPiesAngleHandleSnapsShowsItsShareAndReshapesInOneUndoStep() {
        editor.selectTool(EditorTool.Shapes)
        canvas.setShapeKind("pie")
        gestures.down(EditorTool.Shapes, 100f, 100f, 0)
        gestures.move(300f, 300f, 40)
        gestures.up(300f, 300f, 80)
        val pie = shapes().last()
        assertTrue(editor.select(org.inkstead.app.ink.CanvasSelection(listOf(pie.id), emptyList())))

        val target = canvas.shapeTarget()
        assertNotNull(target)
        val angle = target!!.handles.single { it.id == "angle" }
        // Its handles are drawn on the page with the selection.
        assertTrue(gestures.guides().items.any { it is OverlayItem.Dot && it.ring })
        // 48 × 48 dp: a pen 20 dp off the handle still takes it.
        gestures.density = 1f
        gestures.scale = 1f
        assertTrue(gestures.handleDown(angle.x + target.dx + 20f, angle.y + target.dy))
        assertEquals(pie.id, gestures.draggedShape)

        // Straight down from the centre is half the pie.
        val first = gestures.handleMove(200f, 320f, all = false)
        assertFalse(first.stepped)
        assertTrue(first.overlay.items.any { it is OverlayItem.Label && it.text == "50 % · 50 %" })
        // Left of the centre: three quarters, a new 5 % step (a haptic tick).
        val second = gestures.handleMove(60f, 200f, all = false)
        assertTrue(second.stepped)
        assertTrue(second.overlay.items.any { it is OverlayItem.Label && it.text == "75 % · 25 %" })
        assertFalse(gestures.handleMove(60f, 201f, all = false).stepped)

        val strokes = editor.scene.strokes().size
        gestures.handleUp()
        assertNull(gestures.draggedShape)
        assertEquals(strokes, editor.scene.strokes().size)
        val reshaped = editor.scene[pie.id]!!
        assertEquals(75.0, (Json.obj(reshaped.shape!!)["percent"] as Number).toDouble(), 0.01)
        // Still selected, and one undo puts the pie back.
        assertEquals(listOf(pie.id), editor.state.selection?.ids)
        editor.undo()
        assertEquals(60.0, (Json.obj(editor.scene[pie.id]!!.shape!!)["percent"] as Number).toDouble(), 0.01)
    }

    @Test
    fun aMovedShapeKeepsItsHandlesOnItAndAScaledOneHasNone() {
        val outline = floatArrayOf(100f, 100f, 200f, 100f, 200f, 150f)
        // Drawn 2 pt wide and moved 40 pt right and 10 pt down.
        assertEquals(40f to 10f, shapeOffset(outline, InkRect(139f, 109f, 102f, 52f), 2f))
        assertNull(shapeOffset(outline, InkRect(139f, 109f, 204f, 104f), 2f))
        assertFalse(gestures.handleDown(0f, 0f))
    }

    /**
     * T12: a shape's own handle next to the selection box's corner never hides it, nor the other way:
     * the nearest wins (iOS and HarmonyOS take the same rule).
     */
    @Test
    fun theNearestHandleWinsOverTheBoxCorner() {
        assertFalse(shapeHandleWins(null, 3f))
        assertTrue(shapeHandleWins(2f, null))
        assertTrue(shapeHandleWins(2f, 3f))
        assertFalse(shapeHandleWins(4f, 3f))
        editor.selectTool(EditorTool.Shapes)
        canvas.setShapeKind("pie")
        gestures.down(EditorTool.Shapes, 100f, 100f, 0)
        gestures.move(300f, 300f, 40)
        gestures.up(300f, 300f, 80)
        val pie = shapes().last()
        assertTrue(editor.select(org.inkstead.app.ink.CanvasSelection(listOf(pie.id), emptyList())))
        val target = canvas.shapeTarget()!!
        val angle = target.handles.single { it.id == "angle" }
        gestures.density = 1f
        gestures.scale = 1f
        // On the handle: 0 pt; 10 pt off: 10 pt; out of the 24 pt reach: none.
        assertEquals(0f, gestures.handleDistance(angle.x + target.dx, angle.y + target.dy)!!, 0.01f)
        assertEquals(10f, gestures.handleDistance(angle.x + target.dx + 10f, angle.y + target.dy)!!, 0.01f)
        assertNull(gestures.handleDistance(angle.x + target.dx + 30f, angle.y + target.dy))
    }

    @Test
    fun handleLabelsAndTheSegmentTick() {
        assertEquals("60 % · 40 %", CanvasGestures.defaultHandleLabel("percent", 60f))
        assertEquals("Corner 40", CanvasGestures.defaultHandleLabel("cornerRadius", 40.2f))
        assertNull(CanvasGestures.defaultHandleLabel("none", 0f))
        assertEquals(HapticFeedbackConstants.SEGMENT_TICK, SegmentHaptic.constant(34))
        assertEquals(HapticFeedbackConstants.CLOCK_TICK, SegmentHaptic.constant(33))
    }

    @Test
    fun theStubMakesPointShapesAsTheCoreDoes() {
        val g = StubCanvasGeometry
        assertNull(g.pointShape("polyline", floatArrayOf(10f, 10f, 10f, 10f), false))
        assertEquals("add", g.pointShapeTap(floatArrayOf(0f, 0f, 100f, 0f), 50f, 50f, false))
        assertEquals("close", g.pointShapeTap(floatArrayOf(0f, 0f, 100f, 0f, 100f, 80f), 5f, 5f, false))
        assertEquals("finish", g.pointShapeTap(floatArrayOf(0f, 0f, 100f, 0f), 98f, 3f, false))
        assertEquals("finish", g.pointShapeTap(floatArrayOf(0f, 0f), 300f, 300f, true))
        val closed = g.pointShape("polyline", floatArrayOf(0f, 0f, 100f, 0f, 100f, 80f), true)!!
        assertEquals("polygon", closed.fit.kind)
        assertFalse(closed.thinned)
        assertEquals(3, g.shapeHandles(closed.fit.params).size)
        assertEquals("p1", g.shapeHandleAt(closed.fit.params, 96f, 4f, 22f))
    }
}
