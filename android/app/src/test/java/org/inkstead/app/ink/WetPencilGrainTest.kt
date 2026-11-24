// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.canvas.CanvasController
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertSame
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

    private fun cellOf(atlas: GrainAtlas, bx: Int, by: Int, i: Int, j: Int): Int {
        val n = PencilGrainBlocks.CELLS
        val x = (bx - atlas.bx0) * n + i
        val y = (by - atlas.by0) * n + j
        return atlas.alphas[y * atlas.cols * n + x].toInt() and 0xff
    }

    /** The wet grain is one image that grows with the stroke: a block is computed once, and a frame that reaches no new paper does no grain work. */
    @Test
    fun theAtlasMakesEachBlockOnceAndOnlyWhenTheStrokeReachesIt() {
        val seed = PencilGrain.seed("s-atlas")
        val atlas = GrainAtlas(seed)
        assertEquals(GrainAtlas.Change.NEW_BLOCKS, atlas.cover(10f, 10f, 150f, 13f))
        assertEquals(3, atlas.blocksMade)
        assertEquals(listOf(0, 0, 3, 1), listOf(atlas.bx0, atlas.by0, atlas.cols, atlas.rows))
        val before = atlas.alphas
        // The same paper again, or a part of it: nothing to do, not even a copy.
        assertEquals(GrainAtlas.Change.NONE, atlas.cover(10f, 10f, 150f, 13f))
        assertEquals(GrainAtlas.Change.NONE, atlas.cover(70f, 10f, 80f, 20f))
        assertSame(before, atlas.alphas)
        assertEquals(3, atlas.blocksMade)
        // Each cell is the block's own grain.
        val block = PencilGrainBlocks.alphas(seed, 1, 0)
        for ((i, j) in listOf(0 to 0, 127 to 5, 64 to 127)) {
            assertEquals(block[j * PencilGrainBlocks.CELLS + i].toInt() and 0xff, cellOf(atlas, 1, 0, i, j))
        }
    }

    /** Growing up and to the left keeps the cells already made, at their new place, and adds only the new blocks. */
    @Test
    fun growingKeepsTheBlocksMadeAndAddsOnlyTheNewOnes() {
        val seed = PencilGrain.seed("s-atlas")
        val atlas = GrainAtlas(seed)
        atlas.cover(10f, 10f, 150f, 13f)
        val kept = cellOf(atlas, 1, 0, 30, 40)
        assertEquals(GrainAtlas.Change.NEW_BLOCKS, atlas.cover(-20f, -20f, 20f, 20f))
        assertEquals(listOf(-1, -1, 4, 2), listOf(atlas.bx0, atlas.by0, atlas.cols, atlas.rows))
        assertEquals(6, atlas.blocksMade)
        assertEquals(kept, cellOf(atlas, 1, 0, 30, 40))
        val fresh = PencilGrainBlocks.alphas(seed, -1, -1)
        assertEquals(fresh[5 * PencilGrainBlocks.CELLS + 7].toInt() and 0xff, cellOf(atlas, -1, -1, 7, 5))
        // A block inside the image that the stroke never touched stays clear.
        assertEquals(0, cellOf(atlas, 2, -1, 10, 10))
    }

    /**
     * A kept stroke too big for one grain image (520 pt square, about 1.08 M cells) is drawn in pieces
     * along the blocks, each small enough for an image; before, it was a plain fill while the wet stroke
     * had shown its grain.
     */
    @Test
    fun aBigKeptStrokeKeepsItsGrainInPieces() {
        val box = InkRect(40f, 60f, 520f, 520f)
        val pieces = PencilGrainShader.pieces(box)!!
        assertTrue(pieces.size > 1)
        assertEquals(40f, pieces.minOf { it.x })
        assertEquals(560f, pieces.maxOf { it.right })
        assertEquals(580f, pieces.maxOf { it.bottom })
        // The pieces tile the box exactly.
        assertEquals(520.0 * 520.0, pieces.sumOf { it.width.toDouble() * it.height }, 0.01)
        for (piece in pieces) {
            val cells = (piece.width / PencilGrain.CELL_PT + 1) * (piece.height / PencilGrain.CELL_PT + 1)
            assertTrue(cells <= PencilGrainShader.MAX_CELLS)
        }
    }

    /** The wet and the kept stroke keep their grain up to the same size and are plain past it. */
    @Test
    fun theWetAndKeptStrokeShareOneGrainLimit() {
        val atlas = GrainAtlas(PencilGrain.seed("s-wide"))
        assertEquals(GrainAtlas.Change.NEW_BLOCKS, atlas.cover(10f, 10f, 1000f, 13f))
        assertTrue(PencilGrainShader.grainFits(InkRect(10f, 10f, 990f, 3f)))
        assertEquals(GrainAtlas.Change.TOO_BIG, atlas.cover(10f, 10f, 1040f, 13f))
        assertEquals(null, PencilGrainShader.pieces(InkRect(10f, 10f, 1030f, 3f)))
    }

    /** A stroke wider than the image may get is filled plainly. */
    @Test
    fun aStrokeTooWideIsFilledPlainly() {
        val atlas = GrainAtlas(PencilGrain.seed("s-atlas"), maxSide = 4)
        assertEquals(GrainAtlas.Change.NEW_BLOCKS, atlas.cover(0f, 0f, 200f, 10f))
        assertEquals(GrainAtlas.Change.TOO_BIG, atlas.cover(0f, 0f, 400f, 10f))
        assertEquals(GrainAtlas.Change.TOO_BIG, atlas.cover(Float.NaN, 0f, 10f, 10f))
    }
    /**
     * A diagonal stroke makes only the blocks its samples reach, frame by frame. Before, each frame
     * covered the whole outline's box, so a diagonal filled in a square of blocks, a new row and
     * column at a time, on the render thread.
     */
    @Test
    fun aDiagonalStrokeMakesOnlyTheBlocksItsSamplesReach() {
        val grain = WetPencilGrain(PencilGrain.seed("s-diagonal"))
        val points = ArrayList<InkPoint>()
        for (i in 0..300) {
            points += InkPoint(10f + i * 2f, 10f + i * 2f, 0.5f, Float.NaN, Float.NaN, i * 8)
            // A predicted tail of two samples, real again next frame.
            val tail = listOf(points.last().copy(x = points.last().x + 2f), points.last().copy(x = points.last().x + 4f))
            grain.coverSamples(points + tail, points.size, 4f)
        }
        // From (10, 10) to (610, 610): ten blocks on the diagonal and their neighbours where a sample
        // sits near a corner, not the 100 of the box.
        val made = grain.blockCount
        assertTrue("made $made blocks", made in 10..30)
        // A frame that reaches no new paper does no grain work.
        assertEquals(GrainAtlas.Change.NONE, grain.coverSamples(points, points.size, 4f))
    }

    /**
     * A straightened tail replaces the samples from where it starts: its line is covered from there,
     * not only from the newest sample.
     */
    @Test
    fun aStraightenedTailCoversItsWholeLine() {
        val grain = WetPencilGrain(PencilGrain.seed("s-straight"))
        // Written straight down, 10 to 500 pt: blocks (0, 0) to (0, 7).
        val down = (0..49).map { i -> InkPoint(10f, 10f + i * 10f, 0.5f, Float.NaN, Float.NaN, i) }
        grain.coverSamples(down, down.size, 4f)
        assertEquals(8, grain.blockCount)
        // Straightened from the first sample to the right, 10 to 500 pt: blocks (1, 0) to (7, 0) too.
        val line = (0..49).map { i -> InkPoint(10f + i * 10f, 10f, 0.5f, Float.NaN, Float.NaN, i) }
        grain.coverSamples(line, line.size, 4f, from = 0)
        assertEquals(15, grain.blockCount)
    }

    /** The box of the new part: each sample widened by the most the pencil draws there. */
    @Test
    fun theNewPartsBoxReachesTheWidestPencil() {
        val flat = InkPoint(100f, 100f, 1f, 0f, 0f, 0)
        val box = WetPencilGrain.newPartBox(listOf(InkPoint(0f, 0f, 1f, Float.NaN, Float.NaN, 0), flat), 1, 10f)
        // Flat: 5 × 1.1 × 4 + 1 = 23 pt each side.
        assertEquals(77f, box[0], 0.01f)
        assertEquals(123f, box[3], 0.01f)
    }
}

