// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.recognize

import android.graphics.Bitmap
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.util.concurrent.TimeUnit

/**
 * ML Kit Text Recognition (Latin script, the model in the app) as the core's recognizer for scans
 * (DOC-13), in the Play build only. It reads on the device; nothing leaves the tablet.
 */
object MlKitTextReader : PictureReader {
    override val id = "mlkit-text-latin"
    override val version = "16.0.1"

    /** The Latin-script languages ML Kit's Latin model reads. Arabic is not among them. */
    override fun languages(): List<String> = LATIN

    override fun read(width: Int, height: Int, gray: ByteArray, langs: List<String>): List<PictureWord> {
        val px = IntArray(width * height) { i ->
            val g = gray[i].toInt() and 0xFF
            (0xFF shl 24) or (g shl 16) or (g shl 8) or g
        }
        val bitmap = Bitmap.createBitmap(px, width, height, Bitmap.Config.ARGB_8888)
        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        try {
            val text = Tasks.await(recognizer.process(InputImage.fromBitmap(bitmap, 0)), WAIT_S, TimeUnit.SECONDS)
            var line = 0
            val out = ArrayList<PictureWord>()
            for (block in text.textBlocks) {
                for (l in block.lines) {
                    for (e in l.elements) {
                        val box = e.boundingBox ?: continue
                        out += PictureWord(
                            text = e.text,
                            conf = e.confidence.toDouble().takeIf { it > 0.0 } ?: l.confidence.toDouble(),
                            x = box.left.toFloat(),
                            y = box.top.toFloat(),
                            width = box.width().toFloat(),
                            height = box.height().toFloat(),
                            line = line,
                        )
                    }
                    line++
                }
            }
            return out
        } finally {
            recognizer.close()
            bitmap.recycle()
        }
    }

    private const val WAIT_S = 60L

    private val LATIN = listOf(
        "en", "nl", "de", "fr", "es", "it", "pt", "da", "sv", "no", "fi", "pl", "cs", "sk", "sl", "hr",
        "hu", "ro", "tr", "id", "ms", "ca", "et", "lv", "lt", "af", "sq", "is", "ga", "cy",
    )
}
