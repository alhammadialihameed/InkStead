// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.canvas.CanvasController
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** Taps on the page (#193): what a finger and the pen open (Text T2, Table T2). */
class CanvasTapTest {

    private object NoSaver : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
        override fun flush() {}
        override fun shutdown() {}
    }

    private lateinit var editor: EditorController
    private lateinit var canvas: CanvasController
    private lateinit var screen: CanvasScreenState

    @Before
    fun setUp() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Taps").id)
        editor = EditorController(core, lib, nb, NoSaver, { it.run() }, canvas = StubCanvas)
        canvas = CanvasController(editor)
        canvas.refreshLayers()
        screen = CanvasScreenState(canvas)
    }

    /** The stub's text box, at (72, 96), 260 pt wide. */
    private fun textBox() = editor.scene.objects().single { it.kind == ObjectKind.Text }

    @Test
    fun aPenTapOnATextBoxOpensItLikeAFingerTap() {
        val box = textBox()
        assertTrue("a pen tap did not open the text box", canvasTap(screen, box.x + 20f, box.y + 6f, pen = true))
        assertEquals(box.id, canvas.state.editing?.objectId)
        assertNull(canvas.state.editing?.cell)
        canvas.stopEditing()
        assertTrue(canvasTap(screen, box.x + 20f, box.y + 6f, pen = false))
        assertEquals(box.id, canvas.state.editing?.objectId)
    }

    @Test
    fun aPenTapOnATableOpensTheCellUnderIt() {
        val table = canvas.addTable(100f, 400f, rows = 3, cols = 2, rtl = false)!!
        val layout = org.inkstead.app.canvas.TableLayout.of(table)
        // The middle of the second row's second cell.
        val x = table.x + layout.cols[0].second + layout.cols[1].second / 2
        val y = table.y + layout.rows[0].h + layout.rows[1].h / 2
        assertTrue("a pen tap did not open the cell", canvasTap(screen, x, y, pen = true))
        assertEquals(table.id, canvas.state.editing?.objectId)
        assertEquals(layout.key(1, 1), canvas.state.editing?.cell)
    }

    @Test
    fun inReadModeATapOpensNothing() {
        val box = textBox()
        canvas.setReadMode(true)
        screen.state = canvas.state
        assertFalse(canvasTap(screen, box.x + 20f, box.y + 6f, pen = true))
        assertFalse(canvasTap(screen, box.x + 20f, box.y + 6f, pen = false))
        assertNull(canvas.state.editing)
    }

    @Test
    fun aFingerTapOnEmptyPaperEndsASelectionWithAnyTool() {
        // A table selected while the pen is in hand: a tap beside it ends the selection, as with
        // the lasso (the iPad does the same, #387).
        val table = canvas.addTable(100f, 400f, rows = 3, cols = 2, rtl = false)!!
        editor.select(org.inkstead.app.ink.CanvasSelection(emptyList(), listOf(table.id)))
        assertEquals(listOf(table.id), editor.state.selection?.objects)
        assertTrue("the tap did nothing", canvasTap(screen, 300f, 700f, pen = false))
        assertNull("the table stayed selected", editor.state.selection)
        // With nothing selected, a tap on paper is still nothing (it can start a double tap).
        assertFalse(canvasTap(screen, 300f, 700f, pen = false))
    }

    @Test
    fun aPenTapOnPaperIsNotATap() {
        assertFalse(canvasTap(screen, 300f, 700f, pen = true))
        assertNull(canvas.state.editing)
    }
}
