// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Strings of the custom toolbar, eye comfort and e-ink mode (M9). They live
/// in Resources/Display.xcstrings (en, nl, ar), apart from the app's main
/// table, and follow the in-app language like `L10n`.
enum DL {
    static let table = "Display"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

extension Text {
    /// A text from the Display table.
    init(display key: LocalizedStringKey) {
        self.init(key, tableName: DL.table)
    }
}
