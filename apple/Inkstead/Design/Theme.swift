// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Hand-written glue around the tokens in InkDesign. Views read the current
// theme's colors with `@Environment(\.inkColors) private var colors`.

extension Tokens.Theme {
    /// The theme for the system appearance. Paper and high contrast come
    /// with the appearance setting in a later milestone.
    static func system(_ scheme: ColorScheme) -> Tokens.Theme {
        scheme == .dark ? .dark : .light
    }

    /// E-ink mode (M9) has its own black and white theme over any choice.
    static func current(_ scheme: ColorScheme) -> Tokens.Theme {
        resolve(scheme: scheme, paper: false, contrast: DisplaySettings.shared.increaseContrast, eink: DisplaySettings.shared.eink)
    }

    /// The theme for the settings of flow 8: e-ink over everything, then
    /// increased contrast, then Paper on a light appearance.
    static func resolve(scheme: ColorScheme, paper: Bool, contrast: Bool, eink: Bool) -> Tokens.Theme {
        if eink { return .eink }
        if contrast { return scheme == .dark ? .hcDark : .hcLight }
        if paper && scheme == .light { return .paper }
        return system(scheme)
    }
}

/// Puts the token colors for the current light or dark appearance into the
/// environment, tints controls with the accent, and applies the theme and
/// language chosen in Settings (UI-07, UI-08). In e-ink mode (M9) the theme is
/// black on white, nothing animates and controls are larger.
private struct InkThemed: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    /// The system's Increase Contrast, for Settings › Accessibility's System choice.
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection

    private let settings = AppSettings.shared
    private let display = DisplaySettings.shared
    private var controlContrast = LumenControlContrast()

    func body(content: Content) -> some View {
        let eink = display.eink
        let effective = eink ? .light : settings.theme.colorScheme ?? scheme
        let colors = Tokens.Theme.resolve(
            scheme: effective, paper: settings.theme == .paper,
            contrast: display.contrast.resolve(system: systemContrast == .increased), eink: eink
        ).colors
        return content
            .environment(\.inkColors, colors)
            // The elements in InkDesign read these instead of the app's settings.
            .environment(\.inkEInk, eink)
            .environment(\.inkSoftSearchFields, LumenFlags.shared.shell && !eink && !controlContrast.needsEdge)
            .environment(\.inkReduceMotion, settings.reduceMotion)
            .environment(\.inkReduceMotionOff, settings.reduceMotionOff)
            .environment(\.inkReduceTransparency, display.transparency == .on)
            .environment(\.inkReduceTransparencyOff, display.transparency == .off)
            .environment(\.locale, settings.localeOverride ?? locale)
            .environment(\.layoutDirection, settings.layoutDirectionOverride ?? layoutDirection)
            .tint(colors.accent)
            // The design system's Switch on every toggle (InkDesign).
            .toggleStyle(.inkSwitch)
            // `.secondary` and `.tertiary` text (list footers and headers)
            // is the token's muted color: the system's gray is about 3.3:1
            // on a grouped list in light mode (UI-22). List rows reset this,
            // so text in a row uses `.inkMuted`. The first level is the theme's own text color, not `.primary`: the
            // tab bar's symbols took `.primary` as a fixed black, black on the dark glass (glass pass, iPhone dark).
            .foregroundStyle(colors.onSurface, colors.onSurfaceMuted, colors.onSurfaceMuted)
            .preferredColorScheme(eink ? .light : settings.theme.colorScheme)
            .controlSize(eink ? .large : .regular)
            // Settings › Appearance › Text size (flow 8).
            .modifier(InkTextScale())
            // Every change shows at once: each animation frame is a refresh
            // on an e-ink panel.
            .transaction { transaction in
                if eink {
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
            }
    }
}

extension View {
    func inkThemed() -> some View {
        modifier(InkThemed())
    }
}

/// The theme's muted text color (`on-surface-muted`) as a style, for
/// secondary text where `.secondary` would be the system's gray, which is
/// under 4.5:1 on a grouped list (UI-22).
struct InkMutedStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.inkColors.onSurfaceMuted
    }
}

extension ShapeStyle where Self == InkMutedStyle {
    static var inkMuted: InkMutedStyle { InkMutedStyle() }
}

/// The buttons of a screen's title bar in the prototypes (flows 1 and 9): 44
/// high, the `m` radius, the label in semibold. Prominent is the accent with
/// `on-accent`; outlined is the raised surface with `outline-strong`, the edge
/// the design system asks for on every control (`outline` is about 1.3:1).
struct InkBarButtonStyle: ButtonStyle {
    var prominent = false

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        configuration.label
            .font(.subheadline.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(prominent ? colors.onAccent : colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s4)
            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
            .background(shape.fill(prominent ? colors.accent : colors.surfaceRaised))
            .overlay { if !prominent { shape.strokeBorder(colors.outlineStrong, lineWidth: 1) } }
            .contentShape(shape)
            // As the Button page: pressed scales with the colors unchanged.
            .opacity(isEnabled ? 1 : 0.5)
            .scaleEffect(configuration.isPressed && !InkMotion.isReduced ? 0.97 : 1)
            .inkAnimation(Tokens.Motion.crossfade, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == InkBarButtonStyle {
    static var inkBar: InkBarButtonStyle { InkBarButtonStyle() }
    static var inkBarProminent: InkBarButtonStyle { InkBarButtonStyle(prominent: true) }
}
