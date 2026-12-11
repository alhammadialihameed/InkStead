// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Settings in the Lumen design (board settings.js), behind `LumenFlags.settings`, off by default. The Lumen path shows
// the same settings through the same calls as the classic one: it changes how rows look, never what they save. The
// pure parts below (the theme's segments, the lock's times) are what the tests check against the classic rows.

/// Strings of Lumen Settings, in Lumen/Settings/LumenSettings.xcstrings (en, nl, ar), apart from the main table, and
/// in the in-app language like `L10n`.
enum LumenSettingsStrings {
    static let table = "LumenSettings"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

extension EnvironmentValues {
    /// The settings sheet draws the Lumen look (`LumenFlags.settings`). Set once at the sheet's root, read by its rows.
    @Entry var lumenSettings = false
}

// MARK: The list of groups

/// The groups as the Lumen board lists them: in six cards, each group with its tile (settings.js `PAGES`, `BREAKS`).
enum LumenSettingsRoot {
    /// The cards of the list, top to bottom. Every group once, in the classic order.
    static let sections: [[SettingsGroup]] = [
        [.general],
        [.appearance, .pen],
        [.toolbar, .gestures, .markdown, .documents],
        [.audio, .study],
        [.sync, .backup, .privacy],
        [.accessibility, .about],
    ]
}

extension SettingsGroup {
    /// The group's tile on the Lumen list: its symbol and hue (settings.js `PAGES`).
    var lumenTile: (symbol: String, hue: LumenTileHue) {
        switch self {
        case .general: ("gearshape.fill", .gray)
        case .appearance: ("circle.lefthalf.filled", .blue)
        case .pen: ("pencil.tip", .orange)
        case .toolbar: ("slider.horizontal.3", .slate)
        case .gestures: ("hand.raised.fill", .teal)
        case .markdown: ("doc.text.fill", .green)
        case .documents: ("doc.richtext.fill", .red)
        case .audio: ("waveform", .pink)
        case .study: ("graduationcap.fill", .yellow)
        case .sync: ("arrow.triangle.2.circlepath", .cobalt)
        case .backup: ("archivebox.fill", .brown)
        case .privacy: ("lock.fill", .navy)
        case .accessibility: ("accessibility", .blue)
        case .about: ("info", .gray)
        }
    }
}

// MARK: Theme

/// The Lumen theme card's three segments (board, owner round 3): Light, Dark and Automatic, with Paper as Light's warm
/// variant behind its own switch. Every choice is one `AppSettings.setTheme`, the call the classic theme cards make.
enum LumenThemeSegment: String, CaseIterable, Identifiable, Hashable {
    case light, dark, automatic

    var id: String { rawValue }

    /// The segment that shows `theme`: Paper is Light.
    init(_ theme: AppTheme) {
        switch theme {
        case .light, .paper: self = .light
        case .dark: self = .dark
        case .system: self = .automatic
        }
    }

    /// The theme this segment saves; Light keeps Paper when Paper is on.
    func theme(paper: Bool) -> AppTheme {
        switch self {
        case .light: paper ? .paper : .light
        case .dark: .dark
        case .automatic: .system
        }
    }

    /// The theme the Warm paper switch saves from `theme`: only Light turns warm; Dark and Automatic stay.
    static func theme(from theme: AppTheme, paper: Bool) -> AppTheme {
        LumenThemeSegment(theme) == .light ? (paper ? .paper : .light) : theme
    }

    var title: Text {
        switch self {
        case .light: Text("Light")
        case .dark: Text("Dark")
        case .automatic: Text("Automatic")
        }
    }
}

// MARK: App lock

/// Lock after as the board's segments: the same four times (`AppLockAfter`), in short words.
enum LumenLockAfterText {
    static func short(_ after: AppLockAfter) -> String {
        switch after {
        case .immediately: LumenSettingsStrings.tr("Right away")
        case .oneMinute, .fiveMinutes, .fifteenMinutes: LumenSettingsStrings.tr("\(after.rawValue) min")
        }
    }
}
