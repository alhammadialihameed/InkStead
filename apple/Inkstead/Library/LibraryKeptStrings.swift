// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Strings of the library and import rows the owner kept (flow 1: Clear Recent, Move here, I only have PDFs, the import
/// banner). They live in Resources/LibraryKept.xcstrings (en, nl, ar), apart from the main table, and follow the in-app
/// language like `L10n`.
enum LBK {
    static let table = "LibraryKept"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

extension Text {
    /// A text from the LibraryKept table.
    init(lbk key: LocalizedStringKey) {
        self.init(key, tableName: LBK.table)
    }
}
