// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Strings of the live math rows added with the owner's kept rows (flow 12: the answer color, Correct the reading).
/// They live in Resources/LiveMath.xcstrings (en, nl, ar), apart from the Math table, and follow the in-app language
/// like `MathL10n`.
enum LML {
    static let table = "LiveMath"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

extension Text {
    /// A text from the LiveMath table.
    init(liveMath key: LocalizedStringKey) {
        self.init(key, tableName: LML.table)
    }
}
