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

/** The words of the page's last recognition, with their strokes, for "Correct" (flow 9). */
internal fun InkPage.recognizedWordList(): List<org.inkstead.app.ink.RecognizedWordInfo> =
    recognizedText(ignoreMarks = true)?.words.orEmpty().map {
        org.inkstead.app.ink.RecognizedWordInfo(
            text = it.text,
            rect = org.inkstead.app.ink.InkRect(it.rect.x, it.rect.y, it.rect.width, it.rect.height),
            line = it.line.toInt(),
            strokes = it.strokes,
        )
    }

/** "Correct" under "Read as": [text] for the word written with [strokes]; empty takes it off. */
internal fun InkPage.correctWord(strokes: List<String>, text: String): Boolean =
    correctRecognizedWord(strokes, text) != null

/** Reads the strokes [ids] on their own, as a selection is read; nothing is stored. */
internal fun InkPage.readStrokeText(ids: List<String>): String? {
    val reader = HandwritingReaders.platform ?: return null
    return recognizeSelection(ids, ReaderAdapter(reader), recognizeSettings()).text.trim()
}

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
            // The reader gives words without places: read the page line by line, so every word gets
            // its line's place (live math writes answers after a line, AUD-21).
            val all = traces.map { t -> t.points.map { TracePoint(it.x.toFloat(), it.y.toFloat(), it.tMs) } }
            val out = ArrayList<RecognizerWord>()
            for ((n, line) in org.inkstead.app.recognize.InkLines.group(all).withIndex()) {
                val words = reader.read(line, langs, context)
                val boxes = org.inkstead.app.recognize.InkLineBoxes.share(org.inkstead.app.recognize.InkLineBoxes.of(line), words.map { it.text })
                for ((w, b) in words.zip(boxes)) {
                    out += RecognizerWord(text = w.text, alt = w.alt, conf = w.conf, rect = org.inkstead.core.Rect(b[0], b[1], b[2], b[3]), line = n.toUInt())
                }
            }
            RecognizerOutput(words = out, error = null)
        } catch (e: Exception) {
            RecognizerOutput(words = emptyList(), error = e.message ?: e.javaClass.simpleName)
        }
}
