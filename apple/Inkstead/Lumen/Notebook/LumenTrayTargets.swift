// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The zones are feedback only. The core chooses the hot edge and the landing.
struct LumenTrayTargets: View {
    let area: CGSize
    let compact: Bool
    let hotDock: LumenTrayDock?
    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let inset: CGFloat = compact ? 2 : 6
        let thickness: CGFloat = compact ? 82 : 88
        let width = min(compact ? 300 : 520, max(0, area.width - 2 * inset))
        let height = min(compact ? 460 : 520, max(0, area.height - 2 * (inset + thickness)))
        ZStack(alignment: .topLeading) {
            ForEach([LumenTrayDock.top, .bottom, .left, .right], id: \.self) { dock in
                let hot = dock == hotDock
                let vertical = dock.isVertical
                let shape = RoundedRectangle(cornerRadius: 28)
                let centre = LumenTrayLayout.centre(of: dock, area: area, tray: CGSize(width: thickness, height: thickness), margin: inset)
                Text(verbatim: LumenTrayChoice(dock).title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .frame(width: vertical ? thickness : width, height: vertical ? height : thickness)
                    .background(eink ? Color.clear : (hot ? colors.tintRing : colors.tintSoft), in: shape)
                    .overlay(shape.strokeBorder(hot || eink ? TrayDockTokens.target(colors) : colors.tintRing,
                                                style: StrokeStyle(lineWidth: 1.5, dash: hot ? [] : [5, 4])))
                    .position(centre)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .inkAnimation(Tokens.Motion.quick.named, value: hotDock)
        .transition(.inkFade)
    }
}

/// One swatch per hit target. The ring belongs to the current color only.
struct LumenInkDot: View {
    let ink: Color
    var current = false
    @Environment(\.inkColors) private var colors

    var body: some View {
        Circle().fill(ink)
            .frame(width: current ? 24 : 21, height: current ? 24 : 21)
            .background {
                if current {
                    Circle().fill(colors.surfaceRaised).padding(-2.5)
                        .background(Circle().fill(ink).padding(-5))
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}

/// A moving page must not be sampled as a backdrop on every frame. Keep the
/// raised surface and its shadow on the fixed shape, separate from the tools.
struct LumenWritingSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        content.background {
            shape.fill(TrayDockTokens.fill(colors))
                .lumenCardShadow(in: shape)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
