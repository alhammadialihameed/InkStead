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
