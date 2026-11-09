// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Hand-written glue around the generated Tokens.swift. Views read the current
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
/// environment, tints controls with the accent, and applies the theme and
/// language chosen in Settings (UI-07, UI-08). In e-ink mode (M9) the theme is
/// black on white, nothing animates and controls are larger.
private struct InkThemed: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection

    private let settings = AppSettings.shared
    private let display = DisplaySettings.shared

    func body(content: Content) -> some View {
        let eink = display.eink
        let effective = eink ? .light : settings.theme.colorScheme ?? scheme
        let colors = Tokens.Theme.resolve(
            scheme: effective, paper: settings.theme == .paper, contrast: display.increaseContrast, eink: eink
        ).colors
        return content
            .environment(\.inkColors, colors)
            .environment(\.locale, settings.localeOverride ?? locale)
            .environment(\.layoutDirection, settings.layoutDirectionOverride ?? layoutDirection)
            .tint(colors.accent)
            // The design system's Switch colors on every toggle (InkSwitch.swift).
            .toggleStyle(.inkSwitch)
            // `.secondary` and `.tertiary` text (list footers and headers)
            // is the token's muted color: the system's gray is about 3.3:1
            // on a grouped list in light mode (UI-22). List rows reset this,
            // so text in a row uses `.inkMuted`.
            .foregroundStyle(.primary, colors.onSurfaceMuted, colors.onSurfaceMuted)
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

/// `.borderedProminent` in the accent with the token's `on-accent` label.
/// The theme's foreground style would otherwise reach the label, and in
/// dark mode the accent is a light teal that white text is unreadable on.
struct InkProminentButtonStyle: PrimitiveButtonStyle {
    @Environment(\.inkColors) private var colors

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(.borderedProminent)
            .tint(colors.accent)
            .foregroundStyle(colors.onAccent)
    }
}

extension PrimitiveButtonStyle where Self == InkProminentButtonStyle {
    static var inkProminent: InkProminentButtonStyle { InkProminentButtonStyle() }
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
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.5)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

extension ButtonStyle where Self == InkBarButtonStyle {
    static var inkBar: InkBarButtonStyle { InkBarButtonStyle() }
    static var inkBarProminent: InkBarButtonStyle { InkBarButtonStyle(prominent: true) }
}
