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

        val box = canvas.addCheckbox(60f, 200f)!!
        val check = pts(60f, 208f, 64f, 213f, 67f, 216f, 72f, 206f, 76f, 196f, 79f, 190f)
        assertEquals(box.id, canvas.checkMarkTarget(check))
        assertTrue(gestures.inkUp(check, canvas.penStyle(editor.state.penStyle)))
        assertEquals(true, org.inkstead.app.ink.Json.obj(editor.scene.objectOf(box.id)!!.json)["checked"])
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
    fun holdToSnapTurnsAStrokeIntoAShape() {
        val style = canvas.penStyle(editor.state.penStyle)
        val stroke = line(500f)
        gestures.inkDown(stroke.first().x, stroke.first().y, 0)
        gestures.inkMove(stroke, FloatArray(0), style, 160)
        assertNull(gestures.inkHold(stroke, style, 200))
        val overlay = gestures.inkHold(stroke, style, 900)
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
    fun theLaserLeavesNothingOnThePage() {
        val before = editor.scene.strokes().size
        gestures.down(EditorTool.Laser, 100f, 100f, 0)
        gestures.move(140f, 120f, 30)
        val after = gestures.up(150f, 130f, 40)
        assertFalse(after.isEmpty)
        assertTrue(gestures.laserOverlay(10_000).isEmpty)
        assertEquals(before, editor.scene.strokes().size)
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
}
