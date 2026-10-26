// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class QrCodesTest {
    private val payload = "inkstead://pair?v=1&s=https%3A%2F%2Fsync.example.org&p=AAAAAAAAAAAAAAAAAAAAAA" +
        "&k=BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB&f=CCCCCCCCCCC"

    /** Draws the matrix as a camera would see it: 4 pixels per module, a quiet zone, padded rows. */
    private fun frame(m: QrCodes.Matrix, scale: Int = 4, stride: Int = 0): Triple<ByteArray, Int, Int> {
        val side = (m.size + 8) * scale
        val rowStride = side + stride
        val y = ByteArray(rowStride * side) { 0xEE.toByte() }
        for (py in 0 until side) for (px in 0 until side) {
            val mx = px / scale - 4
            val my = py / scale - 4
            val dark = mx in 0 until m.size && my in 0 until m.size && m[mx, my]
            y[py * rowStride + px] = if (dark) 0x10 else 0xEE.toByte()
        }
        return Triple(y, side, rowStride)
    }

    @Test
    fun encodesAndReadsBack() {
        val m = QrCodes.encode(payload)
        assertTrue(m.size >= 21)
        val (y, side, stride) = frame(m)
        assertEquals(payload, QrCodes.decode(y, side, side, stride))
    }

    @Test
    fun readsFramesWithPaddedRows() {
        val (y, side, stride) = frame(QrCodes.encode(payload), stride = 32)
        assertEquals(payload, QrCodes.decode(y, side, side, stride))
    }

    @Test
    fun emptyFrameHasNoCode() {
        assertNull(QrCodes.decode(ByteArray(64 * 64) { 0x7F }, 64, 64))
    }
}
