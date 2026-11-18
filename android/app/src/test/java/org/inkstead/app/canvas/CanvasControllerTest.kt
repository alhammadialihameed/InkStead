// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorMessage
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.EraseFilter
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.MirrorAxis
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.RulerPose
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class CanvasControllerTest {

    private object NoSaver : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
        override fun flush() {}
        override fun shutdown() {}
    }

    private lateinit var editor: EditorController
    private lateinit var canvas: CanvasController
    private lateinit var gestures: CanvasGestures
    private val messages = ArrayList<EditorMessage>()

    private fun pts(vararg xy: Float) = (0 until xy.size / 2).map { InkPoint(xy[2 * it], xy[2 * it + 1], 0.5f, Float.NaN, Float.NaN, it * 8) }

    private fun line(y: Float, x0: Float = 100f, x1: Float = 300f) =
        (0..20).map { InkPoint(x0 + (x1 - x0) * it / 20, y, 0.5f, Float.NaN, Float.NaN, it * 8) }

    @Before
    fun setUp() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Canvas").id)
        editor = EditorController(core, lib, nb, NoSaver, { it.run() }, canvas = StubCanvas)
        editor.onMessage = { messages += it }
        canvas = CanvasController(editor)
        gestures = CanvasGestures(canvas)
        canvas.refreshLayers()
    }

    @Test
    fun theStubFakesOneLayerOneTextBoxAndOneShape() {
        assertTrue(canvas.isAvailable)
        assertEquals(1, canvas.liveLayers.size)
        val objects = editor.scene.objects()
        assertEquals(1, objects.size)
        assertEquals(ObjectKind.Text, objects[0].kind)
        assertEquals(1, editor.scene.strokes().count { it.shape != null })
        assertEquals(EditorTool.entries.size, canvas.tools.size)
    }

    @Test
    fun layersAddHideLockAndMergeDown() {
        canvas.addLayer("Notes")
        assertEquals(2, canvas.liveLayers.size)
        val top = canvas.liveLayers.last()
        assertEquals("Notes", top.name)
        assertEquals(top.id, canvas.state.activeLayer)
        editor.commitStroke(line(400f))
        val stroke = editor.scene.strokes().last()
        assertEquals(top.id, stroke.layer)

        canvas.setLayerLocked(top.id, true)
        messages.clear()
        assertNull(editor.commitStroke(line(420f)))
        assertTrue(EditorMessage.LayerLocked in messages)
        canvas.setLayerLocked(top.id, false)

        canvas.setLayerHiddenOnPage(top.id, true)
        assertTrue(stroke.id in editor.scene.untouchable())
        canvas.setLayerHiddenOnPage(top.id, false)

        canvas.mergeLayerDown(top.id)
        assertEquals(1, canvas.liveLayers.size)
        assertFalse(canvas.deleteLayer(canvas.liveLayers.single().id))
    }

    @Test
    fun deletedLayersCanComeBack() {
        canvas.addLayer("Draft")
        val id = canvas.liveLayers.last().id
        assertTrue(canvas.deleteLayer(id))
        assertEquals(listOf(id), canvas.deletedLayers.map { it.id })
        canvas.restoreLayer(id)
        assertEquals(2, canvas.liveLayers.size)
    }

    @Test
    fun lassoActionsReorderGroupLockAndAlign() {
        editor.commitStroke(line(400f))
        editor.commitStroke(line(500f, 150f, 250f))
        assertTrue(editor.lasso(floatArrayOf(50f, 350f, 350f, 350f, 350f, 550f, 50f, 550f)))
        assertEquals(2, editor.state.selection!!.size)
        canvas.align("left")
        val lefts = editor.state.selection!!.ids.map { editor.scene[it]!!.bbox.x }
        assertEquals(lefts[0], lefts[1], 0.5f)
        canvas.group()
        val groups = editor.state.selection!!.ids.mapNotNull { editor.scene[it]?.group }.distinct()
        assertEquals(1, groups.size)
        canvas.ungroup()
        assertTrue(editor.state.selection!!.ids.all { editor.scene[it]?.group == null })
        canvas.reorder("back")
        canvas.setLocked(true)
        assertNull(editor.state.selection)
    }

    @Test
    fun copyAndPasteAFragment() {
        editor.commitStroke(line(400f))
        editor.lasso(floatArrayOf(50f, 350f, 350f, 350f, 350f, 450f, 50f, 450f))
        val (fragment, svg) = canvas.copy()!!
        assertTrue(canvas.isFragment(fragment))
        assertTrue(svg.startsWith("<svg"))
        val before = editor.scene.strokes().size
        assertTrue(canvas.paste(fragment, 100f, 600f))
        assertEquals(before + 1, editor.scene.strokes().size)
        assertEquals(1, editor.state.selection!!.size)
        assertFalse(canvas.paste("plain text", 0f, 0f))
    }

    @Test
    fun eraseAllHighlightsKeepsInk() {
        editor.commitStroke(line(400f))
        editor.setPenType(PenTool.Highlighter)
        editor.commitStroke(line(450f))
        val filter = EraseFilter(highlights = true)
        assertEquals(1, canvas.countMatching(filter))
        assertEquals(1, canvas.eraseAll(filter))
        assertTrue(editor.scene.strokes().none { it.style.tool == PenTool.Highlighter })
        assertTrue(editor.scene.strokes().any { it.style.tool == PenTool.Ballpoint && it.shape == null })
        assertEquals(CanvasNotice.Erased, canvas.state.notice)
    }

    /** Eraser T3: one motion down through three strokes cuts each, and one undo brings all three back. */
    @Test
    fun oneEraserMotionAcrossThreeStrokesIsOneUndo() {
        val before = editor.scene.strokes().map { it.id }.toSet()
        for (y in listOf(400f, 440f, 480f)) editor.commitStroke(line(y))
        val drawn = editor.scene.strokes().map { it.id }.toSet()
        assertEquals(before.size + 3, drawn.size)
        editor.selectTool(EditorTool.Eraser)
        editor.erase((0..20).map { InkPoint(200f, 380f + it * 6f, 0.5f, Float.NaN, Float.NaN, it * 8) })
        val cut = editor.scene.strokes().map { it.id }.toSet()
        assertTrue("the motion did not reach all three", (drawn - before).none { it in cut })
        assertEquals("each stroke is not two pieces", before.size + 6, cut.size)
        editor.undo()
        assertEquals("one undo did not bring back all three", drawn, editor.scene.strokes().map { it.id }.toSet())
    }

    /** Eraser T7: with no filter, "erase all" is Clear page, and one undo restores the page. */
    @Test
    fun clearPageTakesEveryStrokeInOneUndo() {
        for (y in listOf(400f, 440f)) editor.commitStroke(line(y))
        editor.setPenType(PenTool.Highlighter)
        editor.commitStroke(line(480f))
        val drawn = editor.scene.strokes().map { it.id }.toSet()
        assertFalse(EraseFilter.None.isActive)
        assertEquals(drawn.size, canvas.countMatching(EraseFilter.None))
        assertEquals(drawn.size, canvas.eraseAll(EraseFilter.None))
        assertTrue("the page is not clear", editor.scene.strokes().isEmpty())
        assertEquals("the text box is not ink", 1, editor.scene.objects().size)
        editor.undo()
        assertEquals("one undo did not restore the page", drawn, editor.scene.strokes().map { it.id }.toSet())
    }

    @Test
    fun aTextBoxTakesTypingAsSplices() {
        val o = canvas.addTextBox(100f, 700f)!!
        assertEquals(TextTarget(o.id), canvas.state.editing)
        canvas.editText(o.id, null, "", "Hello")
        canvas.editText(o.id, null, "Hello", "Hello world")
        assertEquals("Hello world", canvas.objectText(o.id, null))
        canvas.stopEditing()
        assertNotNull(editor.scene.objectOf(o.id))
        // An empty box goes away.
        val empty = canvas.addTextBox(100f, 760f)!!
        canvas.stopEditing()
        assertNull(editor.scene.objectOf(empty.id))
    }

    @Test
    fun tablesAndCheckboxes() {
        val t = canvas.addTable(80f, 300f, 3, 2, rtl = true)!!
        val layout = TableLayout.of(editor.scene.objectOf(t.id)!!)
        assertEquals(3, layout.rows.size)
        assertTrue(layout.rtl)
        canvas.editText(t.id, layout.key(1, 0), "", "Water")
        assertEquals("Water", canvas.objectText(t.id, layout.key(1, 0)))
        assertTrue(canvas.tableMarkdown(t.id).contains("Water"))
        // The menu uses the core's op names; a row added and moved keeps its cells.
        canvas.tableEdit(t.id, "insertRow", 3)
        assertEquals(4, TableLayout.of(editor.scene.objectOf(t.id)!!).rows.size)
        canvas.tableEdit(t.id, "moveRow", 1, 2)
        val moved = TableLayout.of(editor.scene.objectOf(t.id)!!)
        assertEquals("Water", canvas.objectText(t.id, moved.key(2, 0)))
        canvas.tableEdit(t.id, "addRow", 0)
        assertEquals(4, TableLayout.of(editor.scene.objectOf(t.id)!!).rows.size)

        val box = canvas.addCheckbox(60f, 200f)!!
        val check = pts(60f, 208f, 64f, 213f, 67f, 216f, 72f, 206f, 76f, 196f, 79f, 190f)
        assertEquals(box.id, canvas.checkMarkTarget(check))
        assertTrue(gestures.inkUp(check, canvas.penStyle(editor.state.penStyle)))
        assertEquals(true, org.inkstead.app.ink.Json.obj(editor.scene.objectOf(box.id)!!.json)["checked"])
    }

    @Test
    fun aRowOrColumnActionKeepsTypingInTheCellItLeavesYouIn() {
        // Table T2 (#173): the bar's actions keep the cell open, in the new or neighbouring cell.
        val t = canvas.addTable(80f, 300f, 3, 2, rtl = false)!!
        fun layout() = TableLayout.of(editor.scene.objectOf(t.id)!!)
        fun at() = layout().indexOf(canvas.state.editing?.cell)
        canvas.startEditing(t.id, layout().key(1, 0))
        canvas.editText(t.id, layout().key(1, 0), "", "Hi")
        canvas.tableAction(canvas.state.editing!!, "insertRow", 2)
        assertEquals(4, layout().rows.size)
        assertEquals("typing did not go on in the new row", 2 to 0, at())
        assertEquals("", canvas.objectText(t.id, canvas.state.editing!!.cell))
        canvas.tableAction(canvas.state.editing!!, "insertCol", 1)
        assertEquals(3, layout().cols.size)
        assertEquals(2 to 1, at())
        canvas.tableAction(canvas.state.editing!!, "moveRow", 2, 1)
        assertEquals(1 to 1, at())
        // Deleting the last row keeps typing in the row that is now last; nothing closes.
        canvas.startEditing(t.id, layout().key(3, 2))
        canvas.tableAction(canvas.state.editing!!, "deleteRow", 3)
        assertEquals(3, layout().rows.size)
        assertEquals(2 to 2, at())
        canvas.tableAction(canvas.state.editing!!, "deleteCol", 2)
        assertEquals(2 to 1, at())
        assertEquals(t.id, canvas.state.editing?.objectId)
        assertEquals(2 to 0, TableLayout.cellAfter("insertRow", 1, 0))
        assertEquals(1 to 3, TableLayout.cellAfter("moveCol", 1, 0, 3))
    }

    @Test
    fun thePlusButtonsAddARowOrAColumnAtTheEnd() {
        // Table T5: at the end, and typing goes on in the new cell, in the same column or row.
        val t = canvas.addTable(80f, 300f, 2, 3, rtl = false)!!
        fun layout() = TableLayout.of(editor.scene.objectOf(t.id)!!)
        fun at() = layout().indexOf(canvas.state.editing?.cell)
        canvas.startEditing(t.id, layout().key(0, 1))
        canvas.tableAddAtEnd(canvas.state.editing!!, row = true)
        assertEquals(3, layout().rows.size)
        assertEquals(2 to 1, at())
        canvas.tableAddAtEnd(canvas.state.editing!!, row = false)
        assertEquals(4, layout().cols.size)
        assertEquals(2 to 3, at())
        // Where they sit: past the right (or, right to left, the left) edge and under the bottom.
        val v = org.inkstead.app.ink.ViewTransform(2f, 10f, 20f)
        val (column, row) = org.inkstead.app.editor.TablePlus.centres(layout(), v, 30f)
        assertEquals(10f + (80f + layout().width) * 2f + 30f, column.first, 0.01f)
        assertEquals(20f + (300f + layout().height / 2f) * 2f, column.second, 0.01f)
        assertEquals(20f + (300f + layout().height) * 2f + 30f, row.second, 0.01f)
        val rtl = TableLayout.of(canvas.addTable(80f, 500f, 2, 2, rtl = true)!!)
        assertEquals(10f + 80f * 2f - 30f, org.inkstead.app.editor.TablePlus.centres(rtl, v, 30f).first.first, 0.01f)
    }

    @Test
    fun tabMovesToTheNextCellAndAddsARowAtTheEnd() {
        // Table T4: Tab, Shift+Tab, and Tab in the last cell adds a row.
        val t = canvas.addTable(80f, 300f, 2, 2, rtl = false)!!
        fun layout() = TableLayout.of(editor.scene.objectOf(t.id)!!)
        fun at() = layout().indexOf(canvas.state.editing?.cell)
        canvas.startEditing(t.id, layout().key(0, 0))
        assertTrue(canvas.tableTab(canvas.state.editing!!, back = false))
        assertEquals(0 to 1, at())
        canvas.tableTab(canvas.state.editing!!, back = false)
        assertEquals("Tab does not go on to the next row", 1 to 0, at())
        canvas.tableTab(canvas.state.editing!!, back = true)
        assertEquals(0 to 1, at())
        canvas.startEditing(t.id, layout().key(1, 1))
        canvas.tableTab(canvas.state.editing!!, back = false)
        assertEquals(3, layout().rows.size)
        assertEquals(2 to 0, at())
        // Shift+Tab in the first cell stays there.
        canvas.startEditing(t.id, layout().key(0, 0))
        canvas.tableTab(canvas.state.editing!!, back = true)
        assertEquals(0 to 0, at())
        // Not a cell: Tab is left to the field.
        assertFalse(canvas.tableTab(TextTarget(t.id, null), back = false))
    }

    /** Two strokes read as a formula, placed under them as the math sheet does. */
    private fun formulaFromStrokes(): Pair<String, List<String>> {
        editor.commitStroke(line(400f))
        editor.commitStroke(line(420f))
        val strokes = editor.scene.strokes().takeLast(2).map { it.id }
        val json = org.inkstead.app.ink.Json.write(
            linkedMapOf("type" to "math", "x" to 100, "y" to 430, "w" to 80, "h" to 24, "rot" to 0, "latex" to "x+1", "fromStrokes" to strokes),
        )
        val formula = canvas.addObjectJson(json)!!
        return formula.id to strokes
    }

    @Test
    fun aFormulaGoesBackToItsHandwriting() {
        // Formula T6: the formula goes, the strokes it was read from stay and are selected.
        val (formula, strokes) = formulaFromStrokes()
        assertEquals(strokes, canvas.formulaStrokes(formula))
        assertTrue(canvas.formulaBackToInk(formula))
        assertNull("the formula is still on the page", editor.scene.objectOf(formula))
        strokes.forEach { assertNotNull("the stroke $it went", editor.scene[it]) }
        assertEquals(strokes.toSet(), editor.state.selection?.ids?.toSet())
        // One undo brings the formula back.
        editor.undo()
        assertNotNull(editor.scene.objectOf(formula))
    }

    @Test
    fun aFormulaWithoutItsStrokesHasNothingToGoBackTo() {
        val (formula, strokes) = formulaFromStrokes()
        // The strokes were erased since: nothing to go back to, and the formula stays.
        editor.select(org.inkstead.app.ink.CanvasSelection(strokes, emptyList()))
        editor.deleteSelection()
        assertTrue(canvas.formulaStrokes(formula).isEmpty())
        assertFalse(canvas.formulaBackToInk(formula))
        assertNotNull(editor.scene.objectOf(formula))
        // A typed formula has none either.
        val typed = canvas.addObjectJson(org.inkstead.app.ink.Json.write(linkedMapOf("type" to "math", "x" to 100, "y" to 600, "w" to 80, "h" to 24, "rot" to 0, "latex" to "2")))!!
        assertTrue(canvas.formulaStrokes(typed.id).isEmpty())
    }

    @Test
    fun theHandwritingPreviewKeepsItsProportions() {
        // Formula T3: the preview is at most 96 dp tall and keeps the strokes' shape.
        val (w, h) = org.inkstead.app.math.MathHandwriting.size(InkRect(200f, 300f, 100f, 30f), 320f)!!
        assertEquals(158f, w, 0.5f)
        assertEquals(53f, h, 0.5f)
        val (tw, th) = org.inkstead.app.math.MathHandwriting.size(InkRect(0f, 0f, 400f, 400f), 320f)!!
        assertEquals(org.inkstead.app.math.MathHandwriting.MAX_HEIGHT, th, 0.5f)
        assertEquals(th, tw, 0.5f)
        assertNull(org.inkstead.app.math.MathHandwriting.size(null, 320f))
    }

    @Test
    fun theShapeToolDrawsPanelShapesAndConnectors() {
        editor.selectTool(EditorTool.Shapes)
        canvas.setShapeKind("rectangle")
        val before = editor.scene.strokes().size
        gestures.scale = 2f
        gestures.down(EditorTool.Shapes, 100f, 400f, 0)
        val preview = gestures.move(200f, 480f, 50)
        assertTrue(preview.hidesInk)
        gestures.up(200f, 480f, 80)
        assertEquals(before + 1, editor.scene.strokes().size)
        val shape = editor.scene.strokes().last()
        assertNotNull(shape.shape)

        canvas.setShapeKind("connector")
        gestures.down(EditorTool.Shapes, 100f, 440f, 0)
        gestures.move(300f, 600f, 40)
        gestures.up(300f, 600f, 60)
        assertTrue(editor.scene.objects().any { it.kind == ObjectKind.Connector })
    }

    @Test
    fun aHeldFingerKeepsProportionsOrGrowsTheShapeFromItsCenter() {
        val keep = org.inkstead.app.inktools.FingerModifiers.KEEP_PROPORTIONS
        val center = org.inkstead.app.inktools.FingerModifiers.FROM_CENTER
        // The box itself (PEN-31): square on the longer side towards the pen, or around pen-down.
        assertEquals(InkRect(100f, 400f, 100f, 80f), CanvasGestures.shapeRect(100f, 400f, 200f, 480f, "nothing"))
        assertEquals(InkRect(100f, 400f, 100f, 100f), CanvasGestures.shapeRect(100f, 400f, 200f, 480f, keep))
        assertEquals(InkRect(40f, 340f, 60f, 60f), CanvasGestures.shapeRect(100f, 400f, 70f, 340f, keep))
        assertEquals(InkRect(0f, 320f, 200f, 160f), CanvasGestures.shapeRect(100f, 400f, 200f, 480f, center))

        editor.selectTool(EditorTool.Shapes)
        canvas.setShapeKind("rectangle")
        gestures.scale = 2f
        // Held from pen-down: a square.
        gestures.down(EditorTool.Shapes, 100f, 400f, 0)
        gestures.shapeBehavior = keep
        gestures.move(200f, 480f, 50)
        gestures.up(200f, 480f, 80)
        val square = editor.scene.strokes().last().bbox
        assertEquals(square.width, square.height, 1f)
        assertEquals(100f, square.width, 6f)

        // Landing mid-drag: the preview follows at once, and the rectangle grows around pen-down.
        gestures.down(EditorTool.Shapes, 300f, 300f, 0)
        val plain = gestures.move(340f, 320f, 30)
        gestures.shapeBehavior = center
        val grown = gestures.refresh(40)
        assertTrue(grown.hidesInk)
        val width: (Overlay) -> Float = { o -> o.items.filterIsInstance<OverlayItem.Line>().first().xy.let { xy -> xy.filterIndexed { i, _ -> i % 2 == 0 }.let { it.max() - it.min() } } }
        assertEquals(2f, width(grown) / width(plain), 0.05f)
        gestures.up(340f, 320f, 60)
        val around = editor.scene.strokes().last().bbox
        assertEquals(300f, around.x + around.width / 2, 1f)
        assertEquals(300f, around.y + around.height / 2, 1f)
        assertEquals(80f, around.width, 6f)

        // The next shape starts without it; lines run from pen-down to the pen as before.
        canvas.setShapeKind("line")
        gestures.down(EditorTool.Shapes, 100f, 600f, 0)
        assertEquals("nothing", gestures.shapeBehavior)
        gestures.shapeBehavior = keep
        gestures.move(200f, 640f, 40)
        gestures.up(200f, 640f, 60)
        val line = editor.scene.strokes().last().bbox
        assertTrue(line.width > line.height + 30f)
    }

    @Test
    fun holdToSnapTurnsAStrokeIntoAShape() {
        val style = canvas.penStyle(editor.state.penStyle)
        val stroke = line(500f)
        gestures.inkDown(stroke.first().x, stroke.first().y, 0)
        gestures.inkMove(stroke, FloatArray(0), style, 160)
        // The core said the stroke rested long enough (#196).
        val overlay = gestures.inkHold(stroke, style)
        assertNotNull(overlay)
        assertTrue(gestures.holding)
        val before = editor.scene.strokes().size
        assertTrue(gestures.inkUp(stroke, style))
        assertEquals(before + 1, editor.scene.strokes().size)
        assertNotNull(editor.scene.strokes().last().shape)
    }

    @Test
    fun rulerAndMirrorGoIntoTheCommit() {
        canvas.setRuler(RulerPose("ruler", 100f, 300f, 0f))
        assertTrue(gestures.rulerHit(150f, 320f))
        assertEquals(RulerPose("ruler", 100f, 300f, 0f), editor.commitOptions().ruler)
        canvas.setRuler(null)
        canvas.setMirror(MirrorAxis("vertical", 300f, 400f))
        val before = editor.scene.strokes().size
        editor.commitStroke(line(500f, 100f, 200f))
        assertEquals(before + 2, editor.scene.strokes().size)
        val pair = editor.scene.strokes().takeLast(2)
        assertEquals(pair[0].bbox.x, 600f - pair[1].bbox.right, 0.01f)
    }

    @Test
    fun aStrokeTenMillimetresFromTheRulerKeepsItsPoints() {
        // Ruler T2: away from the edge nothing changes.
        canvas.setRuler(RulerPose("ruler", 100f, 300f, 0f))
        val away = 300f - org.inkstead.app.ink.PenDefaults.mm(10f)
        val wobbly = (0..20).map { InkPoint(120f + it * 10f, away + kotlin.math.sin(it * 0.6f) * 3f, 0.5f, Float.NaN, Float.NaN, it * 8) }
        val kept = editor.commitStroke(wobbly)!!
        assertNull("a stroke 10 mm away became a line", kept.shape)
        assertTrue("the wobble was flattened", kept.bbox.height > 4f)
        assertEquals("the stroke moved to the edge", away, kept.bbox.y + kept.bbox.height / 2, 3f)
    }

    @Test
    fun aStrokeAlongTheRulerAt30DegreesFollows30() {
        // Ruler T3: the line turns with the ruler.
        val a = Math.toRadians(30.0)
        val (ux, uy) = kotlin.math.cos(a).toFloat() to kotlin.math.sin(a).toFloat()
        canvas.setRuler(RulerPose("ruler", 100f, 300f, 30f))
        // Just outside the edge (the body is on the other side), with a wobble.
        val along = (0..20).map {
            val t = 20f + it * 12f
            val off = -2f + kotlin.math.sin(it * 0.7f)
            InkPoint(100f + ux * t + uy * off, 300f + uy * t - ux * off, 0.5f, Float.NaN, Float.NaN, it * 8)
        }
        val kept = editor.commitStroke(along)!!
        val shape = org.inkstead.app.ink.Json.obj(kept.shape!!)
        assertEquals("line", shape["type"])
        @Suppress("UNCHECKED_CAST")
        val pts = (shape["points"] as List<List<Number>>).map { it[0].toFloat() to it[1].toFloat() }
        val angle = Math.toDegrees(kotlin.math.atan2((pts[1].second - pts[0].second).toDouble(), (pts[1].first - pts[0].first).toDouble()))
        assertEquals(30.0, angle, 0.01)
    }

    @Test
    fun turningTheRulerSnapsTo15DegreeSteps() {
        // Ruler T5: two fingers turn it; near a 15° step it snaps there, with a tick.
        fun turn(by: Double): Pair<Float, Boolean> {
            canvas.setRuler(RulerPose("ruler", 100f, 300f, 0f))
            val (cx, cy) = RulerMath.center(canvas.state.ruler!!)
            val start = listOf(cx - 50f to cy, cx + 50f to cy)
            gestures.rulerDragStart(start)
            val a = Math.toRadians(by)
            val c = kotlin.math.cos(a).toFloat() * 50f
            val s = kotlin.math.sin(a).toFloat() * 50f
            gestures.rulerDrag(listOf(cx - c to cy - s, cx + c to cy + s))
            val ticked = gestures.rulerDragEnd()
            return canvas.state.ruler!!.angleDeg to ticked
        }
        val (near30, ticked) = turn(29.0)
        assertEquals(30f, near30, 0.001f)
        assertTrue("no tick on the snap", ticked)
        val (free, quiet) = turn(37.0)
        assertEquals(37f, free, 0.01f)
        assertFalse(quiet)
    }

    @Test
    fun aTypedAngleIsKept() {
        // Ruler T5: 37.5° typed is kept, about the ruler's middle, with no snap.
        canvas.setRuler(RulerPose("ruler", 100f, 300f, 0f))
        val (cx, cy) = RulerMath.center(canvas.state.ruler!!)
        canvas.setRulerAngle(RulerMath.typedAngle("37,5°")!!)
        val pose = canvas.state.ruler!!
        assertEquals(37.5f, pose.angleDeg, 0.001f)
        val (mx, my) = RulerMath.center(pose)
        assertEquals(cx, mx, 0.01f)
        assertEquals(cy, my, 0.01f)
    }

    @Test
    fun draggedPastTheScreenTheRulerKeepsTwoCentimetres() {
        // Ruler T7: one finger drags it far off the right; 2 cm stays on screen.
        val screen = InkRect(0f, 0f, 800f, 1000f)
        canvas.setRuler(RulerPose("ruler", 100f, 300f, 0f))
        gestures.rulerDragStart(listOf(200f to 320f))
        gestures.rulerDrag(listOf(2000f to 320f), screen)
        gestures.rulerDrag(listOf(4000f to 320f), screen)
        gestures.rulerDragEnd()
        val pose = canvas.state.ruler!!
        assertTrue(RulerMath.showsEnough(pose, screen))
        assertEquals(RulerMath.KEEP_VISIBLE, RulerMath.visibleSize(RulerMath.outline(pose), screen).first, 1f)
    }

    @Test
    fun tapeOpensWithATapAndNeverSavesThat() {
        val before = editor.scene.strokes().size
        gestures.down(EditorTool.Tape, 100f, 300f, 0)
        gestures.move(300f, 302f, 40)
        gestures.up(300f, 302f, 50)
        assertEquals(before + 1, editor.scene.strokes().size)
        val tape = editor.scene.strokes().last()
        assertEquals(PenTool.Tape, tape.style.tool)
        assertEquals(tape.bbox.y + tape.bbox.height / 2, 300f, 1f)
        gestures.down(EditorTool.Tape, 200f, 300f, 100)
        gestures.up(200f, 300f, 120)
        assertEquals(setOf(tape.id), canvas.state.openTape)
        canvas.closeAllTape()
        assertTrue(canvas.state.openTape.isEmpty())
    }

    @Test
    fun aDragWithTheTextToolMakesAFixedWidthBox() {
        // Text T1: a drag makes a box as wide as the drag, from its left edge, open for typing;
        // its height still grows with the text (h null).
        val before = editor.scene.objects().map { it.id }.toSet()
        gestures.scale = 1f
        gestures.down(EditorTool.Text, 300f, 500f, 0)
        for (k in 1..10) gestures.move(300f - k * 18f, 500f + k, k * 8L)
        gestures.up(120f, 510f, 100)
        val box = editor.scene.objects().single { it.id !in before }
        assertEquals(ObjectKind.Text, box.kind)
        assertEquals(120f, box.x, 0.5f)
        assertEquals(500f, box.y, 0.5f)
        assertEquals(180f, box.w, 0.5f)
        assertTrue(box.json.contains("\"h\":null"))
        assertEquals(box.id, canvas.state.editing?.objectId)
        // The rule itself: a short drag makes nothing; a narrow one is 60 pt wide at least.
        assertNull(CanvasGestures.textBoxDrag(100f, 100f, 120f, 110f))
        assertEquals(100f to 60f, CanvasGestures.textBoxDrag(100f, 100f, 110f, 200f))
        assertEquals(50f to 250f, CanvasGestures.textBoxDrag(300f, 100f, 50f, 100f))
    }

    @Test
    fun aTapWithTheTextToolMakesABoxThatGrows() {
        // Text T1: a tap makes a box 240 pt wide whose height grows with its text.
        val before = editor.scene.objects().map { it.id }.toSet()
        gestures.down(EditorTool.Text, 100f, 600f, 0)
        gestures.up(100f, 600f, 60)
        val box = editor.scene.objects().single { it.id !in before }
        assertEquals(240f, box.w, 0.5f)
        assertTrue(box.json.contains("\"h\":null"))
    }

    /** A tape strip dragged from ([x0], [y]) to ([x1], [y]) with a wobble, as the pen draws it. */
    private fun dragTape(x0: Float, x1: Float, y: Float, t0: Long = 0) {
        gestures.down(EditorTool.Tape, x0, y, t0)
        for (k in 1..20) gestures.move(x0 + (x1 - x0) * k / 20, y + kotlin.math.sin(k.toFloat()) * 6f, t0 + k * 8L)
        gestures.up(x1, y, t0 + 200)
    }

    @Test
    fun aStraightTapeStripHasTwoPoints() {
        // Tape T5: straight by default, freehand follows the pen.
        val drawn = (0..20).map { InkPoint(100f + it * 10f, 300f + kotlin.math.sin(it.toFloat()) * 6f, 0.5f, Float.NaN, Float.NaN, it * 8) }
        val straight = CanvasGestures.tapeStrip(drawn, straight = true, ex = 300f, ey = 300f)
        assertEquals(2, straight.size)
        assertEquals(drawn.first(), straight.first())
        assertEquals(300f, straight.last().x, 0.01f)
        assertEquals(drawn, CanvasGestures.tapeStrip(drawn, straight = false, ex = 300f, ey = 300f))
        // On the page: the straight strip is as tall as the tape, the freehand one follows the wobble.
        val width = canvas.state.prefs.tapeWidth
        dragTape(100f, 300f, 300f)
        assertEquals(width, editor.scene.strokes().last().bbox.height, 2f)
        canvas.setPrefs(canvas.state.prefs.copy(tapeStraight = false))
        dragTape(100f, 300f, 400f, 1000)
        assertTrue(editor.scene.strokes().last().bbox.height > width + 6f)
    }

    @Test
    fun theEraserRemovesTape() {
        // Tape T6.
        dragTape(100f, 300f, 300f)
        val tape = editor.scene.strokes().last()
        assertEquals(PenTool.Tape, tape.style.tool)
        if (editor.state.eraserMode != org.inkstead.app.ink.EraserMode.WholeStroke) editor.toggleEraserMode()
        editor.erase(pts(200f, 280f, 200f, 300f, 200f, 320f))
        assertNull("the eraser left the tape", editor.scene[tape.id])
        assertTrue(editor.scene.strokes().none { it.style.tool == PenTool.Tape })
    }

    @Test
    fun threeHundredTapesOpenAndCloseUnder100Ms() {
        // Tape T3: show or hide all, for the page.
        for (i in 0 until 300) dragTape(40f + (i / 60) * 110f, 140f + (i / 60) * 110f, 60f + (i % 60) * 12f, i * 1000L)
        val tapes = editor.scene.strokes().count { it.style.tool == PenTool.Tape }
        assertEquals(300, tapes)
        val t0 = System.nanoTime()
        canvas.openAllTape()
        val t1 = System.nanoTime()
        assertEquals(300, canvas.state.openTape.size)
        canvas.closeAllTape()
        val t2 = System.nanoTime()
        assertTrue(canvas.state.openTape.isEmpty())
        assertTrue("opening 300 tapes took ${(t1 - t0) / 1_000_000} ms", t1 - t0 < 100_000_000)
        assertTrue("closing 300 tapes took ${(t2 - t1) / 1_000_000} ms", t2 - t1 < 100_000_000)
    }

    @Test
    fun tapeIsAButtonThatSaysCoveredOrRevealed() {
        // Tape accessibility: a state for TalkBack and a 48 dp touch area even for a thin strip.
        val covered = org.inkstead.app.a11y.PageObjectA11y.tape("t1", open = false)
        assertTrue(covered.isTape)
        assertFalse(covered.open)
        assertEquals("", covered.text)
        assertFalse(org.inkstead.app.a11y.PageObjectA11y(isImage = false, text = "Hi").isTape)
        assertEquals(81 to 129, org.inkstead.app.a11y.PageObjectA11y.touchSpan(100, 110, 48))
        assertEquals(100 to 200, org.inkstead.app.a11y.PageObjectA11y.touchSpan(100, 200, 48))
    }

    @Test
    fun theLaserLeavesNothingOnThePage() {
        val before = editor.scene.strokes().size
        gestures.down(EditorTool.Laser, 100f, 100f, 0)
        gestures.move(140f, 120f, 30)
        val after = gestures.up(150f, 130f, 40)
        assertFalse(after.isEmpty)
        assertTrue(gestures.laserOverlay(10_000).isEmpty)
        assertEquals(before, editor.scene.strokes().size)
    }

    /** A loop with the laser, around (200, 200). */
    private fun laserLoop(): Overlay {
        gestures.down(EditorTool.Laser, 260f, 200f, 0)
        var last = Overlay.Empty
        for (k in 1..36) {
            val a = 2 * Math.PI * k / 36
            last = gestures.move(200f + 60f * kotlin.math.cos(a).toFloat(), 200f + 60f * kotlin.math.sin(a).toFloat(), k * 10L)
        }
        return last
    }

    @Test
    fun aLaserLoopStaysOpenInside() {
        // Laser T2: the trail is a line, never a filled shape.
        val overlay = laserLoop()
        val lines = overlay.items.filterIsInstance<OverlayItem.Line>()
        assertTrue(lines.size > 30)
        assertTrue("a trail segment is closed or filled", lines.all { !it.closed && it.fillArgb == 0 })
        assertTrue("the trail was filled", overlay.items.none { it is OverlayItem.Fill })
        assertEquals(1, overlay.items.count { it is OverlayItem.Dot })
        gestures.up(260f, 200f, 400)
    }

    @Test
    fun theLaserDotModeDrawsOnlyTheDot() {
        // Laser T3.
        canvas.setPrefs(canvas.state.prefs.copy(laserTrail = false))
        val overlay = laserLoop()
        assertTrue("dot mode drew a trail", overlay.items.none { it is OverlayItem.Line })
        val dot = overlay.items.single() as OverlayItem.Dot
        assertEquals(260f, dot.x, 0.01f)
        assertEquals(200f, dot.y, 0.01f)
        gestures.up(260f, 200f, 400)
    }

    @Test
    fun aHoverMovesTheLaserDot() {
        // Laser T5: the dot follows the hovering pen and leaves nothing.
        val before = editor.scene.strokes().size
        val first = gestures.laserHover(40f, 60f, 0).items.single() as OverlayItem.Dot
        assertEquals(40f, first.x, 0.01f)
        assertEquals(60f, first.y, 0.01f)
        val next = gestures.laserHover(120f, 90f, 16).items.single() as OverlayItem.Dot
        assertEquals(120f, next.x, 0.01f)
        assertEquals(90f, next.y, 0.01f)
        // While the pen draws, the trail has the dot.
        gestures.down(EditorTool.Laser, 100f, 100f, 20)
        assertTrue(gestures.laserHover(120f, 90f, 30).isEmpty)
        gestures.up(100f, 100f, 40)
        assertTrue(gestures.laserHover(120f, 90f, 10_000).items.isNotEmpty())
        assertEquals(before, editor.scene.strokes().size)
    }

    @Test
    fun aDarkPageUsesALighterLaserTint() {
        // Laser T7.
        assertEquals(0xFFD62828.toInt(), LaserLook.tint(0xFFD62828.toInt(), darkPage = false))
        assertEquals(0xFFEA9393.toInt(), LaserLook.tint(0xFFD62828.toInt(), darkPage = true))
        assertTrue(LaserLook.isDark(0xFF1E2326.toInt()))
        assertFalse(LaserLook.isDark(0xFFFFFFFF.toInt()))
        canvas.setPrefs(canvas.state.prefs.copy(laserColor = "#D62828FF"))
        gestures.darkPage = true
        val dot = gestures.laserHover(10f, 10f, 0).items.single() as OverlayItem.Dot
        assertEquals(0xFFEA9393.toInt(), dot.argb)
    }

    @Test
    fun insertSpacePushesInkDown() {
        editor.commitStroke(line(500f))
        val id = editor.scene.strokes().last().id
        gestures.scale = 1f
        gestures.down(EditorTool.Space, 50f, 450f, 0)
        gestures.move(50f, 550f, 40)
        gestures.up(50f, 550f, 60)
        assertEquals(600f, editor.scene[id]!!.bbox.y + editor.scene[id]!!.bbox.height / 2, 2f)
    }

    @Test
    fun outlineEntriesNestAndOpenTheirPage() {
        canvas.addOutline("Cells", 100f)
        canvas.addOutline("Membrane", 200f)
        val second = canvas.state.outline.first { it.title == "Membrane" }
        canvas.indentOutline(second.id)
        val rows = OutlineTree.rows(canvas.state.outline)
        assertEquals(listOf(0, 1), rows.map { it.depth })
        canvas.renameOutline(second.id, "Cell membrane")
        assertEquals("Cell membrane", canvas.state.outline.first { it.id == second.id }.title)
    }

    @Test
    fun pageLockAndReadMode() {
        canvas.setPageLocked(true)
        assertTrue(canvas.pageLocked)
        messages.clear()
        assertNull(editor.commitStroke(line(600f)))
        assertTrue(EditorMessage.PageLocked in messages)
        canvas.setPageLocked(false)
        canvas.setReadMode(true)
        assertTrue(canvas.state.readMode)
    }

    @Test
    fun restyleCanBeRestored() {
        val wobbly = (0..20).map { InkPoint(100f + it * 10f, 500f + if (it % 2 == 0) 3f else -3f, 0.5f, Float.NaN, Float.NaN, it * 8) }
        editor.commitStroke(wobbly)
        val id = editor.scene.strokes().last().id
        val original = editor.scene[id]!!.outline.copyOf()
        editor.lasso(floatArrayOf(50f, 450f, 400f, 450f, 400f, 550f, 50f, 550f))
        canvas.startRestyle(1f)
        assertTrue(canvas.state.restylePreview.isNotEmpty())
        canvas.applyRestyle()
        assertNull(canvas.state.restyle)
        canvas.restoreOriginal()
        val back = editor.scene.strokes().first { it.bbox.y < 520f && it.shape == null }
        assertTrue(original.contentEquals(back.outline))
    }

    @Test
    fun convertToShapeReplacesARoughRectangle() {
        val rect = pts(100f, 600f, 300f, 602f, 302f, 700f, 98f, 698f, 100f, 604f)
        editor.commitStroke((0 until rect.size - 1).flatMap { i ->
            (0 until 10).map { k -> InkPoint(rect[i].x + (rect[i + 1].x - rect[i].x) * k / 10, rect[i].y + (rect[i + 1].y - rect[i].y) * k / 10, 0.5f, Float.NaN, Float.NaN, (i * 10 + k) * 8) }
        })
        val before = editor.scene.strokes().count { it.shape != null }
        assertTrue(editor.lasso(floatArrayOf(50f, 550f, 350f, 550f, 350f, 750f, 50f, 750f)))
        canvas.convertToShapes()
        assertNull(editor.state.selection)
        assertEquals(before + 1, editor.scene.strokes().count { it.shape != null })
        assertTrue(editor.scene.strokes().none { it.shape == null && it.bbox.y > 550f && it.bbox.y < 750f })
    }

    @Test
    fun fragmentPointsReadsTheCoreFormat() {
        val json = """{"strokes":[{"layout":["x","y","p","t"],"encoding":"delta","pts":[100,200,500,0,1000,0,100,8],"transform":[1,0,0,1,0,0]}]}"""
        val p = fragmentPoints(json, InkRect(10f, 20f, 5f, 5f))!!
        assertEquals(2, p.size)
        assertEquals(11f, p[0].x, 0.001f)
        assertEquals(22f, p[0].y, 0.001f)
        assertEquals(21f, p[1].x, 0.001f)
        assertEquals(0.6f, p[1].pressure, 0.001f)
    }

    @Test
    fun cropKeepsTheImageScaleAndFlipToggles() {
        val img = canvas.addImage(ByteArray(8), "png", InkRect(100f, 100f, 200f, 100f))!!
        assertTrue(editor.select(org.inkstead.app.ink.CanvasSelection(emptyList(), listOf(img.id))))
        assertEquals(img.id, canvas.selectedImage()?.id)
        canvas.cropImage(img.id, listOf(0.5f, 0f, 0.5f, 1f))
        val cropped = editor.scene.objectOf(img.id)!!
        assertEquals(200f, cropped.x, 0.01f)
        assertEquals(100f, cropped.w, 0.01f)
        assertEquals(100f, cropped.h, 0.01f)
        canvas.flipImage(img.id, horizontal = true)
        assertEquals(true, org.inkstead.app.ink.Json.obj(editor.scene.objectOf(img.id)!!.json)["flipH"])
    }

    /** Lasso T8: a loop leaves a locked object out; the count tag says so, or a notice when nothing else was taken. */
    @Test
    fun aLoopAroundALockedObjectLeavesItOutAndSaysSo() {
        val box = editor.scene.objects().single()
        assertTrue(editor.select(org.inkstead.app.ink.CanvasSelection(emptyList(), listOf(box.id))))
        canvas.setLocked(true)
        val b = box.bounds
        val around = floatArrayOf(b.x - 20f, b.y - 20f, b.right + 20f, b.y - 20f, b.right + 20f, b.bottom + 20f, b.x - 20f, b.bottom + 20f)
        assertFalse("the locked text box was selected", editor.lasso(around))
        assertEquals(CanvasNotice.LockedLeftOut, canvas.state.notice)
        assertEquals(1, canvas.state.noticeCount)

        editor.commitStroke(line(b.bottom + 10f, b.x, b.right))
        val wider = floatArrayOf(b.x - 20f, b.y - 20f, b.right + 20f, b.y - 20f, b.right + 20f, b.bottom + 40f, b.x - 20f, b.bottom + 40f)
        assertTrue(editor.lasso(wider))
        val sel = editor.state.selection!!
        assertEquals(1, sel.ids.size)
        assertTrue(box.id !in sel.objects)
        assertEquals("the count tag does not say one was left out", 1, sel.lockedSkipped)
    }

    /** Lasso T9: with the rectangle on, a drag from corner to corner selects what is inside the box. */
    @Test
    fun theRectangleLassoSelectsWhatIsInsideIt() {
        editor.commitStroke(line(400f))
        editor.commitStroke(line(500f))
        val inside = editor.scene.strokes().first { it.bbox.y > 390f && it.bbox.y < 410f }.id
        canvas.setPrefs(canvas.state.prefs.copy(lassoRect = true))
        // A straight drag from corner to corner: freeform it would enclose nothing.
        val drag = (0..10).flatMap { listOf(80f + 24f * it, 380f + 4f * it) }.toFloatArray()
        assertTrue(editor.lasso(drag))
        assertEquals(listOf(inside), editor.state.selection!!.ids)
        canvas.setPrefs(canvas.state.prefs.copy(lassoRect = false))
        editor.clearSelection()
        assertFalse(editor.lasso(drag))
    }

    /** Lasso T4: a selection dropped on the next page leaves this one, in one step. */
    @Test
    fun aSelectionDroppedOnTheNextPageMovesThere() {
        editor.addPage("lined", org.inkstead.app.ink.AddPosition.AfterCurrent)
        val second = editor.state.currentPage.id
        editor.goToPage(0)
        editor.commitStroke(line(700f))
        val stroke = editor.scene.strokes().last().id
        assertTrue(editor.select(org.inkstead.app.ink.CanvasSelection(listOf(stroke), emptyList())))
        canvas.moveToPage(second, org.inkstead.app.ink.Affine.translate(0f, -658f))
        assertTrue("the stroke stayed on its page", editor.scene.strokes().none { it.id == stroke })
        assertNull(editor.state.selection)
        assertEquals(CanvasNotice.MovedToPage, canvas.state.notice)
    }

    /** Shapes T6: each shape kind gets its own last fill, arrowheads and line style back. */
    @Test
    fun theLastStylingPerShapeIsRemembered() {
        canvas.setShapeKind("rectangle")
        canvas.setShapeFill("#FFE08AFF")
        canvas.setLineStyle(org.inkstead.app.ink.LineStyle.Dashed)
        canvas.setShapeKind("arrow")
        assertNull("a new kind starts without a fill", canvas.state.shapeFill)
        assertEquals(org.inkstead.app.ink.LineStyle.Solid, canvas.state.lineStyle)
        canvas.setHeads("end")
        canvas.setShapeKind("rectangle")
        assertEquals("#FFE08AFF", canvas.state.shapeFill)
        assertEquals(org.inkstead.app.ink.LineStyle.Dashed, canvas.state.lineStyle)
        assertEquals("none", canvas.state.heads)
        canvas.setShapeKind("arrow")
        assertEquals("end", canvas.state.heads)
        assertEquals("end", canvas.shapeStyle().heads)
    }

    @Test
    fun aLassoTapOrLongPressSelectsTheObjectUnderIt() {
        val img = canvas.addImage(ByteArray(8), "png", InkRect(400f, 400f, 100f, 100f))!!
        assertTrue(editor.lasso(floatArrayOf(450f, 450f, 451f, 451f)))
        assertEquals(listOf(img.id), editor.state.selection?.objects)
        editor.clearSelection()
        assertTrue(editor.selectObjectAt(420f, 480f))
        assertEquals(listOf(img.id), editor.state.selection?.objects)
        editor.clearSelection()
        assertFalse(editor.lasso(floatArrayOf(5f, 5f, 6f, 6f)))
    }
}
