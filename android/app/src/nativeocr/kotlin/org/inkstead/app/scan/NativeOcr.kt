// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import org.inkstead.app.core.NativeLibrary
import org.inkstead.app.document.DocRect
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.recognize.PictureReader
import org.inkstead.app.recognize.PictureReaders
import org.inkstead.core.InkLibrary
import org.inkstead.core.Rect
import org.inkstead.core.RecognizeSettings
import org.inkstead.core.RecognizerInfo
import org.inkstead.core.RecognizerInput
import org.inkstead.core.RecognizerOutput
import org.inkstead.core.RecognizerTrace
import org.inkstead.core.RecognizerWord
import org.inkstead.core.TextRecognizerAdapter
import org.inkstead.core.OcrPageText as FfiOcrPageText

/**
 * [OcrApi] on top of the core's OCR (DOC-13: `ocrPage`, `ocrPlan`, `ocrProgress`, `ocrText`).
 * OcrBridge finds this object by name; it is compiled only when the bindings carry OCR (see
 * app/build.gradle.kts).
 */
object NativeOcr : OcrFactory {
    override fun forLibrary(library: InkLibraryHandle): OcrApi? {
        val lib = (library as? NativeLibrary)?.lib ?: return null
        val reader = PictureReaders.platform ?: return null
        return Native(lib, reader)
    }

    private class Native(private val lib: InkLibrary, private val reader: PictureReader) : OcrApi {
        override fun ocrPage(path: String, page: Int, unit: String, width: Double, height: Double, imageWidth: Int, imageHeight: Int, gray: ByteArray, langs: List<String>): OcrPageText =
            lib.ocrPage(
                path, page.toUInt(), unit, width, height, imageWidth.toUInt(), imageHeight.toUInt(), gray,
                PictureAdapter(reader),
                RecognizeSettings(langs = langs, ignoreMarks = true, coreOnly = false, context = null),
            ).toApp()

        override fun ocrPlan(path: String, pageCount: Int, openPage: Int, textLayer: List<Int>): List<Int> =
            lib.ocrPlan(path, pageCount.toUInt(), openPage.toUInt(), textLayer.map { it.toUInt() }).map { it.toInt() }

        override fun ocrProgress(path: String, pageCount: Int, textLayer: List<Int>): Pair<Int, Int> =
            lib.ocrProgress(path, pageCount.toUInt(), textLayer.map { it.toUInt() }).let { it.done.toInt() to it.total.toInt() }

        override fun ocrText(path: String, page: Int): OcrPageText? = lib.ocrText(path, page.toUInt())?.toApp()
    }

    private fun FfiOcrPageText.toApp() = OcrPageText(
        page = page.toInt(),
        words = words.map { OcrWord(it.text, DocRect(it.rect.x, it.rect.y, it.rect.width, it.rect.height), it.line.toInt(), it.lowConfidence) },
        text = text,
    )
}

/** [PictureReader] as the core's text recognizer: a grey picture in, words with boxes out. */
internal class PictureAdapter(private val reader: PictureReader) : TextRecognizerAdapter {
    override fun info() = RecognizerInfo(id = reader.id, version = reader.version, input = RecognizerInput.IMAGE)

    override fun languages(): List<String> = reader.languages()

    override fun recognizeImage(width: UInt, height: UInt, pixels: ByteArray, langs: List<String>, context: String?, printed: Boolean): RecognizerOutput =
        try {
            val words = reader.read(width.toInt(), height.toInt(), pixels, langs)
            RecognizerOutput(
                words = words.map {
                    RecognizerWord(text = it.text, alt = emptyList(), conf = it.conf, rect = Rect(it.x, it.y, it.width, it.height), line = it.line?.toUInt())
                },
                error = null,
            )
        } catch (e: Exception) {
            RecognizerOutput(words = emptyList(), error = e.message ?: e.javaClass.simpleName)
        }

    override fun recognizeInk(traces: List<RecognizerTrace>, langs: List<String>, context: String?) =
        RecognizerOutput(words = emptyList(), error = "reads pictures, not strokes")
}
