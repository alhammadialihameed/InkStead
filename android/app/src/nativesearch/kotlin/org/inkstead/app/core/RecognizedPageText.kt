// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.recognize.HandwritingReader
import org.inkstead.app.recognize.HandwritingReaders
import org.inkstead.app.recognize.TracePoint
import org.inkstead.core.InkNotebook
import org.inkstead.core.InkPage
import org.inkstead.core.RecognizeSettings
import org.inkstead.core.RecognizerInfo
import org.inkstead.core.RecognizerInput
import org.inkstead.core.RecognizerOutput
import org.inkstead.core.RecognizerTrace
import org.inkstead.core.RecognizerWord
import org.inkstead.core.TextRecognizerAdapter

/** The page's recognized handwriting (AUD-12) for TalkBack, while it still matches the ink (UI-20). */
internal fun InkPage.recognizedPageText(): String? =
    recognizedText(ignoreMarks = true)?.takeIf { it.current }?.text

/** The pages of the notebook whose recognized text is missing or stale, as [recognizeSettings] reads them. */
internal fun InkNotebook.pagesToRecognizeForSearch(): List<String> = pagesToRecognize(ignoreMarks = true)

/** True when the app has a handwriting recognizer for [recognizePageText]. */
internal val canRecognizePages: Boolean get() = HandwritingReaders.platform != null

/**
 * Recognizes the whole page now, as background recognition for search does, and stores the result
 * next to it (`p-….text.json`). Null when there is no handwriting to read.
 */
internal fun InkPage.recognizePageText(): String? {
    val reader = HandwritingReaders.platform ?: return null
    return recognizeForSearch(ReaderAdapter(reader), recognizeSettings()).text.takeIf { it.isNotBlank() }
}

/** The app's languages, ignoring highlighter and shapes, with the platform recognizer allowed. */
internal fun recognizeSettings() = RecognizeSettings(
    langs = HandwritingReaders.preferredLanguages(),
    ignoreMarks = true,
    coreOnly = false,
    context = null,
)

/** [HandwritingReader] as the core's text recognizer: strokes in, words out (no boxes). */
internal class ReaderAdapter(private val reader: HandwritingReader) : TextRecognizerAdapter {
    override fun info() = RecognizerInfo(id = reader.id, version = reader.version, input = RecognizerInput.INK)

    override fun languages(): List<String> = reader.languages()

    override fun recognizeImage(
        width: UInt,
        height: UInt,
        pixels: ByteArray,
        langs: List<String>,
        context: String?,
        printed: Boolean,
    ) = RecognizerOutput(words = emptyList(), error = "reads strokes, not pictures")

    override fun recognizeInk(traces: List<RecognizerTrace>, langs: List<String>, context: String?): RecognizerOutput =
        try {
            val words = reader.read(
                traces.map { t -> t.points.map { TracePoint(it.x.toFloat(), it.y.toFloat(), it.tMs) } },
                langs,
                context,
            )
            RecognizerOutput(
                words = words.map { RecognizerWord(text = it.text, alt = it.alt, conf = it.conf, rect = null, line = it.line?.toUInt()) },
                error = null,
            )
        } catch (e: Exception) {
            RecognizerOutput(words = emptyList(), error = e.message ?: e.javaClass.simpleName)
        }
}
