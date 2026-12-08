// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import org.inkstead.app.audio.Recording
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/** The library path of a notebook recording's audio file. */
fun audioLibraryPath(notebookPath: String, rec: Recording): String =
    (if (notebookPath.isEmpty()) "" else "$notebookPath/") + "audio/" + rec.file

/** The parts of voice notes and transcripts that need no Android: tested on the JVM. */
object SpeechLogic {
    /** The plain text, paragraphs separated by blank lines. */
    fun plainText(cues: List<TranscriptCue>): String = buildString {
        for (cue in cues) {
            if (isNotEmpty()) append(if (cue.newParagraph) "\n\n" else " ")
            append(cue.text)
        }
    }

    /** The cue and word spoken at [ms]: the last word that started at or before it. */
    fun position(cues: List<TranscriptCue>, ms: Long): Pair<Int, Int>? {
        val cue = cues.indexOfLast { it.startMs <= ms }
        if (cue < 0) return null
        val word = cues[cue].words.indexOfLast { it.atMs <= ms }.coerceAtLeast(0)
        return cue to word
    }

    /** The words whose start lies in [from]..[to], in order. */
    fun wordsBetween(cues: List<TranscriptCue>, from: Long, to: Long): List<TranscriptWord> =
        cues.filter { it.endMs >= from && it.startMs <= to }.flatMap { c -> c.words.filter { it.atMs in from..to } }

    /** Cue index ranges, one per paragraph. */
    fun paragraphs(cues: List<TranscriptCue>): List<IntRange> {
        val out = ArrayList<IntRange>()
        var start = 0
        for (i in 1 until cues.size) {
            if (cues[i].newParagraph) {
                out += start until i
                start = i
            }
        }
        if (start < cues.size) out += start until cues.size
        return out
    }

    /** The paragraphs (indexes into [paragraphs]) spoken while the lassoed ink was written: any cue in [range]. */
    fun passagesIn(cues: List<TranscriptCue>, paragraphs: List<IntRange>, range: LongRange): List<Int> =
        paragraphs.indices.filter { p -> paragraphs[p].any { c -> cues[c].endMs >= range.first && cues[c].startMs <= range.last } }

    /**
     * When the passages spoken near lassoed ink start (flow 5, Main's "Said at 0:12, 0:37"), in
     * order; empty when nothing was said then, and the chip says "Written at" instead.
     */
    fun saidAt(cues: List<TranscriptCue>, range: LongRange): List<Long> {
        val paragraphs = paragraphs(cues)
        return passagesIn(cues, paragraphs, range).map { cues[paragraphs[it].first].startMs }
    }

    /**
     * True when [text] reads right to left: the direction of its first strong character, so
     * Dutch and Arabic messages in one conversation both show the right way (AUD-07).
     */
    fun isRtl(text: String): Boolean {
        for (ch in text) {
            when (Character.getDirectionality(ch)) {
                Character.DIRECTIONALITY_RIGHT_TO_LEFT, Character.DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC -> return true
                Character.DIRECTIONALITY_LEFT_TO_RIGHT -> return false
            }
        }
        return false
    }

    /** Messages grouped by local day, oldest first. */
    fun days(messages: List<VoiceMessage>, zone: ZoneId = ZoneId.systemDefault()): List<Pair<LocalDate, List<VoiceMessage>>> =
        messages.sortedBy { it.atMs }
            .groupBy { Instant.ofEpochMilli(it.atMs).atZone(zone).toLocalDate() }
            .toList()

    /**
     * Live search within voice notes (flow 5 `5:voice`): matches query terms against transcript/message
     * text, heading, ISO date, conversation title/folder, and language code.
     */
    fun filterVoiceMessages(
        messages: List<VoiceMessage>,
        query: String,
        conversationTitle: String = "",
        zone: ZoneId = ZoneId.systemDefault(),
    ): List<VoiceMessage> {
        val terms = query.trim().lowercase().split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (terms.isEmpty()) return messages
        val convLower = conversationTitle.lowercase()
        return messages.filter { m ->
            val dateStr = Instant.ofEpochMilli(m.atMs).atZone(zone).toLocalDate().toString()
            val haystack = buildString {
                append(m.text.lowercase())
                append(' ')
                append(m.heading.lowercase())
                append(' ')
                append(dateStr)
                append(' ')
                append(convLower)
                append(' ')
                append(m.lang.lowercase())
            }
            terms.all { it in haystack }
        }
    }

    /** What the microphone does with the finger (AUD-07 points 2 and 3). */
    enum class Press { Keep, Cancel, Lock }

    /** Slide left past [CANCEL_DP] cancels, up past [LOCK_DP] locks; [dx] is leading-negative. */
    fun press(dx: Float, dy: Float, rtl: Boolean): Press {
        val toward = if (rtl) -dx else dx
        return when {
            toward < -CANCEL_DP -> Press.Cancel
            dy < -LOCK_DP -> Press.Lock
            else -> Press.Keep
        }
    }

    /** A press shorter than this is a tap, which starts a locked recording. */
    const val TAP_MS = 300L
    const val CANCEL_DP = 110f
    const val LOCK_DP = 70f

    /** The default model when the setting is empty: the installed recommended one, else the first recommended. */
    fun effectiveModel(setting: String, models: List<SpeechModel>): String =
        setting.ifEmpty { models.firstOrNull { it.recommended && it.installed }?.id ?: models.firstOrNull { it.recommended }?.id.orEmpty() }

    /** The task line for "Make task": the text on one line. */
    fun taskText(message: VoiceMessage): String = message.text.replace('\n', ' ').trim()

    /** A file name for an exported transcript. */
    fun exportName(title: String, format: TranscriptFormat): String =
        title.replace(Regex("[\\\\/:*?\"<>|]"), " ").trim().ifEmpty { "Transcript" } + "." + format.ext

    /** Resamples 16-bit mono PCM by linear interpolation; enough for speech going to 16 kHz. */
    fun resample(input: ShortArray, fromRate: Int, toRate: Int): ShortArray {
        if (fromRate == toRate || input.isEmpty()) return input
        val n = ((input.size.toLong() * toRate) / fromRate).toInt()
        val out = ShortArray(n)
        val step = fromRate.toDouble() / toRate
        for (i in 0 until n) {
            val pos = i * step
            val a = pos.toInt().coerceAtMost(input.size - 1)
            val b = (a + 1).coerceAtMost(input.size - 1)
            val f = pos - a
            out[i] = (input[a] * (1 - f) + input[b] * f).toInt().toShort()
        }
        return out
    }

    /** Interleaved 16-bit PCM of [channels] channels to mono, by the mean. */
    fun downmix(input: ShortArray, channels: Int): ShortArray {
        if (channels <= 1) return input
        val n = input.size / channels
        return ShortArray(n) { i ->
            var sum = 0
            for (c in 0 until channels) sum += input[i * channels + c]
            (sum / channels).toShort()
        }
    }
}
