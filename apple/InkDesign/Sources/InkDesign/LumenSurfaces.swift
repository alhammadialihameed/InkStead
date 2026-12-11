// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Lumen's two canvases: `surface`, for places that are one sheet of content (a note, a list of notebooks), and
// `surface-grouped`, for places built of cards (Today, Settings), where each card is the raised surface, white in the
// light themes. A card casts the `card` shadow in the light themes only: in dark the surface steps carry it, and the
// high-contrast and e-ink themes draw the card's edge instead (design/tokens/shadow.json: none there).

/// Which canvas a place stands on.
public enum LumenCanvas: Sendable {
    /// One sheet of content.
    case plain
    /// Cards on a grouped background.
    case grouped

    public func color(_ colors: Tokens.Color) -> Color {
        switch self {
        case .plain: colors.surface
        case .grouped: colors.surfaceGrouped
        }
    }
}

public enum LumenSurface {
    /// Whether a card casts its shadow: not in dark, not with Increase Contrast, not in e-ink mode.
    public static func showsShadow(dark: Bool, increasedContrast: Bool, eink: Bool) -> Bool {
        !(dark || increasedContrast || eink)
    }

    /// Whether a card draws its edge instead: Increase Contrast and e-ink mode, where there is no shadow to set it apart.
    public static func showsEdge(increasedContrast: Bool, eink: Bool) -> Bool {
        increasedContrast || eink
    }
}

struct LumenCardShadow<S: InsettableShape>: ViewModifier {
    let shape: S

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let increased = contrast == .increased
        let shadow = LumenSurface.showsShadow(dark: scheme == .dark, increasedContrast: increased, eink: eink)
        content
            // The `card` token: a hairline, a close soft shadow and a wide one below (light themes).
            .shadow(color: Color(hex: 0x0A0E1E, opacity: shadow ? 0.04 : 0), radius: 1, y: 1)
            .shadow(color: Color(hex: 0x0A0E1E, opacity: shadow ? 0.16 : 0), radius: 24, y: 12)
            .overlay {
                if LumenSurface.showsEdge(increasedContrast: increased, eink: eink) {
                    shape.strokeBorder(colors.outlineStrong, lineWidth: 1).accessibilityHidden(true)
                } else if !shadow {
                    // The card token's hairline in dark, where the surface step sets the card apart.
                    shape.strokeBorder(colors.outline, lineWidth: 0.5).accessibilityHidden(true) // outline-ok: decoration
                }
            }
    }
}

/// A card on the grouped canvas: the raised surface in `radius`, with the card shadow where it has one.
struct LumenCardSurface: ViewModifier {
    let radius: CGFloat
    let padding: CGFloat?

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding ?? 0)
            .background(shape.fill(colors.surfaceRaised))
            .lumenCardShadow(in: shape)
    }
}

struct LumenCanvasBackground: ViewModifier {
    let canvas: LumenCanvas

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        content.background(canvas.color(colors).ignoresSafeArea())
    }
}

public extension View {
    /// The place's canvas behind everything, to the screen's edges.
    func lumenCanvas(_ canvas: LumenCanvas) -> some View {
        modifier(LumenCanvasBackground(canvas: canvas))
    }

    /// A card on the grouped canvas: raised surface, `radius` corners (l, 16, by default), the card shadow in the
    /// light themes, an edge in high contrast and e-ink.
    func lumenCard(radius: CGFloat = Tokens.Radius.l, padding: CGFloat? = Tokens.Spacing.s4) -> some View {
        modifier(LumenCardSurface(radius: radius, padding: padding))
    }

    /// The card shadow (or edge) alone, around `shape`.
    func lumenCardShadow<S: InsettableShape>(in shape: S) -> some View {
        modifier(LumenCardShadow(shape: shape))
    }
}
