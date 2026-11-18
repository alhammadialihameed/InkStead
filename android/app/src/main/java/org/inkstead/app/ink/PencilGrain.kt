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
