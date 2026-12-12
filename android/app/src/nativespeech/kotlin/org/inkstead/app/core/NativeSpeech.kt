// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.speech.RecordingPage
import org.inkstead.app.speech.RecordingSummary
import org.inkstead.app.speech.recordingWindows
import org.inkstead.app.speech.LiveTranscript
import org.inkstead.app.speech.ModelDownload
import org.inkstead.app.speech.ModelDownloadState
import org.inkstead.app.speech.SpeechJob
import org.inkstead.app.speech.SpeechJobInput
import org.inkstead.app.speech.SpeechJobOptions
import org.inkstead.app.speech.SpeechJobState
import org.inkstead.app.speech.SpeechLibrary
import org.inkstead.app.speech.SpeechModel
import org.inkstead.app.speech.SpeechModelTier
import org.inkstead.app.speech.SpeakerModel
import org.inkstead.app.speech.SpeechPage
import org.inkstead.app.speech.SpeechSupport
import org.inkstead.app.speech.Transcript
import org.inkstead.app.speech.TranscriptCue
import org.inkstead.app.speech.TranscriptFormat
import org.inkstead.app.speech.TranscriptMatch
import org.inkstead.app.speech.TranscriptSpeaker
import org.inkstead.app.speech.TranscriptState
import org.inkstead.app.speech.TranscriptWord
import org.inkstead.app.speech.VoiceConversation
import org.inkstead.app.speech.VoiceMessage
import org.inkstead.app.speech.VoiceMessageKind
import org.inkstead.app.speech.VoiceNoteStart
import org.inkstead.core.InkLibrary
import org.inkstead.core.InkPage
import org.inkstead.core.speechEngineBuiltIn as ffiSpeechEngineBuiltIn
import org.inkstead.core.ModelDownload as FfiModelDownload
import org.inkstead.core.ModelDownloadState as FfiModelDownloadState
import org.inkstead.core.SpeechJob as FfiSpeechJob
import org.inkstead.core.SpeechJobOptions as FfiSpeechJobOptions
import org.inkstead.core.SpeechJobState as FfiSpeechJobState
import org.inkstead.core.SpeechModel as FfiSpeechModel
import org.inkstead.core.SpeechModelTier as FfiSpeechModelTier
import org.inkstead.core.TranscriptFormat as FfiTranscriptFormat
import org.inkstead.core.TranscriptInfo as FfiTranscript
import org.inkstead.core.TranscriptState as FfiTranscriptState
import org.inkstead.core.VoiceConversation as FfiVoiceConversation
import org.inkstead.core.VoiceMessage as FfiVoiceMessage
import org.inkstead.core.VoiceMessageKind as FfiVoiceMessageKind

/**
 * The M5 speech API of the bindings (AUD-07 to AUD-11) adapted to [SpeechSupport]. Compiled only
 * when the bindings have it; SpeechBridge loads it by name. It works on the handles NativeCore
 * made.
 */
object NativeSpeech : SpeechSupport {
    override val engineBuiltIn: Boolean get() = runCatching { ffiSpeechEngineBuiltIn() }.getOrDefault(false)

    override fun library(handle: InkLibraryHandle): SpeechLibrary? = (handle as? NativeLibrary)?.let { NativeSpeechLibrary(it.lib) }

    override fun page(handle: InkPageHandle): SpeechPage? = (handle as? NativePage)?.let { NativeSpeechPage(it.page) }
}

private fun Long.u64(): ULong = coerceAtLeast(0).toULong()

private fun Int.u32(): UInt = coerceAtLeast(0).toUInt()

private fun FfiVoiceConversation.toApp() = VoiceConversation(path, title, messages.toInt(), lastMs)

private fun FfiTranscriptState.toApp(): TranscriptState = when (this) {
    FfiTranscriptState.NOT_STARTED -> TranscriptState.NotStarted
    FfiTranscriptState.QUEUED -> TranscriptState.Queued
    FfiTranscriptState.RUNNING -> TranscriptState.Running
    FfiTranscriptState.WAITING_MODEL -> TranscriptState.WaitingModel
    FfiTranscriptState.PAUSED -> TranscriptState.Paused
    FfiTranscriptState.NO_SPEECH -> TranscriptState.NoSpeech
    FfiTranscriptState.DONE -> TranscriptState.Done
    FfiTranscriptState.FAILED -> TranscriptState.Failed
}

private fun FfiVoiceMessage.toApp() = VoiceMessage(
    id = id,
    kind = when (kind) {
        FfiVoiceMessageKind.VOICE -> VoiceMessageKind.Voice
        FfiVoiceMessageKind.TEXT -> VoiceMessageKind.Text
        FfiVoiceMessageKind.PHOTO -> VoiceMessageKind.Photo
    },
    atMs = atMs,
    heading = heading,
    audioPath = audioPath,
    photoPath = photoPath,
    durationMs = durationMs.toLong(),
    lang = lang,
    model = model,
    text = text,
    transcript = transcript.toApp(),
    doneMs = doneMs.toLong(),
    message = message,
)

private fun FfiTranscript.toApp() = Transcript(
    audioPath = audioPath,
    engine = engine,
    model = model,
    lang = lang,
    created = created,
    complete = complete,
    doneMs = doneMs.toLong(),
    durationMs = durationMs.toLong(),
    cues = cues.map { c ->
        TranscriptCue(
            index = c.index.toInt(),
            startMs = c.startMs.toLong(),
            endMs = c.endMs.toLong(),
            speaker = c.speaker,
            speakerName = c.speakerName,
            lang = c.lang,
            approximate = c.approximate,
            newParagraph = c.newParagraph,
            words = c.words.map { TranscriptWord(it.text, it.atMs.toLong(), it.conf, it.lowConfidence) },
        )
    },
    speakers = speakers.map { TranscriptSpeaker(it.key, it.name) },
    filtered = filtered.toInt(),
)

private fun SpeechJobOptions.toFfi() = FfiSpeechJobOptions(
    lang = lang,
    model = model,
    translate = translate,
    vocabulary = vocabulary,
    speakers = speakers,
    speakerCount = speakerCount.u32(),
    threads = threads.u32(),
    speakersOnly = speakersOnly,
    again = again,
)

private fun FfiSpeechJobOptions.toApp() = SpeechJobOptions(
    lang = lang,
    model = model,
    translate = translate,
    vocabulary = vocabulary,
    speakers = speakers,
    speakerCount = speakerCount.toInt(),
    threads = threads.toInt(),
    speakersOnly = speakersOnly,
    again = again,
)

private fun FfiSpeechJob.toApp() = SpeechJob(
    id = id,
    audioPath = audioPath,
    state = when (state) {
        FfiSpeechJobState.QUEUED -> SpeechJobState.Queued
        FfiSpeechJobState.WAITING_MODEL -> SpeechJobState.WaitingModel
        FfiSpeechJobState.RUNNING -> SpeechJobState.Running
        FfiSpeechJobState.PAUSED -> SpeechJobState.Paused
        FfiSpeechJobState.DONE -> SpeechJobState.Done
        FfiSpeechJobState.NO_SPEECH -> SpeechJobState.NoSpeech
        FfiSpeechJobState.FAILED -> SpeechJobState.Failed
    },
    doneMs = doneMs.toLong(),
    durationMs = durationMs.toLong(),
    message = message,
    user = user,
    options = options.toApp(),
)

private fun FfiSpeechModel.toApp() = SpeechModel(
    id = id,
    tier = when (tier) {
        FfiSpeechModelTier.VERY_FAST -> SpeechModelTier.VeryFast
        FfiSpeechModelTier.FAST -> SpeechModelTier.Fast
        FfiSpeechModelTier.STANDARD -> SpeechModelTier.Standard
        FfiSpeechModelTier.ACCURATE -> SpeechModelTier.Accurate
        FfiSpeechModelTier.VERY_ACCURATE -> SpeechModelTier.VeryAccurate
        FfiSpeechModelTier.ENGLISH -> SpeechModelTier.English
    },
    file = file,
    sizeMb = sizeMb.toInt(),
    ramMb = ramMb.toInt(),
    englishOnly = englishOnly,
    recommended = recommended,
    fits = fits,
    available = available,
    installed = installed,
    downloadBytes = downloadBytes.toLong(),
    version = version,
    newerVersion = newerVersion,
    lastUsedMs = lastUsedMs,
    unused = unused,
    license = license,
)

private fun FfiModelDownload.toApp() = ModelDownload(
    id = id,
    bytes = bytes.toLong(),
    total = total.toLong(),
    state = when (state) {
        FfiModelDownloadState.DOWNLOADING -> ModelDownloadState.Downloading
        FfiModelDownloadState.VERIFYING -> ModelDownloadState.Verifying
        FfiModelDownloadState.DONE -> ModelDownloadState.Done
        FfiModelDownloadState.STOPPED -> ModelDownloadState.Stopped
        FfiModelDownloadState.FAILED -> ModelDownloadState.Failed
    },
    message = message,
)

private fun TranscriptFormat.toFfi(): FfiTranscriptFormat = when (this) {
    TranscriptFormat.Markdown -> FfiTranscriptFormat.MARKDOWN
    TranscriptFormat.Text -> FfiTranscriptFormat.TEXT
    TranscriptFormat.WebVtt -> FfiTranscriptFormat.WEB_VTT
    TranscriptFormat.Srt -> FfiTranscriptFormat.SRT
}

private class NativeSpeechLibrary(private val lib: InkLibrary) : SpeechLibrary {
    override fun recordingsOverview(offset: Long, limit: Int): RecordingPage {
        val page = lib.recordingsOverview(offset.u64(), limit.u32(), object : org.inkstead.core.RecordingSampler {
            override fun windows(file: String, count: UInt) = recordingWindows(file, count)
        })
        return RecordingPage(
            page.rows.map { row ->
                RecordingSummary(row.path, row.owner, row.id, row.title, row.startedMs, row.durationMs.toLong(),
                    row.local, row.hasTranscript, row.waveform?.map { (it.toInt() and 255) / 255f })
            },
            page.total.toLong(), page.skippedLocked.toInt(), page.skippedUnreadable.toInt(),
        )
    }

    override fun voiceInbox(): String = lib.voiceInbox()
    override fun voiceConversations(): List<VoiceConversation> = lib.voiceConversations().map { it.toApp() }
    override fun createVoiceConversation(title: String): VoiceConversation = lib.createVoiceConversation(title).toApp()
    override fun voiceMessages(conversation: String): List<VoiceMessage> = lib.voiceMessages(conversation).map { it.toApp() }
    override fun startVoiceNote(conversation: String): VoiceNoteStart = lib.startVoiceNote(conversation).let { VoiceNoteStart(it.id, it.chunkPath) }
    override fun finishVoiceNote(): VoiceMessage? = lib.finishVoiceNote()?.toApp()
    override fun cancelVoiceNote() = lib.cancelVoiceNote()
    override fun voiceNoteRecording(): Boolean = lib.voiceNoteRecording()
    override fun repairVoiceNotes(): List<VoiceMessage> = lib.repairVoiceNotes().map { it.toApp() }
    override fun addVoiceText(conversation: String, text: String): VoiceMessage = lib.addVoiceText(conversation, text).toApp()

    override fun addVoicePhoto(conversation: String, sourcePath: String, caption: String): VoiceMessage =
        lib.addVoicePhoto(conversation, sourcePath, caption).toApp()

    override fun editVoiceMessage(conversation: String, id: String, text: String): VoiceMessage = lib.editVoiceMessage(conversation, id, text).toApp()
    override fun deleteVoiceMessage(conversation: String, id: String) = lib.deleteVoiceMessage(conversation, id)

    override fun moveVoiceMessage(conversation: String, id: String, notePath: String?, newTitle: String): String =
        lib.moveVoiceMessage(conversation, id, notePath, newTitle)

    override fun transcript(audioPath: String, pauseMs: Long): Transcript? = lib.transcript(audioPath, pauseMs.u64())?.toApp()

    override fun editTranscriptCue(audioPath: String, cue: Int, text: String, pauseMs: Long): Transcript =
        lib.editTranscriptCue(audioPath, cue.u32(), text, pauseMs.u64()).toApp()

    override fun renameTranscriptSpeaker(audioPath: String, key: String, name: String, pauseMs: Long): Transcript =
        lib.renameTranscriptSpeaker(audioPath, key, name, pauseMs.u64()).toApp()

    override fun assignTranscriptSpeaker(audioPath: String, cue: Int, key: String, pauseMs: Long): Transcript =
        lib.assignTranscriptSpeaker(audioPath, cue.u32(), key, pauseMs.u64()).toApp()

    override fun searchTranscript(audioPath: String, query: String): List<TranscriptMatch> =
        lib.searchTranscript(audioPath, query).map { TranscriptMatch(it.cue.toInt(), it.word.toInt(), it.len.toInt(), it.atMs.toLong()) }

    override fun exportTranscript(audioPath: String, format: TranscriptFormat, pauseMs: Long): String =
        lib.exportTranscript(audioPath, format.toFfi(), pauseMs.u64())

    override fun queueTranscription(audioPath: String, options: SpeechJobOptions, user: Boolean): SpeechJob =
        lib.queueTranscription(audioPath, options.toFfi(), user).toApp()

    override fun speechJobs(): List<SpeechJob> = lib.speechJobs().map { it.toApp() }
    override fun speechJobFor(audioPath: String): SpeechJob? = lib.speechJobFor(audioPath)?.toApp()
    override fun nextSpeechJob(): SpeechJob? = lib.nextSpeechJob()?.toApp()

    override fun speechJobInput(id: String): SpeechJobInput =
        lib.speechJobInput(id).let { SpeechJobInput(it.audioFile, it.pcmFile, it.fromMs.toLong(), it.sampleRate.toInt()) }

    override fun runSpeechJob(id: String): SpeechJob = lib.runSpeechJob(id, null, null).toApp()
    override fun pauseSpeechJobs() = lib.pauseSpeechJobs()
    override fun resumeSpeechJobs() = lib.resumeSpeechJobs()
    override fun cancelSpeechJob(id: String) = lib.cancelSpeechJob(id)
    override fun speechModels(ramMb: Long): List<SpeechModel> = lib.speechModels(ramMb.u64()).map { it.toApp() }
    override fun refreshSpeechManifest(baseUrl: String?): Long = lib.refreshSpeechManifest(baseUrl).toLong()

    override fun downloadSpeechModel(id: String, ramMb: Long, baseUrl: String?) {
        lib.downloadSpeechModel(id, ramMb.u64(), baseUrl)
    }

    override fun speechModelDownload(id: String): ModelDownload? = lib.speechModelDownload(id)?.toApp()
    override fun stopSpeechModelDownload(id: String) = lib.stopSpeechModelDownload(id)
    override fun deleteSpeechModel(id: String) = lib.deleteSpeechModel(id)
    override fun speechModelsDir(): String = lib.speechModelsDir()

    override fun speakerModels(): List<SpeakerModel> =
        lib.speakerModels().map {
            SpeakerModel(it.id, it.available, it.installed, it.downloadBytes.toLong(), it.version, it.newerVersion, it.license)
        }

    override fun downloadSpeakerModel(id: String, baseUrl: String?) = lib.downloadSpeakerModel(id, baseUrl)
    override fun deleteSpeakerModel(id: String) = lib.deleteSpeakerModel(id)
    override val speakerLabelsAvailable: Boolean get() = lib.speakerLabelsAvailable()

    override fun mathModels(): List<SpeakerModel> =
        lib.mathModels().map {
            SpeakerModel(it.id, it.available, it.installed, it.downloadBytes.toLong(), it.version, it.newerVersion, it.license)
        }

    override fun downloadMathModel(id: String, baseUrl: String?) = lib.downloadMathModel(id, baseUrl)
    override fun deleteMathModel(id: String) = lib.deleteMathModel(id)
    override fun startLiveTranscript(lang: String, rate: Int): String = lib.startLiveTranscript(lang, rate.toUInt())
    override fun pushLiveAudio(samples: FloatArray, rate: Int) = lib.pushLiveAudio(samples.asList(), rate.toUInt())
    override fun stepLiveTranscript(): LiveTranscript? = lib.stepLiveTranscript()?.toApp()
    override fun setLiveLowPower(low: Boolean) = lib.setLiveLowPower(low)
    override fun stopLiveTranscript(): LiveTranscript? = lib.stopLiveTranscript()?.toApp()

    private fun org.inkstead.core.LiveTranscript.toApp() = LiveTranscript(stable, tentative, heardMs.toLong(), paused)
}

private class NativeSpeechPage(private val page: InkPage) : SpeechPage {
    override fun transcriptRange(ids: List<String>, rec: String): LongRange? =
        page.transcriptRange(ids, rec)?.let { it.fromMs.toLong()..it.toMs.toLong() }
}
