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
    /** Written to the `.ocr.json`, for example `mlkit-text-latin`. */
    val id: String
    val version: String

    /** BCP 47 tags of the languages it reads. */
    fun languages(): List<String>

    /** Reads a [width] by [height] grey picture, row by row. Throws when it can't. */
    fun read(width: Int, height: Int, gray: ByteArray, langs: List<String>): List<PictureWord>
}

/**
 * Finds the text recognizer for pictures: ML Kit Text Recognition in src/mlkit, which the Play
 * build compiles and the F-Droid build leaves out (null there, until the core's own engine comes).
 */
object PictureReaders {
    internal const val ML_KIT_CLASS = "org.inkstead.app.recognize.MlKitTextReader"

    val platform: PictureReader? by lazy { load(ML_KIT_CLASS) }

    internal fun load(className: String): PictureReader? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as PictureReader
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}
