// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Settings › Accessibility › Colors for color blindness (flow 8, spec 09
/// UI-22): each highlight color also carries a shape on its swatch, so the
/// colors are told apart by more than hue. Also on with the system's
/// Differentiate Without Color.
private struct HighlightMark: ViewModifier {
    let name: String
    @Environment(\.accessibilityDifferentiateWithoutColor) private var system

    func body(content: Content) -> some View {
        content.overlay {
            if system || AppSettings.shared.colorBlindMarks, let symbol = HighlightShapes.symbol(for: name) {
                // The swatch keeps its size, so the shape does too; dark ink on the light highlight colors.
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Tokens.Ink.inkBlack)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// The shape of each highlight color, by its English name.
enum HighlightShapes {
    static let symbols: [String: String] = [
        "Yellow": "circle.fill", "Green": "triangle.fill", "Blue": "square.fill", "Pink": "diamond.fill", "Orange": "star.fill",
    ]

    static func symbol(for name: String) -> String? { symbols[name] }
}

extension View {
    /// The highlight color's shape on its swatch, when color alone isn't enough.
    func highlightMark(_ name: String) -> some View {
        modifier(HighlightMark(name: name))
    }
}
