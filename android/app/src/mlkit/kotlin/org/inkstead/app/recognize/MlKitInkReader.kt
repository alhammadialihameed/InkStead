// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.recognize

import com.google.android.gms.tasks.Tasks
import com.google.mlkit.common.model.DownloadConditions
import com.google.mlkit.common.model.RemoteModelManager
import com.google.mlkit.vision.digitalink.recognition.DigitalInkRecognition
import com.google.mlkit.vision.digitalink.recognition.DigitalInkRecognitionModel
import com.google.mlkit.vision.digitalink.recognition.DigitalInkRecognitionModelIdentifier
import com.google.mlkit.vision.digitalink.recognition.DigitalInkRecognizerOptions
import com.google.mlkit.vision.digitalink.recognition.Ink
import com.google.mlkit.vision.digitalink.recognition.RecognitionContext
import com.google.mlkit.vision.digitalink.recognition.WritingArea
import java.util.concurrent.TimeUnit

/**
 * ML Kit Digital Ink Recognition as the core's handwriting recognizer (AUD-12), in the Play build
 * only. It reads the strokes with their timing, one line at a time. A language's model (about
 * 20 MB) downloads the first time it is needed and stays in the app's storage.
 */
object MlKitInkReader : HandwritingReader {
    override val id = "mlkit-digital-ink"
    override val version = "19.0.0"

    override fun languages(): List<String> =
        DigitalInkRecognitionModelIdentifier.allModelIdentifiers()
            .map { it.languageTag }
            // Emoji, shapes and drawings have tags of their own (zxx-…); they are not text.
            .filterNot { it.startsWith("zxx") || it.contains("-x-") }

    override fun read(traces: List<List<TracePoint>>, langs: List<String>, context: String?): List<ReadWord> {
        val identifier = langs.firstNotNullOfOrNull(::identifier) ?: error("no handwriting model for $langs")
        val model = DigitalInkRecognitionModel.builder(identifier).build()
        val models = RemoteModelManager.getInstance()
        if (!Tasks.await(models.isModelDownloaded(model), WAIT_S, TimeUnit.SECONDS)) {
            Tasks.await(models.download(model, DownloadConditions.Builder().build()), DOWNLOAD_S, TimeUnit.SECONDS)
        }
        DigitalInkRecognition.getClient(DigitalInkRecognizerOptions.builder(model).build()).use { recognizer ->
            var before = context.orEmpty()
            return InkLines.group(traces).flatMapIndexed { line, strokes ->
                val ink = Ink.builder().apply {
                    strokes.forEach { s ->
                        addStroke(Ink.Stroke.builder().apply { s.forEach { p -> addPoint(Ink.Point.create(p.x, p.y, p.tMs)) } }.build())
                    }
                }.build()
                val box = area(strokes)
                val asked = RecognitionContext.builder().setPreContext(before.takeLast(PRE_CONTEXT)).setWritingArea(box).build()
                val result = Tasks.await(recognizer.recognize(ink, asked), WAIT_S, TimeUnit.SECONDS)
                val readings = result.candidates.map { it.text }
                readings.firstOrNull()?.let { before = "$before $it".trim() }
                InkLines.words(readings, line, CONFIDENCE)
            }
        }
    }

    override fun prepare(langs: List<String>) {
        val identifier = langs.firstNotNullOfOrNull(::identifier) ?: return
        val model = DigitalInkRecognitionModel.builder(identifier).build()
        Tasks.await(RemoteModelManager.getInstance().download(model, DownloadConditions.Builder().build()), DOWNLOAD_S, TimeUnit.SECONDS)
    }

    override fun hasModel(langs: List<String>): Boolean {
        val identifier = langs.firstNotNullOfOrNull(::identifier) ?: return true
        val model = DigitalInkRecognitionModel.builder(identifier).build()
        return runCatching {
            Tasks.await(RemoteModelManager.getInstance().isModelDownloaded(model), WAIT_S, TimeUnit.SECONDS)
        }.getOrDefault(false)
    }

    /** The model for a tag, or for its language alone ("nl-NL" → "nl"). */
    private fun identifier(tag: String): DigitalInkRecognitionModelIdentifier? =
        sequenceOf(tag, tag.substringBefore('-')).firstNotNullOfOrNull { t ->
            runCatching { DigitalInkRecognitionModelIdentifier.fromLanguageTag(t) }.getOrNull()
        }

    private fun area(strokes: List<List<TracePoint>>): WritingArea {
        val points = strokes.flatten()
        val width = points.maxOf { it.x } - points.minOf { it.x }
        val height = points.maxOf { it.y } - points.minOf { it.y }
        return WritingArea(width.coerceAtLeast(1f), height.coerceAtLeast(1f))
    }

    private const val WAIT_S = 30L
    private const val DOWNLOAD_S = 120L
    private const val PRE_CONTEXT = 20

    // ML Kit gives no confidence the core can compare; its top reading counts as sure enough.
    private const val CONFIDENCE = 0.9
}
