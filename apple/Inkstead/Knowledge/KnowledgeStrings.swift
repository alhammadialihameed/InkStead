// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Strings of the M6 screens. They live in Resources/Knowledge.xcstrings
/// (en, nl, ar), apart from the app's main table, and follow the in-app
/// language like `L10n`.
enum KL {
    static let table = "Knowledge"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }

    /// The app language code ("en", "nl", "ar") for the core's date words and names.
    static var lang: String { AppSettings.shared.languageCode }
}

extension Text {
    /// A text from the Knowledge table.
    init(k key: LocalizedStringKey) {
        self.init(key, tableName: KL.table)
    }
}

/// A label whose title comes from the Knowledge table.
struct KLabel: View {
    let key: LocalizedStringKey
    let systemImage: String

    init(_ key: LocalizedStringKey, systemImage: String) {
        self.key = key
        self.systemImage = systemImage
    }

    var body: some View {
        Label {
            Text(k: key)
        } icon: {
            Image(systemName: systemImage)
        }
    }
}
