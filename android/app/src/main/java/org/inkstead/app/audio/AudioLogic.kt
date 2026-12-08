// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import java.util.Locale

/** Recording quality (AUD-01): always AAC-LC, mono, 48 kHz. */
enum class AudioQuality(val bitrate: Int, val key: String) {
    Speech(48_000, "speech"),
    Standard(64_000, "standard"),
    High(128_000, "high");

    companion object {
        fun of(key: String?): AudioQuality = entries.firstOrNull { it.key == key } ?: Standard
    }
}

/** Times on the recording bar, the player and the menus. */
object AudioTime {
    /** `m:ss`, or `h:mm:ss` from an hour on, with Western digits unless [arabicDigits]. */
    fun format(ms: Long, arabicDigits: Boolean = false): String {
        val total = (ms.coerceAtLeast(0) / 1000)
        val h = total / 3600
        val m = (total % 3600) / 60
        val s = total % 60
        val text = if (h > 0) String.format(Locale.ROOT, "%d:%02d:%02d", h, m, s) else String.format(Locale.ROOT, "%d:%02d", m, s)
        return if (arabicDigits) toArabicIndic(text) else text
    }

    fun toArabicIndic(text: String): String = buildString(text.length) {
        for (c in text) append(if (c in '0'..'9') ('٠' + (c - '0')) else c)
    }

    /**
     * True when the system asks for Arabic-Indic digits (the `nu-arab` numbering of the regional
     * preferences). Arabic alone keeps Western digits, as the spec says for the recording bar.
     */
    fun wantsArabicDigits(locale: Locale): Boolean = locale.getUnicodeLocaleType("nu") == "arab"
}

/** Playback speed steps (AUD-05). Every platform uses the ones HarmonyOS supports. */
object PlaybackSpeeds {
    val steps: List<Float> = listOf(0.5f, 0.75f, 1f, 1.25f, 1.5f, 1.75f, 2f, 3f)

    /** The next step up, back to the slowest after the fastest. */
    fun next(speed: Float): Float {
        val i = steps.indexOfFirst { it > speed + 0.001f }
        return if (i < 0) steps.first() else steps[i]
    }

    fun nearest(speed: Float): Float = steps.minBy { kotlin.math.abs(it - speed) }

    /** `1×`, `1.25×`, `0.5×`. */
    fun label(speed: Float): String {
        val s = if (speed == speed.toInt().toFloat()) speed.toInt().toString() else speed.toString().trimEnd('0')
        return "$s×"
    }
}

object AudioChoices {
    /** Lead-in on tap (AUD-02), seconds. */
    val leadIns = listOf(0, 1, 2, 3, 5, 10)

    /** Skip step (AUD-05), seconds. */
    val skipSteps = listOf(5, 10, 15, 30)

    /** Free space below which the app warns before recording, and stops a running one (AUD-01). */
    const val WARN_FREE_BYTES = 200L * 1024 * 1024
    const val STOP_FREE_BYTES = 50L * 1024 * 1024
}

/**
 * Watches a running recording and prompts Keep going / Stop recording once it passes [thresholdMs]
 * (default 2 hours, flow 5 `5:rec-keep-going`).
 */
class LongRecordingGuard(val thresholdMs: Long = DEFAULT_THRESHOLD_MS) {
    private var acknowledgedForId: String? = null

    fun shouldPrompt(recordingId: String, elapsedMs: Long, paused: Boolean): Boolean {
        if (paused || recordingId.isEmpty() || thresholdMs <= 0L) return false
        if (acknowledgedForId == recordingId) return false
        return elapsedMs >= thresholdMs
    }

    fun keepGoing(recordingId: String) {
        acknowledgedForId = recordingId
    }

    fun reset() {
        acknowledgedForId = null
    }

    companion object {
        const val DEFAULT_THRESHOLD_MS = 2L * 60L * 60L * 1000L
    }
}

/**
 * Detects low-storage failures and clears safe temporary app caches without touching user notes
 * or library files (flow 5 `5:rec-storage`).
 */
object StorageSpaceHelper {
    private val SAFE_CACHE_DIRS = listOf("export", "audio-import", "image_cache", "pdf-cache", "thumbnails")
    private val MARKERS = listOf(
        "no space left",
        "not enough space",
        "out of space",
        "insufficient storage",
        "storage is full",
        "storage full",
        "disk full",
        "enospc",
        "free up space",
        "device is full",
    )

    fun isStorageError(message: String?): Boolean {
        val lower = message?.lowercase(Locale.ROOT).orEmpty()
        if (lower.isEmpty()) return false
        return MARKERS.any { it in lower }
    }

    /** Deletes only temporary cache directories and `.tmp`/`.part` files inside [cacheDir]. Returns bytes freed. */
    fun clearSafeCaches(cacheDir: java.io.File): Long {
        if (!cacheDir.isDirectory) return 0L
        var freed = 0L
        for (name in SAFE_CACHE_DIRS) {
            val target = java.io.File(cacheDir, name)
            if (target.exists()) {
                freed += sizeOf(target)
                target.deleteRecursively()
            }
        }
        cacheDir.listFiles()?.forEach { child ->
            if (child.isFile && (child.name.endsWith(".tmp") || child.name.endsWith(".part"))) {
                freed += child.length()
                child.delete()
            }
        }
        return freed
    }

    private fun sizeOf(file: java.io.File): Long {
        if (file.isFile) return file.length()
        return file.listFiles()?.sumOf { sizeOf(it) } ?: 0L
    }
}

/** ADTS framing for the AAC frames the encoder gives out (audio-format.md, "Recording time"). */
object Adts {
    const val HEADER_SIZE = 7
    private val rates = intArrayOf(96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350)

    fun frequencyIndex(sampleRate: Int): Int = rates.indexOf(sampleRate).also { require(it >= 0) { "No ADTS index for $sampleRate Hz" } }

    fun sampleRateOf(index: Int): Int = rates[index]

    /** A 7-byte header (no CRC, MPEG-4, AAC-LC) for one raw data block of [payload] bytes. */
    fun header(payload: Int, sampleRate: Int, channels: Int): ByteArray {
        val len = payload + HEADER_SIZE
        require(len < 1 shl 13) { "ADTS frame too long: $len" }
        val freq = frequencyIndex(sampleRate)
        val profile = 1 // AAC LC is object type 2, written as 2 - 1.
        return byteArrayOf(
            0xFF.toByte(),
            0xF1.toByte(), // sync, MPEG-4, layer 0, no CRC
            ((profile shl 6) or (freq shl 2) or ((channels shr 2) and 1)).toByte(),
            (((channels and 3) shl 6) or ((len shr 11) and 3)).toByte(),
            ((len shr 3) and 0xFF).toByte(),
            (((len and 7) shl 5) or 0x1F).toByte(),
            0xFC.toByte(), // buffer fullness 0x7FF, one raw data block
        )
    }

    /** The frame length from a header, or -1 when [b] at [off] is not an ADTS header. */
    fun frameLength(b: ByteArray, off: Int = 0): Int {
        if (b.size < off + HEADER_SIZE) return -1
        if ((b[off].toInt() and 0xFF) != 0xFF || (b[off + 1].toInt() and 0xF0) != 0xF0) return -1
        return ((b[off + 3].toInt() and 3) shl 11) or ((b[off + 4].toInt() and 0xFF) shl 3) or ((b[off + 5].toInt() and 0xE0) ushr 5)
    }
}

/**
 * Counts the encoded audio in the current chunk and says when to move to the next one: after
 * `chunkMs` of audio (30 minutes), as the core asks (AUD-04).
 */
class ChunkClock(chunkMs: Long, sampleRate: Int = 48_000) {
    private val framesPerChunk: Long = (chunkMs * sampleRate / 1000 / SAMPLES_PER_FRAME).coerceAtLeast(1)
    var framesInChunk: Long = 0
        private set

    /** Counts one frame; true when the chunk is full and the next frame goes to a new file. */
    fun frame(): Boolean {
        framesInChunk++
        if (framesInChunk >= framesPerChunk) {
            framesInChunk = 0
            return true
        }
        return false
    }

    companion object {
        const val SAMPLES_PER_FRAME = 1024
    }
}

/** Marks and page turns on the player's timeline (AUD-05), as fractions of the length. */
object AudioTimeline {
    /** [number] counts the marks from 1 in time order (flow 5, Main); 0 for a page turn. */
    data class Marker(val fraction: Float, val event: RecordingEvent, val number: Int = 0)

    fun markers(rec: Recording, durationMs: Long = rec.durationMs): List<Marker> {
        if (durationMs <= 0) return emptyList()
        var lastPage: String? = null
        val numbers = markNumbers(rec.events)
        return rec.events.mapNotNull { e ->
            when {
                e.isMark -> Marker(fraction(e.atMs, durationMs), e, numbers[e] ?: 0)
                // The first page event only says where the recording began.
                e.isPage -> {
                    val turned = lastPage != null && e.detail != lastPage
                    lastPage = e.detail
                    if (turned) Marker(fraction(e.atMs, durationMs), e) else null
                }
                else -> null
            }
        }
    }

    /**
     * The marked moments numbered from 1 in the order they happened, as the recording card and
     * Main count them ("Marked moment 2"); the same numbers go on the waveform and the transcript.
     */
    fun markNumbers(events: List<RecordingEvent>): Map<RecordingEvent, Int> =
        events.filter { it.isMark }.sortedBy { it.atMs }.withIndex().associate { (i, e) -> e to i + 1 }

    /** The marks that fall in [fromMs] until [toMs], with their numbers, for one transcript passage. */
    fun marksBetween(rec: Recording, fromMs: Long, toMs: Long): List<Pair<Int, RecordingEvent>> =
        markNumbers(rec.events).entries.filter { it.key.atMs in fromMs until toMs }.map { it.value to it.key }.sortedBy { it.first }

    fun fraction(atMs: Long, durationMs: Long): Float = if (durationMs <= 0) 0f else (atMs.toFloat() / durationMs).coerceIn(0f, 1f)

    /** The page for "Follow page" at [tMs]: the last moment at or before it. */
    fun followPage(moments: List<PageMoment>, tMs: Long): String? = moments.lastOrNull { it.atMs <= tMs }?.pageId

    /** A skip of [stepMs] from [positionMs], kept inside the recording. */
    fun skip(positionMs: Long, stepMs: Long, durationMs: Long): Long =
        (positionMs + stepMs).coerceIn(0, if (durationMs > 0) durationMs else Long.MAX_VALUE)

    /** Where playback starts for a stamped item: its time minus the lead-in, not below 0. */
    fun playFrom(atMs: Long, leadMs: Long): Long = (atMs - leadMs).coerceAtLeast(0)
}

/**
 * Groups stamped strokes into lines of writing, so the "tappable" mark (AUD-02) is one dotted
 * line under each line of handwriting and not one per stroke.
 */
object TapLines {
    /** A line of stamped ink in page pt. */
    data class Line(val left: Float, val right: Float, val top: Float, val bottom: Float)

    fun group(boxes: List<org.inkstead.app.ink.InkRect>, maxGap: Float = 28f): List<Line> {
        val lines = ArrayList<Line>()
        for (b in boxes.sortedWith(compareBy({ it.y + it.height / 2 }, { it.x }))) {
            if (b.width <= 0f && b.height <= 0f) continue
            val i = lines.indexOfFirst { l ->
                val overlap = minOf(l.bottom, b.bottom) - maxOf(l.top, b.y)
                val minH = maxOf(1f, minOf(l.bottom - l.top, b.height))
                val gap = maxOf(b.x - l.right, l.left - b.right)
                overlap >= 0.4f * minH && gap <= maxOf(maxGap, 0.8f * minH)
            }
            if (i < 0) {
                lines += Line(b.x, b.right, b.y, b.bottom)
            } else {
                val l = lines[i]
                lines[i] = Line(minOf(l.left, b.x), maxOf(l.right, b.right), minOf(l.top, b.y), maxOf(l.bottom, b.bottom))
            }
        }
        return lines
    }
}
