// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The strings of the parts the core added in PR #137: the flashcard star, a
// handwritten task's date and "Correct", the Welcome notebook again, your
// own PDF outline, inserted pages, underline and strikethrough, and the last
// change on the sync card. They live in Resources/CoreGaps.xcstrings (en, nl,
// ar), apart from the main table, so parallel branches merge cleanly.

/// Strings of the core gap round, in the in-app language.
enum CG {
    static let table = "CoreGaps"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}
