// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Glow element (design/elements/glow.json): the one blue Lumen light behind one hero surface of a place, the Today
// hero card or the FirstRun welcome. One per screen, never behind reading or writing content. It breathes only while
// something is live and carries no information: the card's text says what is live. Gone with Increase Contrast,
// Differentiate Without Color, the high-contrast themes (their glow token is clear) and e-ink mode.

/// Two radial lights in the glow token: a large one from the leading top corner, a smaller one at the trailing top.
/// Hidden from VoiceOver; it never takes a touch.
public struct LumenGlow: View {
    private let isLive: Bool
    private let leadingLight: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.self) private var environment

    /// - Parameter isLive: something is syncing, recording or working: the light breathes.
    public init(isLive: Bool = false, leadingLight: Bool = false) {
        self.isLive = isLive
        self.leadingLight = leadingLight
    }

    /// Whether the light shows at all.
    public static func isShown(increasedContrast: Bool, differentiateWithoutColor: Bool, eink: Bool) -> Bool {
        !(increasedContrast || differentiateWithoutColor || eink)
    }

    public var body: some View {
        if Self.isShown(increasedContrast: contrast == .increased, differentiateWithoutColor: differentiateWithoutColor, eink: eink) {
            let mode = LumenMotionMode(environment)
            let breathes = isLive && mode == .full
            TimelineView(.animation(minimumInterval: nil, paused: !breathes)) { context in
                lights.opacity(LumenMotion.breatheLevel(at: context.date.timeIntervalSinceReferenceDate, isLive: breathes, mode))
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var lights: some View {
        if leadingLight {
            // The wide Today card has a single ellipse. Keep the trailing page area clear.
            GeometryReader { proxy in
                EllipticalGradient(stops: [
                    .init(color: colors.glow, location: 0),
                    .init(color: colors.glow.opacity(0.38), location: 0.55),
                    .init(color: colors.glow.opacity(0), location: 1)
                ])
                .frame(width: proxy.size.width * 0.78, height: proxy.size.height * 2.3)
                .position(x: proxy.size.width * 0.17, y: proxy.size.height * 0.45)
            }
            .clipped()
        } else {
            twinLights
        }
    }

    private var twinLights: some View {
        GeometryReader { proxy in
            let size = max(proxy.size.width, proxy.size.height)
            let rightToLeft = layoutDirection == .rightToLeft
            ZStack {
                RadialGradient(colors: [colors.glow, colors.glow.opacity(0)],
                               center: UnitPoint(x: rightToLeft ? 1 : 0, y: 0), startRadius: 0, endRadius: size * 0.9)
                RadialGradient(colors: [colors.glow.opacity(0.7), colors.glow.opacity(0)],
                               center: UnitPoint(x: rightToLeft ? 0.15 : 0.85, y: 0), startRadius: 0, endRadius: size * 0.45)
            }
        }
    }
}

/// A hero card with the glow inside it, clipped to its corners: the card in `glow-card` with the card radius.
public struct LumenGlowCard<Content: View>: View {
    private let isLive: Bool
    private let leadingLight: Bool
    private let content: Content

    @Environment(\.inkColors) private var colors

    public init(isLive: Bool = false, leadingLight: Bool = false, @ViewBuilder content: () -> Content) {
        self.isLive = isLive
        self.leadingLight = leadingLight
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous)
        content
            .foregroundStyle(GlowTokens.title(colors), GlowTokens.text(colors))
            .padding(Tokens.Spacing.s5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { LumenGlow(isLive: isLive, leadingLight: leadingLight) }
            .background(GlowTokens.card(colors))
            .clipShape(shape)
            .lumenCardShadow(in: shape)
            .accessibilityElement(children: .combine)
    }
}

public extension View {
    /// The glow behind this view, full bleed, such as the FirstRun welcome's headline.
    func lumenGlow(isLive: Bool = false) -> some View {
        background { LumenGlow(isLive: isLive).ignoresSafeArea() }
    }
}
