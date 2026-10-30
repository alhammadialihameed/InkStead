// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import SwiftUI

/// Strings of M5 search, from `Resources/Search.xcstrings`, in the app's
/// language. Keys are the English text.
enum SearchL10n {
    static let table = "Search"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    /// A key with `%@` or `%lld` placeholders, filled in the app's locale.
    /// Plural forms come from the catalog's variations.
    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

extension Text {
    /// A search string as a `Text`.
    init(search key: String) {
        self.init(verbatim: SearchL10n.tr(key))
    }
}
