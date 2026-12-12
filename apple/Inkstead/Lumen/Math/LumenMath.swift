// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Math in the Lumen design (boards/apple/iPad-Math and iPhone-Math), behind its Lumen flag, off by default.
// Presentation only: reading the handwriting, the formula, every answer, solution and graph are the core's (the math
// engine), unchanged; these views only draw the text they are given. Formulas and numbers stay left to right in a
// right-to-left language: the layout and a Unicode isolate keep them whole.

/// The Lumen Math words (table "LumenMath").
enum LumenMathStrings {
    static let table = "LumenMath"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

/// Formulas and numbers inside text of either direction.
enum LumenMathText {
    /// `text` between a left-to-right isolate and its end (U+2066 … U+2069), so "= 7.5" or "x = 2" reads left to
    /// right inside an Arabic line too.
    static func isolated(_ text: String) -> String { "\u{2066}" + text + "\u{2069}" }
}

/// An answer or a solution as the board draws it (the answer on the page in its colour): the formula large on the
/// accent container, with an optional caption over it. The text is the core's.
struct LumenMathAnswer: View {
    let caption: String?
    let formula: String

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let caption {
                Text(verbatim: caption)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onAccentContainer)
            }
            Text(verbatim: LumenMathText.isolated(formula))
                .font(.title2.weight(.semibold).monospacedDigit())
                .foregroundStyle(colors.onAccentContainer)
                .textSelection(.enabled)
                .environment(\.layoutDirection, .leftToRight)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(colors.accentContainer)) // selected-edge: an answer, not a selection
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("math.answer")
    }
}
