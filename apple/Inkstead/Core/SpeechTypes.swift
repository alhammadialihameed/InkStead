// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// App-side types for the M5 speech API of the core (AUD-07 to AUD-11): voice
// notes, the transcription queue, transcripts and speech models. Like
// AudioTypes.swift they mirror the UniFFI records under their own names, so
// the app builds the same way with the real core and with the stub.
// CoreAdapter+Speech.swift converts; StubSpeech.swift fakes.
//
// Recordings are named by their library path: `Courses/Biology.ink/audio/
// r_….m4a` for a notebook recording, `Voice notes/audio/….m4a` for a voice
// note. Times are milliseconds within the recording.

struct InkVoiceConversation: Identifiable, Equatable, Hashable {
    /// Library path of the conversation's Markdown note.
    var path: String
    var title: String
    var messages: UInt32
    /// Newest message, Unix ms (0 when empty).
    var lastMs: Int64

    var id: String { path }
    var isInbox: Bool { path == "Voice notes/Inbox.md" }
}

enum InkVoiceMessageKind: String, Equatable, Hashable {
    case voice, text, photo
}

/// How a transcript stands, for the spinner and the notices.
enum InkTranscriptState: String, Equatable, Hashable {
    case notStarted, queued, running, waitingModel, paused, noSpeech, done, failed

    /// Still to come: show the spinner.
    var isPending: Bool { self == .queued || self == .running || self == .paused }
}

struct InkVoiceMessage: Identifiable, Equatable, Hashable {
    let id: String
    var kind: InkVoiceMessageKind
    /// Unix ms.
    var atMs: Int64
    /// The local time when it was made, "Oct 25, 2026, 09:14".
    var heading: String
    var audioPath: String?
    var photoPath: String?
    var durationMs: UInt64
    var lang: String
    var model: String
    /// The transcript, the typed text or the caption.
    var text: String
    var transcript: InkTranscriptState
    /// Audio transcribed so far.
    var doneMs: UInt64
    /// Why transcription failed, in English.
    var message: String

    var date: Date { Date(timeIntervalSince1970: Double(atMs) / 1000) }
}

struct InkVoiceNoteStart: Equatable {
    var id: String
    /// Write ADTS-AAC frames here, as for a notebook recording.
    var chunkPath: String
}

struct InkTranscriptWord: Equatable, Hashable {
    var text: String
    var atMs: UInt64
    /// 0 to 1.
    var conf: Float
    /// Under 0.5: shown with a dotted underline (AUD-08).
    var lowConfidence: Bool
}

struct InkTranscriptCue: Identifiable, Equatable, Hashable {
    var index: UInt32
    var startMs: UInt64
    var endMs: UInt64
    /// Speaker key (`S1`, ...), nil when speakers are not labelled.
    var speaker: String?
    var speakerName: String?
    var lang: String?
    /// The word times are spread evenly, not measured.
    var approximate: Bool
    /// Starts a paragraph (a pause or a change of speaker).
    var newParagraph: Bool
    var words: [InkTranscriptWord]

    var id: UInt32 { index }
    var text: String { words.map(\.text).joined(separator: " ") }
}

struct InkTranscriptSpeaker: Identifiable, Equatable, Hashable {
    var key: String
    var name: String
    var id: String { key }
}

struct InkTranscript: Equatable {
    var audioPath: String
    /// `local`, or `api:<connection>`.
    var engine: String
    var model: String
    var lang: String
    var created: String
    /// False while it is being made; `doneMs` tells how far.
    var complete: Bool
    var doneMs: UInt64
    var durationMs: UInt64
    var cues: [InkTranscriptCue]
    var speakers: [InkTranscriptSpeaker]
    /// Segments left out as likely repetition loops.
    var filtered: UInt32

    /// The plain text, paragraphs separated by blank lines.
    var text: String {
        var out = ""
        for cue in cues {
            if !out.isEmpty { out += cue.newParagraph ? "\n\n" : " " }
            out += cue.text
        }
        return out
    }

    /// The cue and word spoken at `ms`: the last word that started at or
    /// before it.
    func position(at ms: UInt64) -> (cue: Int, word: Int)? {
        guard let cue = cues.lastIndex(where: { $0.startMs <= ms }) else { return nil }
        let words = cues[cue].words
        guard !words.isEmpty else { return (cue, 0) }
        let word = words.lastIndex(where: { $0.atMs <= ms }) ?? 0
        return (cue, word)
    }

    /// Words whose start lies in `from...to`, as (cue, word).
    func words(from: UInt64, to: UInt64) -> Set<InkWordRef> {
        var out = Set<InkWordRef>()
        for (c, cue) in cues.enumerated() where cue.endMs >= from && cue.startMs <= to {
            for (w, word) in cue.words.enumerated() where word.atMs >= from && word.atMs <= to {
                out.insert(InkWordRef(cue: c, word: w))
            }
        }
        return out
    }
}

/// A word in a transcript.
struct InkWordRef: Hashable {
    var cue: Int
    var word: Int
}

struct InkTranscriptMatch: Equatable, Hashable {
    var cue: UInt32
    var word: UInt32
    /// Words matched.
    var len: UInt32
    var atMs: UInt64
}

enum InkTranscriptFormat: String, CaseIterable, Identifiable {
    case markdown, text, webVtt, srt

    var id: String { rawValue }

    var fileExtension: String {
        switch self {
        case .markdown: "md"
        case .text: "txt"
        case .webVtt: "vtt"
        case .srt: "srt"
        }
    }
}

enum InkSpeechJobState: String, Equatable, Hashable {
    case queued, waitingModel, running, paused, done, noSpeech, failed

    var transcriptState: InkTranscriptState {
        switch self {
        case .queued: .queued
        case .waitingModel: .waitingModel
        case .running: .running
        case .paused: .paused
        case .done: .done
        case .noSpeech: .noSpeech
        case .failed: .failed
        }
    }
}

/// What to transcribe with (AUD-08 settings).
struct InkSpeechJobOptions: Equatable, Hashable {
    /// `auto` or a Whisper language code.
    var lang = "auto"
    /// Model id; empty for the default (`small-q5_1`), `system` for the
    /// platform's own recognizer.
    var model = ""
    var translate = false
    /// "Use vocabulary from the note".
    var vocabulary = true
    /// "Identify speakers".
    var speakers = false
    /// 0 for automatic.
    var speakerCount: UInt32 = 0
    /// 0 for automatic.
    var threads: UInt32 = 0
    /// Only label the speakers of the transcript there is.
    var speakersOnly = false
    /// "Transcribe again": replaces a finished transcript.
    var again = false
}

struct InkSpeechJob: Identifiable, Equatable, Hashable {
    let id: String
    var audioPath: String
    var state: InkSpeechJobState
    var doneMs: UInt64
    var durationMs: UInt64
    var message: String
    var user: Bool
    var options: InkSpeechJobOptions
}

struct InkSpeechJobInput: Equatable {
    /// The recording to decode.
    var audioFile: String
    /// 16 kHz mono signed 16-bit little-endian PCM, no header.
    var pcmFile: String
    var fromMs: UInt64
    var sampleRate: UInt32
}

enum InkSpeechModelTier: String, Equatable, Hashable {
    case veryFast, fast, standard, accurate, veryAccurate, english
}

struct InkSpeechModel: Identifiable, Equatable, Hashable {
    let id: String
    var tier: InkSpeechModelTier
    var file: String
    /// Approximate download size and memory use.
    var sizeMb: UInt32
    var ramMb: UInt32
    var englishOnly: Bool
    var recommended: Bool
    /// The device has enough memory for it.
    var fits: Bool
    /// In the verified model list, so it can be downloaded.
    var available: Bool
    var installed: Bool
    var downloadBytes: UInt64
    var version: String?
    var newerVersion: String?
    var lastUsedMs: Int64
    /// Unused for 90 days: suggest deleting it.
    var unused: Bool
    var license: String
}

enum InkModelDownloadState: String, Equatable {
    case downloading, verifying, done, stopped, failed
}

struct InkModelDownload: Equatable {
    var id: String
    var bytes: UInt64
    var total: UInt64
    var state: InkModelDownloadState
    var message: String
}

// MARK: - Engines

/// What the app's own speech engine is asked (the system recognizer).
struct InkSpeechRequest: Equatable {
    /// A Whisper language code, nil to detect it.
    var lang: String?
    var prompt: String
    var translate: Bool
    var threads: UInt32
    /// Empty for the system recognizer.
    var modelPath: String
}

/// A piece of text: a whole word, or part of one. A piece that starts with a
/// space begins a new word.
struct InkSpeechPiece: Equatable {
    var text: String
    var fromMs: UInt64
    var toMs: UInt64
    var p: Float
}

struct InkSpeechSegment: Equatable {
    var fromMs: UInt64
    var toMs: UInt64
    var lang: String
    var pieces: [InkSpeechPiece]
    var avgLogprob: Float = 0
    var noSpeech: Float = 0
    var approximate = false
}

/// A speech engine the app brings to the core. Called off the main thread
/// with one piece of at most 30 seconds, 16 kHz mono, -1 to 1.
protocol InkSpeechEngine: AnyObject, Sendable {
    var engineID: String { get }
    func transcribe(samples: [Float], request: InkSpeechRequest) throws -> [InkSpeechSegment]
}

// MARK: - Backends

/// The M5 speech calls on a library. CoreLibraryBackend and StubLibraryBackend conform.
protocol SpeechLibraryBackend: AnyObject {
    // Voice notes (AUD-07).
    func voiceInbox() throws -> String
    func voiceConversations() throws -> [InkVoiceConversation]
    func createVoiceConversation(title: String) throws -> InkVoiceConversation
    func voiceMessages(conversation: String) throws -> [InkVoiceMessage]
    func startVoiceNote(conversation: String) throws -> InkVoiceNoteStart
    /// Close the chunk file first. Nil for a note under half a second.
    func finishVoiceNote() throws -> InkVoiceMessage?
    func cancelVoiceNote() throws
    func voiceNoteRecording() -> Bool
    /// The audio file of a voice note or recording, when it is on this device.
    func audioFileURL(for audioPath: String) -> URL?
    func repairVoiceNotes() throws -> [InkVoiceMessage]
    func addVoiceText(conversation: String, text: String) throws -> InkVoiceMessage
    func addVoicePhoto(conversation: String, sourcePath: String, caption: String) throws -> InkVoiceMessage
    func editVoiceMessage(conversation: String, id: String, text: String) throws -> InkVoiceMessage
    func deleteVoiceMessage(conversation: String, id: String) throws
    /// "Move to note": to the end of `notePath`, or of a new note named `newTitle`.
    func moveVoiceMessage(conversation: String, id: String, notePath: String?, newTitle: String) throws -> String

    // Transcripts (AUD-08, AUD-10, AUD-11).
    func transcript(audioPath: String, pauseMs: UInt64) throws -> InkTranscript?
    func editTranscriptCue(audioPath: String, cue: UInt32, text: String, pauseMs: UInt64) throws -> InkTranscript
    func renameTranscriptSpeaker(audioPath: String, key: String, name: String, pauseMs: UInt64) throws -> InkTranscript
    func assignTranscriptSpeaker(audioPath: String, cue: UInt32, key: String, pauseMs: UInt64) throws -> InkTranscript
    func searchTranscript(audioPath: String, query: String) throws -> [InkTranscriptMatch]
    func exportTranscript(audioPath: String, format: InkTranscriptFormat, pauseMs: UInt64) throws -> String

    // The queue (AUD-08).
    func queueTranscription(audioPath: String, options: InkSpeechJobOptions, user: Bool) throws -> InkSpeechJob
    func speechJobs() -> [InkSpeechJob]
    func speechJob(for audioPath: String) -> InkSpeechJob?
    func nextSpeechJob() -> InkSpeechJob?
    func speechJobInput(id: String) throws -> InkSpeechJobInput
    /// Blocking; off the main thread. Nil `engine`: the core's own whisper.cpp.
    func runSpeechJob(id: String, engine: InkSpeechEngine?) throws -> InkSpeechJob
    func pauseSpeechJobs()
    func resumeSpeechJobs()
    func cancelSpeechJob(id: String)
    /// whisper.cpp is part of this build.
    var speechEngineBuiltIn: Bool { get }

    // Models (AUD-09).
    func speechModels(ramMb: UInt64) -> [InkSpeechModel]
    /// Blocking.
    func refreshSpeechManifest(baseURL: String?) throws -> UInt64
    /// Blocking; poll `speechModelDownload` from another thread.
    func downloadSpeechModel(id: String, ramMb: UInt64, baseURL: String?) throws
    func speechModelDownload(id: String) -> InkModelDownload?
    func stopSpeechModelDownload(id: String)
    func deleteSpeechModel(id: String) throws
    func speechModelsDir() throws -> String

    // Speaker labels (AUD-10). Downloads report through `speechModelDownload`.
    func speakerModels() -> [InkSpeakerModel]
    /// Blocking.
    func downloadSpeakerModel(id: String, baseURL: String?) throws
    func deleteSpeakerModel(id: String) throws
    var speakerLabelsAvailable: Bool { get }

    // The on-device math model (AUD-18), kind "math" in the same list.
    // Downloads report through `speechModelDownload`.
    func mathModels() -> [InkSpeakerModel]
    /// Blocking.
    func downloadMathModel(id: String, baseURL: String?) throws
    func deleteMathModel(id: String) throws

    // Live transcript while recording (AUD-08 step 8). Returns the model used.
    func startLiveTranscript(lang: String, rate: UInt32) throws -> String
    /// Only buffers; fine from the audio thread.
    func pushLiveAudio(_ samples: [Float], rate: UInt32)
    /// Blocking; about once a second off the main thread. The text when it changed.
    func stepLiveTranscript() throws -> InkLiveTranscript?
    func setLiveLowPower(_ low: Bool)
    @discardableResult func stopLiveTranscript() -> InkLiveTranscript?
}

/// A speaker model (AUD-10) from the signed model list.
struct InkSpeakerModel: Identifiable, Equatable, Hashable {
    let id: String
    /// In the verified model list, so it can be downloaded.
    var available: Bool
    var installed: Bool
    var downloadBytes: UInt64
    var version: String?
    var newerVersion: String?
    var license: String
}

/// The live transcript while recording a voice note (AUD-08 step 8).
struct InkLiveTranscript: Equatable {
    /// Text that no longer changes.
    var stable: String
    /// Text that may still change; shown lighter.
    var tentative: String
    var heardMs: UInt64
    /// Paused for low battery.
    var paused: Bool
}

/// The M5 speech call on a page.
protocol SpeechPageBackend: AnyObject {
    /// When the items `ids` were written in recording `rec`.
    func transcriptRange(ids: [String], rec: String) -> (fromMs: UInt64, toMs: UInt64)?
}
