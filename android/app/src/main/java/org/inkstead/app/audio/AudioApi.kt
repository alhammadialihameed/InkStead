// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkPageHandle

// The M5 audio side of the core (AUD-01 to AUD-06), without Android imports. Times are
// milliseconds within a recording, pauses left out. See docs/formats/audio-format.md.

data class RecordingSegment(val wallStart: String, val fromMs: Long, val toMs: Long)

/** [kind] is `page`, `marker`, `interrupted`, `route-change` or one the app does not know. */
data class RecordingEvent(val atMs: Long, val kind: String, val detail: String) {
    val isMark: Boolean get() = kind == KIND_MARKER
    val isPage: Boolean get() = kind == KIND_PAGE

    companion object {
        const val KIND_MARKER = "marker"
        const val KIND_PAGE = "page"
        const val KIND_INTERRUPTED = "interrupted"
        const val KIND_ROUTE = "route-change"
    }
}

/** A recording's metadata (`r_<ULID>.json`). */
data class Recording(
    val id: String,
    val title: String,
    /** File name in the notebook's `audio/` folder. */
    val file: String,
    val sha256: String = "",
    /** RFC 3339 UTC with milliseconds. */
    val started: String,
    val durationMs: Long,
    val sampleRate: Int = 48_000,
    val channels: Int = 1,
    val bitrate: Int = 64_000,
    val source: String? = null,
    val originalName: String? = null,
    val transcript: String? = null,
    val segments: List<RecordingSegment> = emptyList(),
    /** Sorted by time. */
    val events: List<RecordingEvent> = emptyList(),
) {
    /** `m4a`, or `aac` for an imported ADTS file. */
    val ext: String get() = file.substringAfterLast('.', "m4a")
    val isImported: Boolean get() = source == "import"
    val marks: List<RecordingEvent> get() = events.filter { it.isMark }
}

data class RecordingSize(val recording: Recording, val bytes: Long, val local: Boolean)

data class RecordingStart(val id: String, val chunkPath: String, val chunkMs: Long)

data class RecordingStatus(
    val id: String,
    val notebookId: String,
    val title: String,
    val elapsedMs: Long,
    val paused: Boolean,
    val chunk: Int,
    val chunkPath: String,
)

/** A recording a crash interrupted, finished at launch. */
data class RepairedRecording(val notebookId: String, val notebookPath: String, val recording: Recording, val droppedBytes: Long)

data class AudioStamp(val rec: String, val atMs: Long)

/** A stroke or object with a time in a recording. */
data class StampedItem(val id: String, val rec: String, val atMs: Long)

data class AudioHit(val id: String, val rec: String, val atMs: Long, val playFromMs: Long)

enum class ReplayMode { Follow, DimFuture, BuildUp, Off }

/** A notebook's replay settings (AUD-03), `audioReplay` in `book.json`. */
data class ReplaySettings(
    val mode: ReplayMode = ReplayMode.Follow,
    val followPage: Boolean = true,
    val futureOpacity: Float = 0.2f,
    val highlightMs: Long = 3_000,
    val showUntimestamped: Boolean = true,
)

/** How one item looks at a moment of playback. [points] null draws all of a stroke. */
data class ItemReplay(
    val id: String,
    val visible: Boolean = true,
    val opacity: Float = 1f,
    val highlight: Float = 0f,
    val outline: Boolean = false,
    val points: Int? = null,
)

data class PageMoment(val atMs: Long, val pageId: String)

data class AudioUsage(val notebookId: String, val path: String, val recordings: Int, val bytes: Long)

/** A moment in a recording, read from a `#t=` time link. */
data class TimeLink(val notebook: String, val rec: String, val ext: String, val atMs: Long, val filePath: String)

/** The library's recording clock and recordings. One recording per device at a time. */
interface AudioLibrary {
    /** [bitrate] is 48000, 64000 or 128000; [pageId] is the page shown now. */
    fun startRecording(notebookId: String, title: String, bitrate: Int, pageId: String?): RecordingStart
    fun pauseRecording(): RecordingStatus
    fun resumeRecording(): RecordingStatus
    fun recordingStatus(): RecordingStatus?

    /** "Mark moment"; returns its time. */
    fun markRecording(label: String): Long
    fun labelRecordingMark(atMs: Long, label: String)
    fun recordingPage(pageId: String): Long

    /** A call or another app took the microphone: logs it and pauses. */
    fun interruptRecording(reason: String): RecordingStatus
    fun recordingRouteChange(to: String): Long

    /** The path of the next chunk file. */
    fun nextRecordingChunk(): String

    /** Joins the chunks into `r_<ULID>.m4a`. Close the chunk file first; off the main thread. */
    fun stopRecording(): Recording
    fun cancelRecording()
    fun repairRecordings(): List<RepairedRecording>
    fun audioStamp(notebookId: String, durationMs: Long): AudioStamp?

    fun startWriteAlong(notebookId: String, rec: String, positionMs: Long)
    fun updateWriteAlong(positionMs: Long, playing: Boolean, rate: Float)
    fun stopWriteAlong()

    /** Moves a recording to the library trash; returns the trash entry id. */
    fun deleteRecording(notebookId: String, rec: String, removeTimestamps: Boolean): String
    fun restoreTrash(entryId: String)

    /** M4A (AAC-LC) or ADTS-AAC, kept as it is. */
    fun importRecording(notebookId: String, path: String, title: String): Recording

    /** AUD-26 "Save as recording": the spoken version, as a recording with `spoken: true`. */
    fun importSpokenRecording(notebookId: String, path: String, title: String): Recording = importRecording(notebookId, path, title)

    /** AUD-26 for a Markdown note: `<Note> (spoken).m4a`, embedded at its end. Returns its path. */
    fun saveSpokenForNote(notePath: String, path: String): String =
        throw UnsupportedOperationException("This build of the core keeps no spoken versions.")
    fun audioUsage(): List<AudioUsage>
    fun playbackPosition(rec: String): Long?
    fun setPlaybackPosition(rec: String, atMs: Long)
}

interface AudioNotebook {
    /** Oldest first. */
    fun recordings(): List<Recording>
    fun recordingSizes(): List<RecordingSize>

    /** Absolute path of the audio file; it may not be on this device yet. */
    fun audioPath(rec: String): String
    fun renameRecording(rec: String, title: String): Recording
    fun labelMark(rec: String, atMs: Long, label: String): Recording
    fun replaySettings(): ReplaySettings
    fun setReplaySettings(settings: ReplaySettings)
    fun clearTimestamps(rec: String): Int

    /** When playback turns the page, sorted by time. */
    fun moments(rec: String): List<PageMoment>
}

interface AudioPage {
    /** Earliest first. */
    fun stampedItems(): List<StampedItem>

    /** The stamped item within 12 pt of a finger tap (page pt). */
    fun hit(x: Float, y: Float, leadMs: Long): AudioHit?
    fun replay(rec: String, tMs: Long, settings: ReplaySettings): List<ItemReplay>

    /** The outline of a stroke's first [points] points; empty draws it whole. */
    fun partialOutline(strokeId: String, points: Int): FloatArray
}

/** Picks the audio side of a core handle, and the free functions. */
interface AudioSupport {
    val isNative: Boolean
    fun library(handle: InkLibraryHandle): AudioLibrary?
    fun notebook(handle: InkNotebookHandle): AudioNotebook?
    fun page(handle: InkPageHandle): AudioPage?

    /** `[[Biology.ink/audio/r_….m4a#t=754|12:34]]`. */
    fun timeLink(notebookPath: String, rec: String, ext: String, atMs: Long): String
    fun parseTimeLink(link: String): TimeLink?
}
