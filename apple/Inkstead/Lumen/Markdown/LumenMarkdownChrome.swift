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

/// The editor's title pill on an iPad (kit `titlePill`): Back, the outline button, then the title over its line,
/// on one glass capsule, 52 high.
struct LumenTitlePill<Leading: View, Title: View>: View {
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let title: () -> Title

    var body: some View {
        HStack(spacing: 2) {
            leading()
            title()
                .padding(.leading, 6)
                .padding(.trailing, 14)
        }
        .padding(.leading, 4)
        .frame(minHeight: 52)
        .lumenGlass(in: Capsule())
    }
}

/// A group of icon buttons on one glass capsule (kit `glassGroup`), 52 high.
struct LumenGlassCapsule<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 0) { content() }
            .padding(.horizontal, 4)
            .frame(minHeight: 52)
            .lumenGlass(in: Capsule())
    }
}

/// A glass button on its own (the iPhone's Back), 44 round.
struct LumenGlassCircle<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            .lumenGlass(in: Circle())
    }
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
