// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The strings of the owner's kept rows built in Flashcards and study (flow 6), in their own table
/// (`KeptStudy.xcstrings`), so the flows built side by side don't edit the same catalog.
enum KeptStudyL10n {
    static let table = "KeptStudy"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

extension Text {
    /// A text from the flow 6 kept rows' table.
    init(keptStudy key: String) {
        self.init(verbatim: KeptStudyL10n.tr(key))
    }
}

/// The study timer's presets (flow 6 `timer`, the owner's kept rows): Focus, Break and Long with their minutes from
/// the timer's settings, and Stopwatch. A tap starts that phase in place of the one running.
enum TimerPreset: String, CaseIterable, Identifiable {
    case focus = "focus", shortBreak = "short-break", longBreak = "long-break", stopwatch = "stopwatch"
    var id: String { rawValue }

    func title(_ settings: TimerSettingsInfo) -> String {
        switch self {
        case .focus: KeptStudyL10n.format("Focus %@", L10n.number(settings.focusMin))
        case .shortBreak: KeptStudyL10n.format("Break %@", L10n.number(settings.shortMin))
        case .longBreak: KeptStudyL10n.format("Long %@", L10n.number(settings.longMin))
        case .stopwatch: KeptStudyL10n.tr("Stopwatch")
        }
    }
}
