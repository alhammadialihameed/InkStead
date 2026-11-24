// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * The pencil's grain (PEN-07, pencil T3): the core's `ink::grain` in Kotlin, so a renderer can fill
 * a mask cell by cell without a call into the core per cell. The same integer steps as the core;
 * PencilGrainTest checks them against the core's reference values.
 */
object PencilGrain {
    /** One grain cell on the paper, in pt. */
    const val CELL_PT = 0.5

    /** FNV-1a over the stroke id's UTF-8 bytes: the same on every device. */
    fun seed(strokeId: String): Int {
        var h = 0x811c9dc5.toInt()
        for (b in strokeId.toByteArray(Charsets.UTF_8)) {
            h = h xor (b.toInt() and 0xff)
            h *= 0x01000193
        }
        return h
    }

    private fun mix(v: Int): Int {
        var x = v
        x = x xor (x ushr 16)
        x *= 0x7feb352d
        x = x xor (x ushr 15)
        x *= 0x846ca68b.toInt()
        x = x xor (x ushr 16)
        return x
    }

    /** How much graphite the paper takes in the cell at ([x], [y]) pt: 0 (paper shows) to 1. */
    fun at(seed: Int, x: Double, y: Double): Float {
        val cx = Math.floor(x / CELL_PT).toLong().toInt()
        val cy = Math.floor(y / CELL_PT).toLong().toInt()
        val h = mix(seed xor mix((cx * 0x27d4eb2d) xor mix(cy + 0x165667b1)))
        return (h ushr 8).toFloat() / 16_777_215f
    }
}

/**
 * The pencil's grain as a shader (pencil T3): one alpha pixel per grain cell of the stroke's box,
 * drawn with the stroke's color and no filtering, so each cell is the core's grain for that cell,
 * as in the PDF and on the other platforms. Made once per stroke; a stroke too big for a grain
 * image (more than [MAX_CELLS] cells) gets null and is filled plainly.
 */
object PencilGrainShader {
    const val MAX_CELLS = 1_000_000

    private val cache = android.util.LruCache<String, android.graphics.BitmapShader>(300)

    fun forStroke(strokeId: String, box: InkRect): android.graphics.BitmapShader? {
        if (box.width <= 0f || box.height <= 0f || !box.x.isFinite() || !box.y.isFinite()) return null
        val cell = PencilGrain.CELL_PT
        val x0 = Math.floor(box.x / cell).toInt()
        val y0 = Math.floor(box.y / cell).toInt()
        val w = Math.floor((box.x + box.width) / cell).toInt() - x0 + 1
        val h = Math.floor((box.y + box.height) / cell).toInt() - y0 + 1
        if (w <= 0 || h <= 0 || w.toLong() * h > MAX_CELLS) return null
        val key = "$strokeId|$x0|$y0|$w|$h"
        cache.get(key)?.let { return it }
        val seed = PencilGrain.seed(strokeId)
        val alphas = ByteArray(w * h)
        for (j in 0 until h) {
            val y = (y0 + j + 0.5) * cell
            for (i in 0 until w) {
                alphas[j * w + i] = Math.round(PencilGrain.at(seed, (x0 + i + 0.5) * cell, y) * 255f).toByte()
            }
        }
        val bitmap = android.graphics.Bitmap.createBitmap(w, h, android.graphics.Bitmap.Config.ALPHA_8)
        bitmap.copyPixelsFromBuffer(java.nio.ByteBuffer.wrap(alphas))
        val shader = android.graphics.BitmapShader(bitmap, android.graphics.Shader.TileMode.CLAMP, android.graphics.Shader.TileMode.CLAMP)
        // A bitmap pixel is a cell: scaled to 0.5 pt and put at the box's first cell.
        shader.setLocalMatrix(android.graphics.Matrix().apply {
            setScale(cell.toFloat(), cell.toFloat())
            postTranslate((x0 * cell).toFloat(), (y0 * cell).toFloat())
        })
        cache.put(key, shader)
        return shader
    }

    /** Whether a stroke whose box is [box] (pt) keeps its grain: at most [GrainAtlas.MAX_SIDE] blocks a side, as the wet stroke. */
    fun grainFits(box: InkRect): Boolean {
        if (!box.x.isFinite() || !box.y.isFinite() || !box.width.isFinite() || !box.height.isFinite()) return false
        val pt = PencilGrainBlocks.PT
        val cols = Math.floor((box.x + box.width) / pt).toInt() - Math.floor(box.x / pt).toInt() + 1
        val rows = Math.floor((box.y + box.height) / pt).toInt() - Math.floor(box.y / pt).toInt() + 1
        return cols <= GrainAtlas.MAX_SIDE && rows <= GrainAtlas.MAX_SIDE
    }

    /**
     * The pieces a kept stroke's grain is drawn in: its box when one image holds it, else the box cut
     * along the wet stroke's blocks (the same cells). Null: the stroke is filled plainly, as the wet one was.
     */
    fun pieces(box: InkRect): List<InkRect>? {
        if (box.width <= 0f || box.height <= 0f || !grainFits(box)) return null
        val cell = PencilGrain.CELL_PT
        val w = Math.floor((box.x + box.width) / cell).toLong() - Math.floor(box.x / cell).toLong() + 1
        val h = Math.floor((box.y + box.height) / cell).toLong() - Math.floor(box.y / cell).toLong() + 1
        if (w * h <= MAX_CELLS) return listOf(box)
        val pt = PencilGrainBlocks.PT.toFloat()
        return PencilGrainBlocks.covering(box.x, box.y, box.x + box.width, box.y + box.height).mapNotNull { (bx, by) ->
            val x0 = maxOf(box.x, bx * pt)
            val y0 = maxOf(box.y, by * pt)
            val x1 = minOf(box.x + box.width, (bx + 1) * pt)
            val y1 = minOf(box.y + box.height, (by + 1) * pt)
            if (x1 > x0 && y1 > y0) InkRect(x0, y0, x1 - x0, y1 - y0) else null
        }
    }
}

/**
 * The wet pencil's grain (pencil T3) in blocks of [CELLS] × [CELLS] cells (64 pt): the stroke being
 * written gets its grain block by block as it reaches new paper, so the work per pen event stays
 * small however long the stroke gets. The same cells as [PencilGrainShader], so the wet stroke and
 * the kept one show the same grain.
 */
object PencilGrainBlocks {
    const val CELLS = 128

    /** One block's side on the paper, in pt. */
    const val PT = CELLS * PencilGrain.CELL_PT

    /** A stroke never spans more blocks than this a side; anything wider is filled plainly. */
    const val MAX_SPAN = 64

    /** The grain of block ([bx], [by]) of stroke [seed]: one alpha byte per cell, rows top to bottom. */
    fun alphas(seed: Int, bx: Int, by: Int): ByteArray {
        val cell = PencilGrain.CELL_PT
        val out = ByteArray(CELLS * CELLS)
        for (j in 0 until CELLS) {
            val y = (by * CELLS + j + 0.5) * cell
            for (i in 0 until CELLS) {
                out[j * CELLS + i] = Math.round(PencilGrain.at(seed, (bx * CELLS + i + 0.5) * cell, y) * 255f).toByte()
            }
        }
        return out
    }

    /** The blocks the box from ([x0], [y0]) to ([x1], [y1]) pt touches, as (column, row); empty when too wide. */
    fun covering(x0: Float, y0: Float, x1: Float, y1: Float): List<Pair<Int, Int>> {
        if (!x0.isFinite() || !y0.isFinite() || !x1.isFinite() || !y1.isFinite() || x1 < x0 || y1 < y0) return emptyList()
        val bx0 = Math.floor(x0 / PT).toInt()
        val by0 = Math.floor(y0 / PT).toInt()
        val bx1 = Math.floor(x1 / PT).toInt()
        val by1 = Math.floor(y1 / PT).toInt()
        if (bx1 - bx0 >= MAX_SPAN || by1 - by0 >= MAX_SPAN) return emptyList()
        val out = ArrayList<Pair<Int, Int>>((bx1 - bx0 + 1) * (by1 - by0 + 1))
        for (by in by0..by1) for (bx in bx0..bx1) out += bx to by
        return out
    }
}

/**
 * The wet pencil's grain as one image (pencil T3): the blocks the stroke has reached, side by side in one
 * alpha buffer that grows with the stroke. A block is computed once, when the stroke first reaches it;
 * the buffer is copied out only when a block was added, so a frame that reaches no new paper does no
 * grain work at all. Plain Kotlin, so a JVM test checks it.
 */
class GrainAtlas(val seed: Int, private val maxSide: Int = MAX_SIDE) {
    enum class Change { NONE, NEW_BLOCKS, TOO_BIG }

    /** The first block (column, row) and the size in blocks; the buffer is [cols] × [rows] blocks. */
    var bx0 = 0; private set
    var by0 = 0; private set
    var cols = 0; private set
    var rows = 0; private set

    /** One byte per cell, rows top to bottom, [cols] × CELLS wide. */
    var alphas = ByteArray(0); private set

    private val made = HashSet<Long>()

    /** The blocks computed so far. */
    val blocksMade: Int get() = made.size

    /**
     * Makes sure every block the box ([x0], [y0])–([x1], [y1]) pt touches is in the buffer. NONE: nothing
     * changed; NEW_BLOCKS: blocks were added (and the buffer may have grown); TOO_BIG: the box is wider
     * than [maxSide] blocks, so the stroke is filled plainly.
     */
    fun cover(x0: Float, y0: Float, x1: Float, y1: Float): Change {
        val blocks = PencilGrainBlocks.covering(x0, y0, x1, y1)
        if (blocks.isEmpty()) return Change.TOO_BIG
        val fresh = blocks.filter { (bx, by) -> key(bx, by) !in made }
        if (fresh.isEmpty()) return Change.NONE
        var nx0 = blocks.minOf { it.first }
        var ny0 = blocks.minOf { it.second }
        var nx1 = blocks.maxOf { it.first }
        var ny1 = blocks.maxOf { it.second }
        if (cols > 0) {
            nx0 = minOf(nx0, bx0); ny0 = minOf(ny0, by0)
            nx1 = maxOf(nx1, bx0 + cols - 1); ny1 = maxOf(ny1, by0 + rows - 1)
        }
        if (nx1 - nx0 + 1 > maxSide || ny1 - ny0 + 1 > maxSide) return Change.TOO_BIG
        if (nx0 != bx0 || ny0 != by0 || nx1 - nx0 + 1 != cols || ny1 - ny0 + 1 != rows) grow(nx0, ny0, nx1 - nx0 + 1, ny1 - ny0 + 1)
        val n = PencilGrainBlocks.CELLS
        val width = cols * n
        for ((bx, by) in fresh) {
            val block = PencilGrainBlocks.alphas(seed, bx, by)
            val left = (bx - bx0) * n
            val top = (by - by0) * n
            for (j in 0 until n) System.arraycopy(block, j * n, alphas, (top + j) * width + left, n)
            made += key(bx, by)
        }
        return Change.NEW_BLOCKS
    }

    /** A bigger buffer for [c] × [r] blocks from ([x0], [y0]); the blocks made so far keep their cells. */
    private fun grow(x0: Int, y0: Int, c: Int, r: Int) {
        val n = PencilGrainBlocks.CELLS
        val next = ByteArray(c * n * r * n)
        if (cols > 0) {
            val oldWidth = cols * n
            val width = c * n
            val dx = (bx0 - x0) * n
            val dy = (by0 - y0) * n
            for (j in 0 until rows * n) System.arraycopy(alphas, j * oldWidth, next, (dy + j) * width + dx, oldWidth)
        }
        alphas = next
        bx0 = x0; by0 = y0; cols = c; rows = r
    }

    private fun key(bx: Int, by: Int) = (bx.toLong() shl 32) or (by.toLong() and 0xffffffffL)

    companion object {
        /** The most blocks a side: 1,024 pt, more than a page's height; a 2,048 px alpha image at most. */
        const val MAX_SIDE = 16
    }
}

/**
 * The grain of the pencil stroke being written (pencil T3), seeded by the id it keeps once
 * committed: the outline is filled once per frame through one shader over [GrainAtlas]'s image. The
 * image is copied to the bitmap only when the stroke reached a new block.
 */
class WetPencilGrain(val seed: Int) {
    private val atlas = GrainAtlas(seed)
    private var bitmap: android.graphics.Bitmap? = null
    private var shader: android.graphics.BitmapShader? = null
    private var plain = false
    private val bounds = android.graphics.RectF()
    private val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
        style = android.graphics.Paint.Style.FILL
        // Crisp cells, as the kept pencil draws them.
        isFilterBitmap = false
    }

    /** The blocks made so far. */
    val blockCount: Int @Synchronized get() = atlas.blocksMade

    @Synchronized
    fun draw(canvas: android.graphics.Canvas, path: android.graphics.Path, argb: Int) {
        @Suppress("DEPRECATION")
        path.computeBounds(bounds, true)
        paint.color = argb
        if (!plain) {
            when (atlas.cover(bounds.left, bounds.top, bounds.right, bounds.bottom)) {
                GrainAtlas.Change.NONE -> {}
                GrainAtlas.Change.NEW_BLOCKS -> upload()
                GrainAtlas.Change.TOO_BIG -> plain = true
            }
        }
        paint.shader = if (plain) null else shader
        canvas.drawPath(path, paint)
        paint.shader = null
    }

    /** The atlas's cells into the bitmap, a new one when it grew. */
    private fun upload() {
        val n = PencilGrainBlocks.CELLS
        val w = atlas.cols * n
        val h = atlas.rows * n
        var b = bitmap
        if (b == null || b.width != w || b.height != h) {
            b?.recycle()
            b = android.graphics.Bitmap.createBitmap(w, h, android.graphics.Bitmap.Config.ALPHA_8)
            bitmap = b
            val cell = PencilGrain.CELL_PT.toFloat()
            shader = android.graphics.BitmapShader(b, android.graphics.Shader.TileMode.CLAMP, android.graphics.Shader.TileMode.CLAMP).apply {
                // A bitmap pixel is a cell: scaled to 0.5 pt and put at the first block's corner.
                setLocalMatrix(android.graphics.Matrix().apply {
                    setScale(cell, cell)
                    postTranslate(atlas.bx0 * PencilGrainBlocks.PT.toFloat(), atlas.by0 * PencilGrainBlocks.PT.toFloat())
                })
            }
        }
        b.copyPixelsFromBuffer(java.nio.ByteBuffer.wrap(atlas.alphas))
    }
}
