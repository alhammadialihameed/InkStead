// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.canvas.CanvasController
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The pencil's grain while it is written (pencil T3). */
class WetPencilGrainTest {
    private object NoSaver : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
        override fun flush() {}
        override fun shutdown() {}
    }

    /** A block is one byte per 0.5 pt cell, rows top to bottom, each the core's grain for that cell. */
    @Test
    fun aBlockHoldsEachCellsGrainTopToBottom() {
        val seed = PencilGrain.seed("s-wet")
        val alphas = PencilGrainBlocks.alphas(seed, 1, -2)
        assertEquals(PencilGrainBlocks.CELLS * PencilGrainBlocks.CELLS, alphas.size)
        // Block (1, -2) starts at 64 pt, -128 pt.
        for ((i, j) in listOf(0 to 0, 5 to 0, 0 to 7, 127 to 127, 64 to 3)) {
            val x = 64 + (i + 0.5) * PencilGrain.CELL_PT
            val y = -128 + (j + 0.5) * PencilGrain.CELL_PT
            val expected = Math.round(PencilGrain.at(seed, x, y) * 255f)
            assertEquals("cell ($i, $j)", expected, alphas[j * PencilGrainBlocks.CELLS + i].toInt() and 0xff)
        }
    }

    /** The blocks a stroke's box touches, 64 pt a side; a box too wide gets none and is filled plainly. */
    @Test
    fun theBlocksAStrokeTouches() {
        assertEquals(64.0, PencilGrainBlocks.PT, 0.0)
        assertEquals(listOf(0 to 0, 1 to 0, 2 to 0), PencilGrainBlocks.covering(10f, 10f, 150f, 13f))
        assertEquals(listOf(-1 to -1, 0 to -1, -1 to 0, 0 to 0), PencilGrainBlocks.covering(-3f, -3f, 3f, 3f))
        assertEquals(emptyList<Pair<Int, Int>>(), PencilGrainBlocks.covering(0f, 0f, 64f * 70, 10f))
        assertEquals(emptyList<Pair<Int, Int>>(), PencilGrainBlocks.covering(Float.NaN, 0f, 10f, 10f))
    }

    /** The stroke keeps the id made at pen-down, so its grain does not change when the pen lifts. */
    @Test
    fun theCommittedStrokeKeepsThePenDownId() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Wet grain").id)
        val editor = EditorController(core, lib, nb, NoSaver, { it.run() }, canvas = StubCanvas)
        CanvasController(editor).refreshLayers()
        editor.selectTool(EditorTool.Pencil)
        val page = editor.canvasPage!!
        val id = page.newStrokeId()
        assertTrue(id, id.startsWith("s-"))
        assertNotEquals(id, page.newStrokeId())
        val points = (0..30).map { i -> InkPoint(20f + i * 4, 60f, 0.5f, Float.NaN, Float.NaN, i * 8) }
        assertEquals(id, editor.commitStroke(points, id)?.id)
        // The same id again: the new stroke gets its own.
        val again = editor.commitStroke(points.map { it.copy(y = 120f) }, id)?.id
        assertTrue(again != null && again != id)
    }
}
