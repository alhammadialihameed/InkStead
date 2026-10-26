// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Hand-written glue around the generated Tokens.swift. Views read the current
// theme's colors with `@Environment(\.inkColors) private var colors`.

extension Tokens.Theme {
    /// The theme for the system appearance. Paper, high contrast and e-ink
    /// come with the appearance setting in a later milestone.
    static func system(_ scheme: ColorScheme) -> Tokens.Theme {
        scheme == .dark ? .dark : .light
    }
}

private struct InkColorsKey: EnvironmentKey {
    static let defaultValue: Tokens.Color = Tokens.light
}

extension EnvironmentValues {
    var inkColors: Tokens.Color {
        get { self[InkColorsKey.self] }
        set { self[InkColorsKey.self] = newValue }
    }
}

/// Puts the token colors for the current light or dark appearance into the
/// environment, and tints controls with the accent.
private struct InkThemed: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let colors = Tokens.Theme.system(scheme).colors
        return content
            .environment(\.inkColors, colors)
            .tint(colors.accent)
    }
}

extension View {
    func inkThemed() -> some View {
        modifier(InkThemed())
    }
}
