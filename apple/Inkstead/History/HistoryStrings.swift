// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Strings of version history (M8). They live in Resources/History.xcstrings
/// (en, nl, ar), apart from the app's main table, and follow the in-app
/// language like `L10n`.
enum HL {
    static let table = "History"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

extension Text {
    /// A text from the History table.
    init(history key: LocalizedStringKey) {
        self.init(key, tableName: HL.table)
    }
}
