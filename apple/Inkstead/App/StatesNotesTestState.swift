// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// A state of flows 3 to 5 (docs/release/states.md) that a UI test can't reach on a simulator, forced with
/// `-test.state <name>` (StatesNotesUITests). Each one goes through the app's own path for that state: only the
/// cause is made up (a file that stays opening, a call that takes the microphone, an engine that can't be reached).
/// Debug builds only: in a release build `current` is always nil.
enum SNTestState: String {
    /// A PDF that stays opening (flow 4 `pdf-loading`).
    case pdfOpening
    /// An ePub protected with DRM (flow 4 `epub-error`).
    case epubDRM
    /// An ePub without a table of contents (flow 4, the ePub's contents).
    case epubNoContents
    /// Microphone access is off (flow 5 `rec-mic-off`).
    case micOff
    /// A call takes the microphone as soon as a recording starts (flow 5 `rec-interrupted`).
    case recordingInterrupted
    /// A recording in which the transcriber found no speech (flow 5 `transcript-error`).
    case transcriptNoSpeech
    /// A summary that stays at its second part, with AI on and no engine needed (flow 5 `summarize-loading`).
    case aiWorking
    /// An engine that can't be reached (flow 5 `ask-error`).
    case aiUnreachable

    static let current: SNTestState? = {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-test.state"), index + 1 < arguments.count else { return nil }
        return SNTestState(rawValue: arguments[index + 1])
        #else
        return nil
        #endif
    }()

    static func isOn(_ state: SNTestState) -> Bool { current == state }

    /// One of the two AI states: Summarize shows without an engine, and its sheet starts at once.
    static var forcesAI: Bool { isOn(.aiWorking) || isOn(.aiUnreachable) }
}
