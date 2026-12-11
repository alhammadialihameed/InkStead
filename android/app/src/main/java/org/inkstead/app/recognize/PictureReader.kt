// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.recognize

/** A word found in a picture: its box in picture pixels (top left origin), and its line. */
data class PictureWord(
    val text: String,
    val conf: Double,
    val x: Float,
    val y: Float,
    val width: Float,
    val height: Float,
    val line: Int?,
)

/**
 * The platform's text recognizer for pictures (OCR of scans, DOC-13): it reads an 8-bit grey
 * picture and the core keeps the words next to the file. Called off the main thread.
 */
interface PictureReader {
    /** Written to the `.ocr.json` (docs/formats/recognition-format.md). */
    val id: String
    val version: String

    /** BCP 47 tags of the languages it reads. */
    fun languages(): List<String>

    /** Reads a [width] by [height] grey picture, row by row. Throws when it can't. */
    fun read(width: Int, height: Int, gray: ByteArray, langs: List<String>): List<PictureWord>
}

/**
 * The text recognizer for pictures of this build. None for now: the app carries no Google code
 * (PLT-03), so scans save without recognized text until the core's own engine comes (DOC-13,
 * deferred), and OcrBridge hides Recognize text. The engine plugs in here.
 */
object PictureReaders {
    val platform: PictureReader? = null
}
