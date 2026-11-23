// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// AUD-24 and AUD-25: asking about a selection and during a recording. Both
// are questions in a chat (AUD-17), so "Continue in Ask" carries on in the
// same chat. The card and the side panel are native (Phase 4).
//
// Privacy: the plan names the engine and every passage before anything is
// sent; an external engine needs the consent sheet (AUD-20). Nothing is
// stored unless the person saves the chat, puts the answer on the page, or
// asks during a recording (kept in the recording's `.vtt`).

enum AIAskSuggestion: CaseIterable {
    case explain, check, summarize

    /// The question sent; the answer follows the question's language.
    var question: String {
        switch self {
        case .explain: "Explain this."
        case .check: "Check this for mistakes, step by step."
        case .summarize: "Summarize this."
        }
    }
}

struct AITranscriptLine: Equatable {
    var startMs: UInt64
    var endMs: UInt64
    var text: String
}

struct AIRecordingQuestion: Equatable {
    var question: String
    var answer: String
    /// The moment the answer refers to.
    var atMs: UInt64?
}

protocol AIAskService: AnyObject {
    /// Blocking. `text` is the selection's recognized text and maths; `picture` (PNG or JPEG) goes
    /// only to an engine that reads pictures.
    func prepareAskSelection(
        chat: AIChatBackend, path: String, text: String, picture: Data?, question: String, key: String?
    ) throws -> AIPlanBackend
    /// Blocking. From the transcript so far and the note.
    func prepareAskRecording(
        chat: AIChatBackend, notePath: String, recording: String, lines: [AITranscriptLine], question: String,
        key: String?
    ) throws -> AIPlanBackend
    /// Blocking. From the live transcript the core keeps while recording.
    func prepareAskLive(chat: AIChatBackend, notePath: String, recording: String, question: String, key: String?) throws
        -> AIPlanBackend
    /// The moment the plan's last answer refers to.
    func answerTime(_ plan: AIPlanBackend) -> UInt64?
    func saveRecordingQuestions(transcriptPath: String, _ questions: [AIRecordingQuestion]) throws
    func recordingQuestions(transcriptPath: String) -> [AIRecordingQuestion]
}
