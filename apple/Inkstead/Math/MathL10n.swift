// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import SwiftUI

/// Strings of M5 formulas and graphs, from `Resources/Math.xcstrings`, in
/// the app's language. Keys are the English text.
enum MathL10n {
    static let table = "Math"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    /// A key with `%@` or `%lld` placeholders, filled in the app's locale.
    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

extension Text {
    /// A math string as a `Text`.
    init(math key: String) {
        self.init(verbatim: MathL10n.tr(key))
    }
}
