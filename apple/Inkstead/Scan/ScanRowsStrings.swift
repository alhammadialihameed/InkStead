// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Strings of the scanning rows the owner kept (flow 10: recognition languages for the scan, Pick another folder,
/// Recognition paused to save battery), in their own table (`Resources/ScanRows.xcstrings`) so the flows built side by
/// side don't edit the same catalog. In the app's language, as `ScanL10n`.
enum ScanRowsL10n {
    static let table = "ScanRows"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    /// A key with `%@` or `%lld` placeholders.
    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

extension Text {
    /// A text from the ScanRows table.
    init(scanRow key: String) {
        self.init(verbatim: ScanRowsL10n.tr(key))
    }
}
