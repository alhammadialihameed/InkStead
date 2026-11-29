// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import SwiftUI

/// Strings of the audio features (M5), from `Resources/Audio.xcstrings`, in
/// the app's language. Keys are the English text.
enum AudioL10n {
    static let table = "Audio"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    /// A key with `%@` or `%lld` placeholders, filled in the app's locale.
    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

extension Text {
    /// An audio string as a `Text`.
    init(audio key: String) {
        self.init(verbatim: AudioL10n.tr(key))
    }
}

/// Recording quality (AUD-01): always mono, 48 kHz.
enum AudioQuality: String, CaseIterable, Identifiable {
    case speech, standard, high

    var id: String { rawValue }

    var bitrate: UInt32 {
        switch self {
        case .speech: 48_000
        case .standard: 64_000
        case .high: 128_000
        }
    }

    var title: String {
        switch self {
        case .speech: AudioL10n.tr("Speech (48 kbps)")
        case .standard: AudioL10n.tr("Standard (64 kbps)")
        case .high: AudioL10n.tr("High (128 kbps)")
        }
    }

    var shortTitle: String {
        switch self {
        case .speech: AudioL10n.tr("Speech quality")
        case .standard: AudioL10n.tr("Standard quality")
        case .high: AudioL10n.tr("High quality")
        }
    }

    /// The segment in Settings › Audio and AI (flow 8): Standard, High.
    var segmentTitle: String {
        switch self {
        case .speech: AudioL10n.tr("Speech")
        case .standard: AudioL10n.tr("Standard")
        case .high: AudioL10n.tr("High")
        }
    }
}

/// What happens after a recording stops (AUD-01): the transcription queue
/// of AUD-08 takes it, offers it or leaves it.
enum AfterStopChoice: String, CaseIterable, Identifiable {
    case ask, always, never

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ask: AudioL10n.tr("Ask to transcribe")
        case .always: AudioL10n.tr("Always transcribe")
        case .never: AudioL10n.tr("Never transcribe")
        }
    }

    /// The segment under "After a recording" in Settings › Speech (flow 5 `speech-settings`).
    var shortTitle: String {
        switch self {
        case .ask: AudioL10n.tr("Ask")
        case .always: AudioL10n.tr("Always")
        case .never: AudioL10n.tr("Never")
        }
    }
}

/// What a recording does when a call or another app paused it (AUD-04,
/// Settings › Audio and AI › Resume after a call).
enum ResumeChoice: String, CaseIterable, Identifiable {
    case ask, always, never

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ask: AudioL10n.tr("Ask")
        case .always: AudioL10n.tr("Always")
        case .never: AudioL10n.tr("Never")
        }
    }
}

/// The recording and playback settings, kept on this device (AUD-01 to
/// AUD-05). Speed and skip step are synced in the spec; they stay on the
/// device until the synced settings document carries them.
@Observable
final class AudioSettings {
    static let shared = AudioSettings()

    /// The playback speeds every platform supports (AUD-05).
    static let speeds: [Float] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 3]
    static let leadIns: [Int] = [0, 1, 2, 3, 5, 10]
    static let skipSteps: [Int] = [5, 10, 15, 30]
    /// The quality and skip steps Settings offers as segments (flow 8, `set-audio`).
    static let qualityChoices: [AudioQuality] = [.standard, .high]
    static let skipChoices: [Int] = [10, 15, 30]

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func bool(_ key: String, _ fallback: Bool) -> Bool {
            defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
        }
        func int(_ key: String, _ fallback: Int) -> Int {
            defaults.object(forKey: key) == nil ? fallback : defaults.integer(forKey: key)
        }
        // Speech quality left Settings (flow 8 offers Standard and High); it records as Standard.
        let storedQuality = AudioQuality(rawValue: defaults.string(forKey: "audio.quality") ?? "") ?? .standard
        quality = storedQuality == .speech ? .standard : storedQuality
        afterStop = AfterStopChoice(rawValue: defaults.string(forKey: "audio.afterStop") ?? "") ?? .ask
        showsNotice = bool("audio.notice", true)
        noticeShown = bool("audio.noticeShown", false)
        // Resume after a call was a switch (on: resume by itself); off stays Never.
        if let raw = defaults.string(forKey: "audio.resumeAfterCall"), let choice = ResumeChoice(rawValue: raw) {
            resumeAfterCall = choice
        } else {
            resumeAfterCall = defaults.object(forKey: "audio.autoResume") != nil && !defaults.bool(forKey: "audio.autoResume") ? .never : .ask
        }
        longRecordings = bool("audio.longRecordings", true)
        askAfterHours = int("audio.askAfterHours", 4)
        leadInSeconds = int("audio.leadIn", 2)
        let speed = defaults.object(forKey: "audio.defaultSpeed") == nil ? 1 : defaults.float(forKey: "audio.defaultSpeed")
        defaultSpeed = Self.speeds.contains(speed) ? speed : 1
        skipSeconds = int("audio.skipStep", 15)
        keepPlaying = bool("audio.keepPlaying", true)
        skipSilence = bool("audio.skipSilence", false)
    }

    /// Settings › Audio and AI › Restore defaults (flow 8). Whether the
    /// recording notice was seen stays.
    func restoreDefaults() {
        quality = .standard
        afterStop = .ask
        showsNotice = true
        resumeAfterCall = .ask
        longRecordings = true
        askAfterHours = 4
        leadInSeconds = 2
        defaultSpeed = 1
        skipSeconds = 15
        keepPlaying = true
        skipSilence = false
    }

    var quality: AudioQuality { didSet { defaults.set(quality.rawValue, forKey: "audio.quality") } }
    var afterStop: AfterStopChoice { didSet { defaults.set(afterStop.rawValue, forKey: "audio.afterStop") } }
    /// "Let others know you are recording", once per install.
    var showsNotice: Bool { didSet { defaults.set(showsNotice, forKey: "audio.notice") } }
    var noticeShown: Bool { didSet { defaults.set(noticeShown, forKey: "audio.noticeShown") } }
    /// After a call or another app took the microphone (AUD-04): ask, resume by itself, or stay paused.
    var resumeAfterCall: ResumeChoice { didSet { defaults.set(resumeAfterCall.rawValue, forKey: "audio.resumeAfterCall") } }
    /// Recording goes on in the background and with the screen off, up to 8 hours (AUD-04); off,
    /// it pauses when Inkstead leaves the screen.
    var longRecordings: Bool { didSet { defaults.set(longRecordings, forKey: "audio.longRecordings") } }
    /// 2 or 4; 0 for never (AUD-04).
    var askAfterHours: Int { didSet { defaults.set(askAfterHours, forKey: "audio.askAfterHours") } }
    var leadInSeconds: Int { didSet { defaults.set(leadInSeconds, forKey: "audio.leadIn") } }
    var defaultSpeed: Float { didSet { defaults.set(defaultSpeed, forKey: "audio.defaultSpeed") } }
    var skipSeconds: Int { didSet { defaults.set(skipSeconds, forKey: "audio.skipStep") } }
    var keepPlaying: Bool { didSet { defaults.set(keepPlaying, forKey: "audio.keepPlaying") } }
    /// "Skip silence" in the player's options (flow 5): playback jumps over quiet stretches.
    var skipSilence: Bool { didSet { defaults.set(skipSilence, forKey: "audio.skipSilence") } }

    /// Recordings stop on their own after 8 hours (AUD-04).
    static let maximumMs: UInt64 = 8 * 3_600_000

    var leadInMs: UInt64 { UInt64(max(0, leadInSeconds)) * 1000 }
    var skipMs: UInt64 { UInt64(max(1, skipSeconds)) * 1000 }

    /// The speed after `speed` when the speed button is tapped.
    static func nextSpeed(after speed: Float) -> Float {
        guard let index = speeds.firstIndex(of: speed) else { return 1 }
        return speeds[(index + 1) % speeds.count]
    }

    /// `1×`, `1.25×` in the app's locale.
    static func speedLabel(_ speed: Float) -> String {
        let formatter = NumberFormatter()
        formatter.locale = AppSettings.shared.locale
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return (formatter.string(from: NSNumber(value: speed)) ?? "\(speed)") + "×"
    }

    /// `1.25 times speed` for the screen reader, which reads `×` as a sign (M12g, iPad Arabic: "Label not human-readable").
    static func spokenSpeed(_ speed: Float) -> String {
        let formatter = NumberFormatter()
        formatter.locale = AppSettings.shared.locale
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return AudioL10n.format("%@ times speed", formatter.string(from: NSNumber(value: speed)) ?? "\(speed)")
    }

    /// The default title of a new recording, "Recording Oct 25, 2026, 09:14"
    /// in the app's language (AUD-01 point 9).
    static func defaultTitle(at date: Date = Date(), locale: Locale = AppSettings.shared.locale) -> String {
        let day = DateFormatter()
        day.locale = locale
        day.setLocalizedDateFormatFromTemplate("yMMMd")
        let time = DateFormatter()
        time.locale = locale
        time.setLocalizedDateFormatFromTemplate("HHmm")
        let comma = locale.language.characterDirection == .rightToLeft ? "، " : ", "
        // Right-to-left formatting wraps the date in isolation marks; a
        // stored title should not carry them.
        return AudioL10n.format("Recording %@", day.string(from: date) + comma + time.string(from: date))
            .replacingOccurrences(of: "\u{2068}", with: "")
            .replacingOccurrences(of: "\u{2069}", with: "")
    }
}
