// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Strings of the M7 study screens. They live in Resources/Study.xcstrings
/// (en, nl, ar), apart from the app's main table, and follow the in-app
/// language like `KL`.
enum SL {
    static let table = "Study"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }

    /// "10 min", "2 d", "3 mo": how long until a card comes back.
    static func interval(ms: Int64) -> String {
        let minutes = Double(max(ms, 0)) / 60_000
        if minutes < 60 { return tr("\(max(1, Int(minutes.rounded()))) min") }
        let hours = minutes / 60
        if hours < 24 { return tr("\(Int(hours.rounded())) h") }
        let days = hours / 24
        if days < 31 { return tr("\(Int(days.rounded())) d") }
        if days < 365 { return tr("\(Int((days / 30).rounded())) mo") }
        let years = days / 365
        return tr("\(String(format: "%.1f", years)) y")
    }

    /// The day and time a card comes back, for "All done for today".
    static func when(ms: Int64) -> String {
        let date = Date(studyMs: ms)
        let style = Date.FormatStyle(date: .omitted, time: .shortened).locale(AppSettings.shared.locale)
        if Calendar.current.isDateInToday(date) { return tr("today at \(date.formatted(style))") }
        if Calendar.current.isDateInTomorrow(date) { return tr("tomorrow at \(date.formatted(style))") }
        return date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(AppSettings.shared.locale))
    }
}

extension Text {
    /// A text from the Study table.
    init(s key: LocalizedStringKey) {
        self.init(key, tableName: SL.table)
    }
}

/// A label whose title comes from the Study table.
struct SLabel: View {
    let key: LocalizedStringKey
    let systemImage: String

    init(_ key: LocalizedStringKey, systemImage: String) {
        self.key = key
        self.systemImage = systemImage
    }

    var body: some View {
        Label {
            Text(s: key)
        } icon: {
            Image(systemName: systemImage)
        }
    }
}

/// The colors of new, learning and due counts and of the four ratings (design flow 6), from the element tokens of
/// the theme: the Deck tile's counts and the Study statistics' ratings. `StudyColors.of(colors).due`.
struct StudyColors {
    let new: Color
    let learning: Color
    let due: Color
    let again: Color
    let hard: Color
    let good: Color
    let easy: Color

    static func of(_ c: Tokens.Color) -> StudyColors {
        StudyColors(new: DeckTileTokens.new(c), learning: DeckTileTokens.learning(c), due: DeckTileTokens.due(c),
                    again: StudyStatisticsTokens.again(c), hard: StudyStatisticsTokens.hard(c),
                    good: StudyStatisticsTokens.good(c), easy: StudyStatisticsTokens.easy(c))
    }

    func rating(_ r: Int) -> Color {
        switch r {
        case 1: again
        case 2: hard
        case 4: easy
        default: good
        }
    }
}
