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
 * The grain of the pencil stroke being written (pencil T3), seeded by the id it keeps once
 * committed: its outline is filled once per block it touches, clipped to the block, through that
 * block's grain. Blocks are made when the stroke first reaches them and kept until the pen lifts.
 */
class WetPencilGrain(val seed: Int) {
    private val shaders = HashMap<Long, android.graphics.BitmapShader>()
    private val bounds = android.graphics.RectF()
    private val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
        style = android.graphics.Paint.Style.FILL
        // Crisp cells, as the kept pencil draws them.
        isFilterBitmap = false
    }

    /** The blocks made so far. */
    val blockCount: Int @Synchronized get() = shaders.size

    @Synchronized
    fun draw(canvas: android.graphics.Canvas, path: android.graphics.Path, argb: Int) {
        @Suppress("DEPRECATION")
        path.computeBounds(bounds, true)
        paint.color = argb
        val blocks = PencilGrainBlocks.covering(bounds.left, bounds.top, bounds.right, bounds.bottom)
        if (blocks.isEmpty()) {
            paint.shader = null
            canvas.drawPath(path, paint)
            return
        }
        val side = PencilGrainBlocks.PT.toFloat()
        for ((bx, by) in blocks) {
            paint.shader = shaders.getOrPut((bx.toLong() shl 32) or (by.toLong() and 0xffffffffL)) { shader(bx, by) }
            canvas.save()
            canvas.clipRect(bx * side, by * side, (bx + 1) * side, (by + 1) * side)
            canvas.drawPath(path, paint)
            canvas.restore()
        }
        paint.shader = null
    }

    private fun shader(bx: Int, by: Int): android.graphics.BitmapShader {
        val n = PencilGrainBlocks.CELLS
        val bitmap = android.graphics.Bitmap.createBitmap(n, n, android.graphics.Bitmap.Config.ALPHA_8)
        bitmap.copyPixelsFromBuffer(java.nio.ByteBuffer.wrap(PencilGrainBlocks.alphas(seed, bx, by)))
        val cell = PencilGrain.CELL_PT.toFloat()
        return android.graphics.BitmapShader(bitmap, android.graphics.Shader.TileMode.CLAMP, android.graphics.Shader.TileMode.CLAMP).apply {
            // A bitmap pixel is a cell: scaled to 0.5 pt and put at the block's corner.
            setLocalMatrix(android.graphics.Matrix().apply {
                setScale(cell, cell)
                postTranslate(bx * PencilGrainBlocks.PT.toFloat(), by * PencilGrainBlocks.PT.toFloat())
            })
        }
    }
}
