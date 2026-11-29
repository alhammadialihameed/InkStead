// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The strings of the owner's kept rows built in Settings (flow 8), in their own table (`KeptSettings.xcstrings`), so
/// the flows built side by side don't edit the same catalog.
enum KeptL10n {
    static let table = "KeptSettings"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }
}

extension Text {
    /// A text from the kept rows' table.
    init(kept key: String) {
        self.init(verbatim: KeptL10n.tr(key))
    }
}
