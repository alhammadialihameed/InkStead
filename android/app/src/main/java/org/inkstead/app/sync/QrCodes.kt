// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.EncodeHintType
import com.google.zxing.NotFoundException
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel

/**
 * QR codes for pairing (SYN-06), with ZXing's core library: plain Java, no Google Play
 * services, so it works on every device the one Android build reaches (PLT-03). No Android imports.
 */
object QrCodes {

    /** The modules of a QR code for [text], error correction H (the mark in the middle covers a few modules), without the quiet zone. */
    class Matrix(val size: Int, private val bits: BooleanArray) {
        operator fun get(x: Int, y: Int): Boolean = bits[y * size + x]
    }

    fun encode(text: String): Matrix {
        val hints = mapOf(
            EncodeHintType.ERROR_CORRECTION to ErrorCorrectionLevel.H,
            EncodeHintType.MARGIN to 0,
            EncodeHintType.CHARACTER_SET to "UTF-8",
        )
        // Size 0 asks for one pixel per module.
        val m = QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, 0, 0, hints)
        val size = m.width
        val bits = BooleanArray(size * size) { i -> m.get(i % size, i / size) }
        return Matrix(size, bits)
    }

    private val readHints = mapOf(
        DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.QR_CODE),
        DecodeHintType.TRY_HARDER to true,
    )

    /**
     * Reads a QR code from the luminance (Y) plane of a camera frame. [rowStride] is the
     * distance between rows in [y], which can be more than [width]. Null when there is none.
     */
    fun decode(y: ByteArray, width: Int, height: Int, rowStride: Int = width): String? {
        val data = if (rowStride == width) {
            y
        } else {
            ByteArray(width * height).also { out ->
                for (row in 0 until height) System.arraycopy(y, row * rowStride, out, row * width, width)
            }
        }
        val source = PlanarYUVLuminanceSource(data, width, height, 0, 0, width, height, false)
        val reader = QRCodeReader()
        return try {
            reader.decode(BinaryBitmap(HybridBinarizer(source)), readHints).text
        } catch (e: NotFoundException) {
            // A code shown on another screen can come out inverted in some light.
            runCatching { reader.decode(BinaryBitmap(HybridBinarizer(source.invert())), readHints).text }.getOrNull()
        } catch (e: ReaderException) {
            null
        }
    }
}
