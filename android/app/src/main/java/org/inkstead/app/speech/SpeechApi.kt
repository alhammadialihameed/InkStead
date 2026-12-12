// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkPageHandle

// The M5 speech side of the core (AUD-07 to AUD-11), without Android imports: voice notes, the
// transcription queue, transcripts and speech models. Recordings are named by their library path
// (`Courses/Biology.ink/audio/r_….m4a`, `Voice notes/audio/….m4a`); times are milliseconds within
// the recording. See docs/formats/transcript-format.md.

data class VoiceConversation(
    /** Library path of the conversation's Markdown note. */
    val path: String,
    val title: String,
    val messages: Int,
    /** Newest message, Unix ms (0 when empty). */
    val lastMs: Long,
) {
    val isInbox: Boolean get() = path == INBOX

    companion object {
        const val INBOX = "Voice notes/Inbox.md"
    }
}

enum class VoiceMessageKind { Voice, Text, Photo }

/** How a transcript stands, for the spinner and the notices. */
enum class TranscriptState {
    NotStarted, Queued, Running, WaitingModel, Paused, NoSpeech, Done, Failed;

    val isPending: Boolean get() = this == Queued || this == Running || this == Paused
}

data class VoiceMessage(
    val id: String,
    val kind: VoiceMessageKind,
    /** Unix ms. */
    val atMs: Long,
    /** The local time when it was made, "Oct 25, 2026, 09:14". */
    val heading: String,
    val audioPath: String?,
    val photoPath: String?,
    val durationMs: Long,
    val lang: String,
    val model: String,
    /** The transcript, the typed text or the caption. */
    val text: String,
    val transcript: TranscriptState,
    val doneMs: Long,
    /** Why transcription failed, in English. */
    val message: String,
)

data class VoiceNoteStart(val id: String, val chunkPath: String)

data class TranscriptWord(val text: String, val atMs: Long, val conf: Float, val lowConfidence: Boolean)

data class TranscriptCue(
    val index: Int,
    val startMs: Long,
    val endMs: Long,
    val speaker: String?,
    val speakerName: String?,
    val lang: String?,
    val approximate: Boolean,
    val newParagraph: Boolean,
    val words: List<TranscriptWord>,
) {
    val text: String get() = words.joinToString(" ") { it.text }
}

data class TranscriptSpeaker(val key: String, val name: String)

data class Transcript(
    val audioPath: String,
    /** `local`, or `api:<connection>`. */
    val engine: String,
    val model: String,
    val lang: String,
    val created: String,
    val complete: Boolean,
    val doneMs: Long,
    val durationMs: Long,
    val cues: List<TranscriptCue>,
    val speakers: List<TranscriptSpeaker>,
    /** Segments left out as likely repetition loops. */
    val filtered: Int,
) {
    val text: String get() = SpeechLogic.plainText(cues)
}

data class TranscriptMatch(val cue: Int, val word: Int, val len: Int, val atMs: Long)

enum class TranscriptFormat(val ext: String, val mime: String) {
    Markdown("md", "text/markdown"),
    Text("txt", "text/plain"),
    WebVtt("vtt", "text/vtt"),
    Srt("srt", "application/x-subrip"),
}

enum class SpeechJobState { Queued, WaitingModel, Running, Paused, Done, NoSpeech, Failed }

/** What to transcribe with (AUD-08 settings). */
data class SpeechJobOptions(
    /** `auto` or a Whisper language code. */
    val lang: String = "auto",
    /** Model id; empty for the default (`small-q5_1`). */
    val model: String = "",
    val translate: Boolean = false,
    val vocabulary: Boolean = true,
    val speakers: Boolean = false,
    val speakerCount: Int = 0,
    val threads: Int = 0,
    val speakersOnly: Boolean = false,
    val again: Boolean = false,
)

data class SpeechJob(
    val id: String,
    val audioPath: String,
    val state: SpeechJobState,
    val doneMs: Long,
    val durationMs: Long,
    val message: String,
    val user: Boolean,
    val options: SpeechJobOptions,
)

data class SpeechJobInput(
    val audioFile: String,
    /** 16 kHz mono signed 16-bit little-endian PCM, no header. */
    val pcmFile: String,
    val fromMs: Long,
    val sampleRate: Int,
)

enum class SpeechModelTier { VeryFast, Fast, Standard, Accurate, VeryAccurate, English }

data class SpeechModel(
    val id: String,
    val tier: SpeechModelTier,
    val file: String,
    val sizeMb: Int,
    val ramMb: Int,
    val englishOnly: Boolean,
    val recommended: Boolean,
    val fits: Boolean,
    val available: Boolean,
    val installed: Boolean,
    val downloadBytes: Long,
    val version: String?,
    val newerVersion: String?,
    val lastUsedMs: Long,
    val unused: Boolean,
    val license: String,
)

enum class ModelDownloadState { Downloading, Verifying, Done, Stopped, Failed }

data class ModelDownload(val id: String, val bytes: Long, val total: Long, val state: ModelDownloadState, val message: String)

/** A speaker model (AUD-10) from the signed model list. */
data class SpeakerModel(
    val id: String,
    /** In the verified model list, so it can be downloaded. */
    val available: Boolean,
    val installed: Boolean,
    val downloadBytes: Long,
    val version: String?,
    val newerVersion: String?,
    val license: String,
)

/** The live transcript while recording a voice note (AUD-08 step 8). */
data class LiveTranscript(
    /** Text that no longer changes. */
    val stable: String,
    /** Text that may still change; shown lighter. */
    val tentative: String,
    val heardMs: Long,
    /** Paused for low battery. */
    val paused: Boolean,
)

/** The speech calls of a library. Blocking; call them off the main thread. */
interface SpeechLibrary {
    fun recordingsOverview(offset: Long, limit: Int): RecordingPage
    // Voice notes (AUD-07).
    fun voiceInbox(): String
    fun voiceConversations(): List<VoiceConversation>
    fun createVoiceConversation(title: String): VoiceConversation
    fun voiceMessages(conversation: String): List<VoiceMessage>
    fun startVoiceNote(conversation: String): VoiceNoteStart

    /** Close the chunk file first. Null for a note under half a second. */
    fun finishVoiceNote(): VoiceMessage?
    fun cancelVoiceNote()
    fun voiceNoteRecording(): Boolean
    fun repairVoiceNotes(): List<VoiceMessage>
    fun addVoiceText(conversation: String, text: String): VoiceMessage
    fun addVoicePhoto(conversation: String, sourcePath: String, caption: String): VoiceMessage
    fun editVoiceMessage(conversation: String, id: String, text: String): VoiceMessage
    fun deleteVoiceMessage(conversation: String, id: String)

    /** "Move to note": to the end of [notePath], or of a new note named [newTitle]. */
    fun moveVoiceMessage(conversation: String, id: String, notePath: String?, newTitle: String): String

    // Transcripts (AUD-08, AUD-10, AUD-11).
    fun transcript(audioPath: String, pauseMs: Long): Transcript?
    fun editTranscriptCue(audioPath: String, cue: Int, text: String, pauseMs: Long): Transcript
    fun renameTranscriptSpeaker(audioPath: String, key: String, name: String, pauseMs: Long): Transcript
    fun assignTranscriptSpeaker(audioPath: String, cue: Int, key: String, pauseMs: Long): Transcript
    fun searchTranscript(audioPath: String, query: String): List<TranscriptMatch>
    fun exportTranscript(audioPath: String, format: TranscriptFormat, pauseMs: Long): String

    // The queue (AUD-08).
    fun queueTranscription(audioPath: String, options: SpeechJobOptions, user: Boolean): SpeechJob
    fun speechJobs(): List<SpeechJob>
    fun speechJobFor(audioPath: String): SpeechJob?
    fun nextSpeechJob(): SpeechJob?
    fun speechJobInput(id: String): SpeechJobInput

    /** Runs a job with the core's whisper.cpp. Blocking. */
    fun runSpeechJob(id: String): SpeechJob
    fun pauseSpeechJobs()
    fun resumeSpeechJobs()
    fun cancelSpeechJob(id: String)

    // Models (AUD-09).
    fun speechModels(ramMb: Long): List<SpeechModel>
    fun refreshSpeechManifest(baseUrl: String?): Long

    /** Blocking; poll [speechModelDownload] from another thread. */
    fun downloadSpeechModel(id: String, ramMb: Long, baseUrl: String?)
    fun speechModelDownload(id: String): ModelDownload?
    fun stopSpeechModelDownload(id: String)
    fun deleteSpeechModel(id: String)
    fun speechModelsDir(): String

    // Speaker labels (AUD-10). Downloads report through speechModelDownload.
    fun speakerModels(): List<SpeakerModel> = emptyList()

    /** Blocking. */
    fun downloadSpeakerModel(id: String, baseUrl: String?): Unit = throw UnsupportedOperationException("Speaker models are not part of this build")
    fun deleteSpeakerModel(id: String) {}
    val speakerLabelsAvailable: Boolean get() = false

    // The on-device math model (AUD-18), kind "math" in the same list. Downloads report through
    // speechModelDownload.
    fun mathModels(): List<SpeakerModel> = emptyList()

    /** Blocking. */
    fun downloadMathModel(id: String, baseUrl: String?): Unit = throw UnsupportedOperationException("Math models are not part of this build")
    fun deleteMathModel(id: String) {}

    // Live transcript while recording (AUD-08 step 8).
    /** Returns the speech model it uses; throws without one. */
    fun startLiveTranscript(lang: String, rate: Int): String = throw UnsupportedOperationException("No live transcript in this build")

    /** Only buffers; fine from the recording thread. */
    fun pushLiveAudio(samples: FloatArray, rate: Int) {}

    /** Blocking; about once a second off the main thread. The text when it changed. */
    fun stepLiveTranscript(): LiveTranscript? = null
    fun setLiveLowPower(low: Boolean) {}
    fun stopLiveTranscript(): LiveTranscript? = null
}

interface SpeechPage {
    /** When the strokes and objects [ids] were written in recording [rec] (AUD-11). */
    fun transcriptRange(ids: List<String>, rec: String): LongRange?
}

/** Picks the speech side of a core handle. */
interface SpeechSupport {
    /** whisper.cpp is part of this build of the core. */
    val engineBuiltIn: Boolean
    fun library(handle: InkLibraryHandle): SpeechLibrary?
    fun page(handle: InkPageHandle): SpeechPage?
}

data class RecordingPage(
    val rows: List<RecordingSummary>,
    val total: Long,
    val locked: Int,
    val unreadable: Int,
)

data class RecordingSummary(
    val path: String,
    val owner: String,
    val id: String,
    val title: String,
    val startedMs: Long,
    val durationMs: Long,
    val local: Boolean,
    val hasTranscript: Boolean,
    val waveform: List<Float>?,
)
