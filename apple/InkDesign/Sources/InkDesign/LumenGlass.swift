// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Liquid Glass in Lumen: on controls only (bars, the pen tray, floating buttons), never on content. On iOS 26 the
// controls of one group share one glass container, so their glass blends where they meet. The solid token instead,
// with its edge: on iOS 18 to 25, with Reduce Transparency (the system's or Inkstead's own), with Increase Contrast and
// in e-ink mode, the same rule as the tool tray (`InkToolTray.solid`).

public enum LumenGlass {
    /// Whether a glass control shows its solid token instead: the same rule as `InkToolTray.solid` (the tests keep
    /// the two together).
    public static func isSolid(reduceTransparency: Bool, increasedContrast: Bool, eink: Bool) -> Bool {
        if reduceTransparency || increasedContrast || eink { return true }
        if #available(iOS 26, macOS 26, *) { return false }
        return true
    }

    /// The glass of a control in `dark`: in the dark themes it takes the control's solid fill as its tint. Liquid
    /// Glass follows the page under it, and over a white page it turned light while the icons stayed the dark
    /// theme's light ones, well under 3:1 (review 2, notebook must-fix 1). Tinted with the fallback token, the glass
    /// stays dark under the light icons whatever the page; the light themes keep the clear glass.
    @available(iOS 26, macOS 26, *)
    public static func glass(dark: Bool, fill: Color, interactive: Bool = false) -> Glass {
        let base: Glass = dark ? .regular.tint(fill) : .regular
        return interactive ? base.interactive() : base
    }
}

/// Controls that sit together on glass, such as the buttons of a floating bar: one glass container on iOS 26, so
/// their shapes blend; on its own otherwise. Each control draws its surface with `.lumenGlass(in:)`.
public struct LumenGlassGroup<Content: View>: View {
    private let spacing: CGFloat
    private let content: Content

    @Environment(\.inkEInk) private var eink
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.inkReduceTransparency) private var appReduceTransparency
    @Environment(\.inkReduceTransparencyOff) private var appTransparencyOff
    @Environment(\.colorSchemeContrast) private var contrast

    /// - Parameter spacing: how close two controls come before their glass blends.
    public init(spacing: CGFloat = Tokens.Spacing.s2, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        let reduce = InkAccessibilityChoice.resolve(system: systemReduceTransparency, on: appReduceTransparency, off: appTransparencyOff)
        if LumenGlass.isSolid(reduceTransparency: reduce, increasedContrast: contrast == .increased, eink: eink) {
            content
        } else if #available(iOS 26, macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

/// The surface of one glass control: Liquid Glass in `shape`, or the raised surface with an edge where glass gives way.
struct LumenGlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    let interactive: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.inkReduceTransparency) private var appReduceTransparency
    @Environment(\.inkReduceTransparencyOff) private var appTransparencyOff
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let reduce = InkAccessibilityChoice.resolve(system: systemReduceTransparency, on: appReduceTransparency, off: appTransparencyOff)
        let increased = contrast == .increased
        if LumenGlass.isSolid(reduceTransparency: reduce, increasedContrast: increased, eink: eink) {
            content
                .background(shape.fill(TrayDockTokens.fill(colors)))
                .overlay(shape.strokeBorder(TrayDockTokens.edge(colors), lineWidth: increased || eink ? 2 : 1))
        } else {
            glass(content)
        }
    }

    @ViewBuilder
    private func glass(_ content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            content.glassEffect(LumenGlass.glass(dark: scheme == .dark, fill: TrayDockTokens.fill(colors), interactive: interactive), in: shape)
        } else {
            content.background(shape.fill(TrayDockTokens.fill(colors)))
        }
    }
}

public extension View {
    /// The glass surface of a control in `shape` (inside a `LumenGlassGroup` when several sit together). Controls only:
    /// never content, a list or a page.
    func lumenGlass<S: InsettableShape>(in shape: S, interactive: Bool = true) -> some View {
        modifier(LumenGlassSurface(shape: shape, interactive: interactive))
    }
}
