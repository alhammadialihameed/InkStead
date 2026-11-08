// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the M5 speech API of the UniFFI module `InksteadCore` to the
// protocols in SpeechTypes.swift. Compiled only when the core is linked.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

// MARK: - Conversions

extension InkVoiceConversation {
    init(_ c: VoiceConversation) {
        self.init(path: c.path, title: c.title, messages: c.messages, lastMs: c.lastMs)
    }
}

extension InkTranscriptState {
    init(_ s: TranscriptState) {
        switch s {
        case .notStarted: self = .notStarted
        case .queued: self = .queued
        case .running: self = .running
        case .waitingModel: self = .waitingModel
        case .paused: self = .paused
        case .noSpeech: self = .noSpeech
        case .done: self = .done
        case .failed: self = .failed
        }
    }
}

extension InkVoiceMessage {
    init(_ m: VoiceMessage) {
        let kind: InkVoiceMessageKind
        switch m.kind {
        case .voice: kind = .voice
        case .text: kind = .text
        case .photo: kind = .photo
        }
        self.init(
            id: m.id, kind: kind, atMs: m.atMs, heading: m.heading, audioPath: m.audioPath, photoPath: m.photoPath,
            durationMs: m.durationMs, lang: m.lang, model: m.model, text: m.text,
            transcript: InkTranscriptState(m.transcript), doneMs: m.doneMs, message: m.message
        )
    }
}

extension InkTranscript {
    init(_ t: TranscriptInfo) {
        self.init(
            audioPath: t.audioPath, engine: t.engine, model: t.model, lang: t.lang, created: t.created,
            complete: t.complete, doneMs: t.doneMs, durationMs: t.durationMs,
            cues: t.cues.map { c in
                InkTranscriptCue(
                    index: c.index, startMs: c.startMs, endMs: c.endMs, speaker: c.speaker, speakerName: c.speakerName,
                    lang: c.lang, approximate: c.approximate, newParagraph: c.newParagraph,
                    words: c.words.map {
                        InkTranscriptWord(text: $0.text, atMs: $0.atMs, conf: $0.conf, lowConfidence: $0.lowConfidence)
                    }
                )
            },
            speakers: t.speakers.map { InkTranscriptSpeaker(key: $0.key, name: $0.name) },
            filtered: t.filtered
        )
    }
}

extension InkTranscriptFormat {
    var core: TranscriptFormat {
        switch self {
        case .markdown: .markdown
        case .text: .text
        case .webVtt: .webVtt
        case .srt: .srt
        }
    }
}

extension InkSpeechJobOptions {
    init(_ o: SpeechJobOptions) {
        self.init(
            lang: o.lang, model: o.model, translate: o.translate, vocabulary: o.vocabulary, speakers: o.speakers,
            speakerCount: o.speakerCount, threads: o.threads, speakersOnly: o.speakersOnly, again: o.again
        )
    }

    var core: SpeechJobOptions {
        SpeechJobOptions(
            lang: lang, model: model, translate: translate, vocabulary: vocabulary, speakers: speakers,
            speakerCount: speakerCount, threads: threads, speakersOnly: speakersOnly, again: again
        )
    }
}

extension InkSpeechJob {
    init(_ j: SpeechJob) {
        let state: InkSpeechJobState
        switch j.state {
        case .queued: state = .queued
        case .waitingModel: state = .waitingModel
        case .running: state = .running
        case .paused: state = .paused
        case .done: state = .done
        case .noSpeech: state = .noSpeech
        case .failed: state = .failed
        }
        self.init(
            id: j.id, audioPath: j.audioPath, state: state, doneMs: j.doneMs, durationMs: j.durationMs,
            message: j.message, user: j.user, options: InkSpeechJobOptions(j.options)
        )
    }
}

extension InkSpeechModel {
    init(_ m: SpeechModel) {
        let tier: InkSpeechModelTier
        switch m.tier {
        case .veryFast: tier = .veryFast
        case .fast: tier = .fast
        case .standard: tier = .standard
        case .accurate: tier = .accurate
        case .veryAccurate: tier = .veryAccurate
        case .english: tier = .english
        }
        self.init(
            id: m.id, tier: tier, file: m.file, sizeMb: m.sizeMb, ramMb: m.ramMb, englishOnly: m.englishOnly,
            recommended: m.recommended, fits: m.fits, available: m.available, installed: m.installed,
            downloadBytes: m.downloadBytes, version: m.version, newerVersion: m.newerVersion,
            lastUsedMs: m.lastUsedMs, unused: m.unused, license: m.license
        )
    }
}

extension InkModelDownload {
    init(_ d: ModelDownload) {
        let state: InkModelDownloadState
        switch d.state {
        case .downloading: state = .downloading
        case .verifying: state = .verifying
        case .done: state = .done
        case .stopped: state = .stopped
        case .failed: state = .failed
        }
        self.init(id: d.id, bytes: d.bytes, total: d.total, state: state, message: d.message)
    }
}

// MARK: - Engine

/// Hands an app engine (the system recognizer) to the core.
final class CoreSpeechEngine: SpeechEngineAdapter, @unchecked Sendable {
    private let engine: InkSpeechEngine

    init(_ engine: InkSpeechEngine) {
        self.engine = engine
    }

    func engineId() -> String {
        engine.engineID
    }

    func transcribe(samples: [Float], request: SpeechEngineRequest) -> SpeechEngineOutput {
        let r = InkSpeechRequest(
            lang: request.lang, prompt: request.prompt, translate: request.translate, threads: request.threads,
            modelPath: request.modelPath
        )
        do {
            let segments = try engine.transcribe(samples: samples, request: r)
            return SpeechEngineOutput(
                segments: segments.map { s in
                    SpeechEngineSegment(
                        fromMs: s.fromMs, toMs: s.toMs, lang: s.lang,
                        pieces: s.pieces.map { SpeechEnginePiece(text: $0.text, fromMs: $0.fromMs, toMs: $0.toMs, p: $0.p) },
                        avgLogprob: s.avgLogprob, noSpeech: s.noSpeech, approximate: s.approximate
                    )
                },
                error: nil
            )
        } catch {
            return SpeechEngineOutput(segments: [], error: error.userMessage)
        }
    }
}

// MARK: - Library

extension CoreLibraryBackend: SpeechLibraryBackend {
    func voiceInbox() throws -> String {
        try library.voiceInbox()
    }

    func voiceConversations() throws -> [InkVoiceConversation] {
        try library.voiceConversations().map(InkVoiceConversation.init)
    }

    func createVoiceConversation(title: String) throws -> InkVoiceConversation {
        try InkVoiceConversation(library.createVoiceConversation(title: title))
    }

    func voiceMessages(conversation: String) throws -> [InkVoiceMessage] {
        try library.voiceMessages(conversation: conversation).map(InkVoiceMessage.init)
    }

    func startVoiceNote(conversation: String) throws -> InkVoiceNoteStart {
        let s = try library.startVoiceNote(conversation: conversation)
        return InkVoiceNoteStart(id: s.id, chunkPath: s.chunkPath)
    }

    func finishVoiceNote() throws -> InkVoiceMessage? {
        try library.finishVoiceNote().map(InkVoiceMessage.init)
    }

    func cancelVoiceNote() throws {
        try library.cancelVoiceNote()
    }

    func voiceNoteRecording() -> Bool {
        library.voiceNoteRecording()
    }

    func audioFileURL(for audioPath: String) -> URL? {
        fileURL(for: audioPath)
    }

    func repairVoiceNotes() throws -> [InkVoiceMessage] {
        try library.repairVoiceNotes().map(InkVoiceMessage.init)
    }

    func addVoiceText(conversation: String, text: String) throws -> InkVoiceMessage {
        try InkVoiceMessage(library.addVoiceText(conversation: conversation, text: text))
    }

    func addVoicePhoto(conversation: String, sourcePath: String, caption: String) throws -> InkVoiceMessage {
        try InkVoiceMessage(library.addVoicePhoto(conversation: conversation, sourcePath: sourcePath, caption: caption))
    }

    func editVoiceMessage(conversation: String, id: String, text: String) throws -> InkVoiceMessage {
        try InkVoiceMessage(library.editVoiceMessage(conversation: conversation, id: id, text: text))
    }

    func deleteVoiceMessage(conversation: String, id: String) throws {
        try library.deleteVoiceMessage(conversation: conversation, id: id)
    }

    func moveVoiceMessage(conversation: String, id: String, notePath: String?, newTitle: String) throws -> String {
        try library.moveVoiceMessage(conversation: conversation, id: id, notePath: notePath, newTitle: newTitle)
    }

    func transcript(audioPath: String, pauseMs: UInt64) throws -> InkTranscript? {
        try library.transcript(audioPath: audioPath, pauseMs: pauseMs).map(InkTranscript.init)
    }

    func editTranscriptCue(audioPath: String, cue: UInt32, text: String, pauseMs: UInt64) throws -> InkTranscript {
        try InkTranscript(library.editTranscriptCue(audioPath: audioPath, cue: cue, text: text, pauseMs: pauseMs))
    }

    func renameTranscriptSpeaker(audioPath: String, key: String, name: String, pauseMs: UInt64) throws -> InkTranscript {
        try InkTranscript(library.renameTranscriptSpeaker(audioPath: audioPath, key: key, name: name, pauseMs: pauseMs))
    }

    func assignTranscriptSpeaker(audioPath: String, cue: UInt32, key: String, pauseMs: UInt64) throws -> InkTranscript {
        try InkTranscript(library.assignTranscriptSpeaker(audioPath: audioPath, cue: cue, key: key, pauseMs: pauseMs))
    }

    func searchTranscript(audioPath: String, query: String) throws -> [InkTranscriptMatch] {
        try library.searchTranscript(audioPath: audioPath, query: query).map {
            InkTranscriptMatch(cue: $0.cue, word: $0.word, len: $0.len, atMs: $0.atMs)
        }
    }

    func exportTranscript(audioPath: String, format: InkTranscriptFormat, pauseMs: UInt64) throws -> String {
        try library.exportTranscript(audioPath: audioPath, format: format.core, pauseMs: pauseMs)
    }

    func queueTranscription(audioPath: String, options: InkSpeechJobOptions, user: Bool) throws -> InkSpeechJob {
        try InkSpeechJob(library.queueTranscription(audioPath: audioPath, options: options.core, user: user))
    }

    func speechJobs() -> [InkSpeechJob] {
        library.speechJobs().map(InkSpeechJob.init)
    }

    func speechJob(for audioPath: String) -> InkSpeechJob? {
        library.speechJobFor(audioPath: audioPath).map(InkSpeechJob.init)
    }

    func nextSpeechJob() -> InkSpeechJob? {
        library.nextSpeechJob().map(InkSpeechJob.init)
    }

    func speechJobInput(id: String) throws -> InkSpeechJobInput {
        let i = try library.speechJobInput(id: id)
        return InkSpeechJobInput(audioFile: i.audioFile, pcmFile: i.pcmFile, fromMs: i.fromMs, sampleRate: i.sampleRate)
    }

    func runSpeechJob(id: String, engine: InkSpeechEngine?) throws -> InkSpeechJob {
        try InkSpeechJob(library.runSpeechJob(id: id, engine: engine.map { CoreSpeechEngine($0) }, diarizer: nil))
    }

    func pauseSpeechJobs() {
        library.pauseSpeechJobs()
    }

    func resumeSpeechJobs() {
        library.resumeSpeechJobs()
    }

    func cancelSpeechJob(id: String) {
        library.cancelSpeechJob(id: id)
    }

    var speechEngineBuiltIn: Bool {
        InksteadCore.speechEngineBuiltIn()
    }

    func speechModels(ramMb: UInt64) -> [InkSpeechModel] {
        library.speechModels(ramMb: ramMb).map(InkSpeechModel.init)
    }

    func refreshSpeechManifest(baseURL: String?) throws -> UInt64 {
        try library.refreshSpeechManifest(baseUrl: baseURL)
    }

    func downloadSpeechModel(id: String, ramMb: UInt64, baseURL: String?) throws {
        _ = try library.downloadSpeechModel(id: id, ramMb: ramMb, baseUrl: baseURL)
    }

    func speechModelDownload(id: String) -> InkModelDownload? {
        library.speechModelDownload(id: id).map(InkModelDownload.init)
    }

    func stopSpeechModelDownload(id: String) {
        library.stopSpeechModelDownload(id: id)
    }

    func deleteSpeechModel(id: String) throws {
        try library.deleteSpeechModel(id: id)
    }

    func speechModelsDir() throws -> String {
        try library.speechModelsDir()
    }

    func speakerModels() -> [InkSpeakerModel] {
        library.speakerModels().map {
            InkSpeakerModel(
                id: $0.id, available: $0.available, installed: $0.installed, downloadBytes: $0.downloadBytes,
                version: $0.version, newerVersion: $0.newerVersion, license: $0.license
            )
        }
    }

    func downloadSpeakerModel(id: String, baseURL: String?) throws {
        try library.downloadSpeakerModel(id: id, baseUrl: baseURL)
    }

    func deleteSpeakerModel(id: String) throws {
        try library.deleteSpeakerModel(id: id)
    }

    var speakerLabelsAvailable: Bool {
        library.speakerLabelsAvailable()
    }

    func mathModels() -> [InkSpeakerModel] {
        library.mathModels().map {
            InkSpeakerModel(
                id: $0.id, available: $0.available, installed: $0.installed, downloadBytes: $0.downloadBytes,
                version: $0.version, newerVersion: $0.newerVersion, license: $0.license
            )
        }
    }

    func downloadMathModel(id: String, baseURL: String?) throws {
        try library.downloadMathModel(id: id, baseUrl: baseURL)
    }

    func deleteMathModel(id: String) throws {
        try library.deleteMathModel(id: id)
    }

    func startLiveTranscript(lang: String, rate: UInt32) throws -> String {
        try library.startLiveTranscript(lang: lang, rate: rate)
    }

    func pushLiveAudio(_ samples: [Float], rate: UInt32) {
        library.pushLiveAudio(samples: samples, rate: rate)
    }

    func stepLiveTranscript() throws -> InkLiveTranscript? {
        try library.stepLiveTranscript().map(InkLiveTranscript.init)
    }

    func setLiveLowPower(_ low: Bool) {
        library.setLiveLowPower(low: low)
    }

    @discardableResult func stopLiveTranscript() -> InkLiveTranscript? {
        library.stopLiveTranscript().map(InkLiveTranscript.init)
    }
}

extension InkLiveTranscript {
    init(_ t: LiveTranscript) {
        self.init(stable: t.stable, tentative: t.tentative, heardMs: t.heardMs, paused: t.paused)
    }
}

// MARK: - Page

extension CorePageBackend: SpeechPageBackend {
    func transcriptRange(ids: [String], rec: String) -> (fromMs: UInt64, toMs: UInt64)? {
        page.transcriptRange(ids: ids, rec: rec).map { ($0.fromMs, $0.toMs) }
    }
}
#endif
