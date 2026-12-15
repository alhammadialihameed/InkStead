// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Lumen look of the Markdown editor's chrome (boards read/markdown, kit shell.js titlePill, glassGroup,
// ipadToolbar), behind `LumenFlags.markdown`. Only the chrome moves: the bars, the formatting bar, the info panel and the
// reading view's type. The text, its editing and its parsing stay as they are.

/// The Lumen Markdown editor's own strings, in Lumen/Markdown/LumenMarkdown.xcstrings (en, nl, ar), in the in-app
/// language like `L10n`.
enum LumenMarkdownStrings {
    static let table = "LumenMarkdown"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

enum LumenMarkdown {
    /// Whether the Markdown editor draws its Lumen chrome (`LumenFlags.markdown`, off by default).
    @MainActor static var isOn: Bool { LumenFlags.shared.markdown }

    /// How long the strike takes to cross a checked task (motion board `mo-strike`: 250 to 320 ms).
    static let strikeDuration: TimeInterval = 0.28
}

/// The formatting bars' surface. Lumen: one thick glass capsule, floating (board `fbar`, 56 high, at most the width
/// less 32). Otherwise the raised card with its edge, as before.
struct MarkdownBarSurface: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if LumenMarkdown.isOn {
            content
                .padding(.horizontal, 8)
                .frame(minHeight: 56)
                .lumenGlass(in: Capsule())
                .padding(.horizontal, 4)
        } else {
            content
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(colors.surfaceRaised)
                        .shadow(color: .black.opacity(0.05), radius: 1, y: 1)
                        .shadow(color: .black.opacity(0.10), radius: 18, y: 14)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(colors.outline, lineWidth: 1)
                )
        }
    }
}

extension View {
    /// The surface of a Markdown formatting bar: Lumen glass, or the classic card.
    func markdownBarSurface() -> some View { modifier(MarkdownBarSurface()) }
}
