// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import SwiftUI

/// Strings of the M4 canvas, from `Resources/Canvas.xcstrings`, in the app's
/// language. Keys are the English text.
enum CanvasL10n {
    static let table = "Canvas"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    /// A key with `%@`, `%lld` or `%.1f` placeholders, filled in the app's locale.
    /// Plural forms come from the catalog's variations.
    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

extension Text {
    /// A canvas string as a `Text`.
    init(canvas key: String) {
        self.init(verbatim: CanvasL10n.tr(key))
    }
}
