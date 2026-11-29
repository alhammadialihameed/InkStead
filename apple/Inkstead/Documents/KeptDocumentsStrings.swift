// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The strings of the owner's kept rows built in PDF and ePub (flow 4), in their own table (`KeptDocuments.xcstrings`),
/// so the flows built side by side don't edit the same catalog.
enum KeptDocsL10n {
    static let table = "KeptDocuments"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    /// A key with `%@` placeholders.
    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

extension Text {
    /// A text from the flow 4 kept rows' table.
    init(keptDoc key: String) {
        self.init(verbatim: KeptDocsL10n.tr(key))
    }
}
