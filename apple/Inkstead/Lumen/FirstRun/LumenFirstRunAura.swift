// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The welcome's light (board FirstRun, "the one place where the Lumen light fills the page"): the glow rising from
/// the top, thin horizon rings and a few sparks, all in the glow token. It breathes slowly (`breathe`, 3.8 s) and
/// stands still with Reduce Motion; with Increase Contrast, Differentiate Without Color and in e-ink mode it is gone,
/// as the Glow element is. Decoration: hidden from VoiceOver and never takes a touch.
struct LumenFirstRunAura: View {
    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    /// Where the sparks sit, as shares of the page, and how large they are.
    static let sparks: [(x: CGFloat, y: CGFloat, size: CGFloat)] = [
        (0.18, 0.16, 5), (0.82, 0.12, 4), (0.70, 0.30, 3), (0.28, 0.34, 3), (0.90, 0.40, 4),
    ]

    var body: some View {
        if LumenGlow.isShown(increasedContrast: contrast == .increased, differentiateWithoutColor: differentiateWithoutColor, eink: eink) {
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .top) {
                    LumenGlow(isLive: true)
                    // The horizon: three thin rings rising from the welcome's lower part, below its words.
                    ForEach(0..<3, id: \.self) { ring in
                        Circle()
                            .stroke(colors.glow, lineWidth: 1)
                            .frame(width: width * (1.1 + CGFloat(ring) * 0.35))
                            .offset(y: proxy.size.height * 0.64)
                            .lumenBreathe(isLive: true)
                    }
                    ForEach(Array(Self.sparks.enumerated()), id: \.offset) { _, spark in
                        Circle()
                            .fill(colors.glow)
                            .frame(width: spark.size, height: spark.size)
                            .position(x: width * spark.x, y: proxy.size.height * spark.y)
                            .lumenBreathe(isLive: true)
                    }
                }
                .frame(width: width, height: proxy.size.height, alignment: .top)
                .clipped()
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// The handwritten line under the welcome's mark: one stroke in tint, 5 wide with round caps, drawn on with the mark
/// (1.2 s, emphasized). Drawn at once with Reduce Motion and in e-ink mode.
struct LumenScribble: View {
    @Environment(\.inkColors) private var colors
    @State private var start = Date()
    @State private var drawn = false

    var body: some View {
        Group {
            if drawn || InkMotion.lumenMode != .full {
                line(1)
            } else {
                TimelineView(.animation) { context in
                    line(LumenInkMark.strokeProgress(at: context.date.timeIntervalSince(start)))
                }
                .task {
                    start = Date()
                    try? await Task.sleep(for: .seconds(LumenInkMark.drawDuration))
                    drawn = true
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func line(_ progress: Double) -> some View {
        LumenScribbleShape()
            .trim(from: 0, to: progress)
            .stroke(colors.tint, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
    }
}

/// A loose written wave, as a pen leaves it: three loops that flatten out to the end.
struct LumenScribbleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let inset: CGFloat = 3
        let r = rect.insetBy(dx: inset, dy: inset)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
        var path = Path()
        path.move(to: p(0, 0.7))
        path.addCurve(to: p(0.22, 0.45), control1: p(0.06, 0.2), control2: p(0.16, 0.1))
        path.addCurve(to: p(0.46, 0.6), control1: p(0.28, 0.9), control2: p(0.38, 0.95))
        path.addCurve(to: p(0.7, 0.4), control1: p(0.54, 0.2), control2: p(0.62, 0.15))
        path.addCurve(to: p(1, 0.5), control1: p(0.8, 0.7), control2: p(0.92, 0.62))
        return path
    }
}
