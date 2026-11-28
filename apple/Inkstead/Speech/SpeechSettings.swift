// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import SwiftUI

/// Strings of voice notes and transcription (M5), from
/// `Resources/Speech.xcstrings`, in the app's language. Keys are the English text.
enum SpeechL10n {
    static let table = "Speech"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    /// A key with `%@` or `%lld` placeholders, filled in the app's locale.
    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }

    /// "Transcription failed", with the reason when there is one. The core's
    /// reasons start with its own prefixes ("invalid argument: transcription:
    /// "), which mean nothing to the reader, so they are taken off.
    static func failed(_ reason: String) -> String {
        guard !reason.isEmpty else { return tr("Transcription failed") }
        var text = reason
        for prefix in ["invalid argument: ", "not found: ", "transcription: "] where text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count))
        }
        return format("Transcription failed: %@", text.prefix(1).uppercased() + text.dropFirst())
    }
}

extension Text {
    /// A speech string as a `Text`.
    init(speech key: String) {
        self.init(verbatim: SpeechL10n.tr(key))
    }
}

/// How the microphone button of the voice notes works (AUD-07).
enum VoiceRecordMode: String, CaseIterable, Identifiable {
    /// Hold to talk, slide to cancel, slide up to lock.
    case hold
    /// Tap to start, tap to stop.
    case tap

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hold: SpeechL10n.tr("Hold to talk")
        case .tap: SpeechL10n.tr("Tap to start and stop")
        }
    }
}

/// When recordings are transcribed (AUD-08).
enum TranscribeWhen: String, CaseIterable, Identifiable {
    /// Right after recording.
    case now
    /// Only while charging.
    case charging
    /// Only when asked.
    case manual

    var id: String { rawValue }

    var title: String {
        switch self {
        case .now: SpeechL10n.tr("Right after recording")
        case .charging: SpeechL10n.tr("While charging")
        case .manual: SpeechL10n.tr("Only when I ask")
        }
    }
}

/// The voice note and transcription settings, kept on this device
/// (AUD-07 to AUD-11).
@Observable
final class SpeechSettings {
    static let shared = SpeechSettings()

    /// The languages offered in the picker; Whisper knows more, and the
    /// core takes any code.
    static let languages: [String] = [
        "auto", "en", "nl", "ar", "de", "fr", "es", "it", "pt", "tr", "pl", "uk", "ru", "zh", "ja", "ko", "hi",
    ]

    static let pauses: [Int] = [1, 2, 3, 5]

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func bool(_ key: String, _ fallback: Bool) -> Bool {
            defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
        }
        func int(_ key: String, _ fallback: Int) -> Int {
            defaults.object(forKey: key) == nil ? fallback : defaults.integer(forKey: key)
        }
        recordMode = VoiceRecordMode(rawValue: defaults.string(forKey: "speech.recordMode") ?? "") ?? .hold
        when = TranscribeWhen(rawValue: defaults.string(forKey: "speech.when") ?? "") ?? .now
        language = defaults.string(forKey: "speech.language") ?? "auto"
        model = defaults.string(forKey: "speech.model") ?? ""
        translate = bool("speech.translate", false)
        vocabulary = bool("speech.vocabulary", true)
        speakers = bool("speech.speakers", false)
        liveTranscript = bool("speech.live", false)
        showsTimes = bool("speech.showsTimes", false)
        pauseSeconds = int("speech.pause", 2)
        wifiOnly = bool("speech.wifiOnly", true)
    }

    /// Settings › Audio and AI › Restore defaults (flow 8). The model that
    /// is chosen stays chosen: it is a download on this device.
    func restoreDefaults() {
        recordMode = .hold
        when = .now
        language = "auto"
        translate = false
        vocabulary = true
        speakers = false
        liveTranscript = false
        showsTimes = false
        pauseSeconds = 2
        wifiOnly = true
    }

    var recordMode: VoiceRecordMode { didSet { defaults.set(recordMode.rawValue, forKey: "speech.recordMode") } }
    var when: TranscribeWhen { didSet { defaults.set(when.rawValue, forKey: "speech.when") } }
    /// `auto` or a Whisper language code.
    var language: String { didSet { defaults.set(language, forKey: "speech.language") } }
    /// Model id; empty for the recommended one, `system` for Apple's recognizer.
    var model: String { didSet { defaults.set(model, forKey: "speech.model") } }
    var translate: Bool { didSet { defaults.set(translate, forKey: "speech.translate") } }
    var vocabulary: Bool { didSet { defaults.set(vocabulary, forKey: "speech.vocabulary") } }
    /// "Identify speakers" for new transcripts (AUD-10), with a speaker model.
    var speakers: Bool { didSet { defaults.set(speakers, forKey: "speech.speakers") } }
    /// Live transcript while recording a voice note (AUD-07); off by default for the battery.
    var liveTranscript: Bool { didSet { defaults.set(liveTranscript, forKey: "speech.live") } }
    /// Times in the margin of the transcript.
    var showsTimes: Bool { didSet { defaults.set(showsTimes, forKey: "speech.showsTimes") } }
    /// A pause this long starts a new paragraph.
    var pauseSeconds: Int { didSet { defaults.set(pauseSeconds, forKey: "speech.pause") } }
    /// Download models only on Wi-Fi.
    var wifiOnly: Bool { didSet { defaults.set(wifiOnly, forKey: "speech.wifiOnly") } }

    var pauseMs: UInt64 { UInt64(max(1, pauseSeconds)) * 1000 }

    /// This device's memory, for the model list.
    static var deviceRamMb: UInt64 { ProcessInfo.processInfo.physicalMemory / 1_048_576 }

    /// The options a new job gets.
    func jobOptions(again: Bool = false, speakersOnly: Bool = false) -> InkSpeechJobOptions {
        var options = InkSpeechJobOptions()
        options.lang = language
        options.model = model
        options.translate = translate
        options.vocabulary = vocabulary
        options.speakers = speakers || speakersOnly
        options.speakersOnly = speakersOnly
        options.again = again
        return options
    }

    /// "English", "Nederlands" in the app's language; "Detect per passage" for `auto` (flow 5 `speech-settings`).
    static func languageName(_ code: String) -> String {
        if code == "auto" || code.isEmpty { return SpeechL10n.tr("Detect per passage") }
        return AppSettings.shared.locale.localizedString(forLanguageCode: code) ?? code
    }
}
