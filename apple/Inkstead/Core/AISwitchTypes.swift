// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// AUD-22: the AI features switch and one switch per feature, kept by the
// core in the synced settings (`ai.enabled`, `ai.feature.<name>`). Off by
// default; off means gone, so every entry point of a feature for which
// `shows` is false stays hidden. Recognition (handwriting, OCR,
// transcription, maths) is not behind these switches.
//
// Privacy: with AI on, models still run on this device unless the person
// picked an external engine and approved what is sent (AUD-20).

/// A feature behind the AI switch, in the order Settings lists them. The
/// raw values are the core's names.
enum AISwitch: String, CaseIterable, Identifiable, Hashable {
    case summaries
    case ask
    case noteViews
    case askSelection
    case askRecording
    /// "Listen as a conversation"; reading aloud works with AI off.
    case listen
    case generateCards
    /// Writing Tools in text (iPad and iPhone only, ORG-20).
    case writingTools

    var id: String { rawValue }
}

struct AIState: Equatable {
    /// The master switch, after the managed setting.
    var enabled = false
    /// A managed setting turned AI off: hide the switch too.
    var managedOff = false
    /// Each feature's own switch; shown only when `enabled`.
    var features: [AISwitch: Bool] = Dictionary(uniqueKeysWithValues: AISwitch.allCases.map { ($0, true) })
    /// "Waiting for a model" under the switches.
    var waitingForModel = false
    /// The quiet "Turn on AI features" card.
    var showCard = true

    func shows(_ feature: AISwitch) -> Bool {
        enabled && (features[feature] ?? true)
    }
}

extension AIFeature {
    /// The switch a feature needs; transcription is recognition and has none.
    var aiSwitch: AISwitch? {
        switch self {
        case .summarize: .summaries
        case .ask: .ask
        case .quiz: .generateCards
        case .transcribe: nil
        }
    }
}

/// The switches as a service; `AIService` has them.
protocol AISwitchService: AnyObject {
    var aiState: AIState { get }
    /// Off stops what this device is generating.
    func setAIEnabled(_ on: Bool) throws
    func setFeatureSwitch(_ feature: AISwitch, _ on: Bool) throws
    /// The managed setting (schools, companies): AI off here, switch hidden.
    func setManagedOff(_ off: Bool)
    func closeAICard() throws
    /// For "Also remove the downloaded models (2.1 GB)".
    var downloadedModelsBytes: UInt64 { get }
    func removeDownloadedModels() throws -> UInt32
}

extension Notification.Name {
    /// Posted on the main thread when the AI switches change on this device.
    static let aiStateChanged = Notification.Name("org.inkstead.aiStateChanged")
}

/// Writing Tools follow the switch (AUD-22 platform note, ORG-20): with AI
/// off, text views set `writingToolsBehavior = .none`. Text views read
/// `allowed` when they are made and listen for `.aiStateChanged`.
enum AIWritingTools {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var on = false

    static var allowed: Bool {
        lock.lock()
        defer { lock.unlock() }
        return on
    }

    /// Called with each new state; posts `.aiStateChanged` when it changes.
    static func update(_ state: AIState) {
        let new = state.shows(.writingTools)
        lock.lock()
        let changed = on != new
        on = new
        lock.unlock()
        guard changed else { return }
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .aiStateChanged, object: nil)
        }
    }
}

#if canImport(UIKit)
import UIKit

extension UITextView {
    /// Applies the Writing Tools switch to this view.
    func applyAIWritingTools() {
        writingToolsBehavior = AIWritingTools.allowed ? .default : .none
    }
}
#endif
