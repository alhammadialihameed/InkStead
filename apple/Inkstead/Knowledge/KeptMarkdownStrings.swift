// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The strings of the owner's kept rows built in Markdown (flow 3), in their own table (`KeptMarkdown.xcstrings`), so
/// the flows built side by side don't edit the same catalog.
enum KeptMarkdownL10n {
    static let table = "KeptMarkdown"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    /// A key with `%@` placeholders.
    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

extension Text {
    /// A text from the flow 3 kept rows' table.
    init(keptMD key: String) {
        self.init(verbatim: KeptMarkdownL10n.tr(key))
    }
}
