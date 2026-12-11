// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The welcome's light (board FirstRun `fr-aura`, "the one place where the Lumen light fills the page"): one large
/// radial glow in the tint rising from the bottom centre (`fr-a1`), two softer lights near the top, thin horizon rings
/// around the same bottom centre and a few sparks. The glow breathes on a 9 s cycle (slightly larger and higher, then
/// back), the rings widen and fade, the sparks twinkle. With Reduce Motion everything stands still; with Increase
/// Contrast, Differentiate Without Color and in e-ink mode it is gone, as the Glow element is. Decoration: hidden from
/// VoiceOver and never takes a touch.
struct LumenFirstRunAura: View {
    /// iPad sizes (the board's 1180 wide page) or iPhone ones.
    let wide: Bool
    /// The bottom of the welcome's words and buttons, in global coordinates: the rings stay below it, so no ring
    /// crosses Start or the line under it.
    var ringsBelow: CGFloat?

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    /// The glow's breathing: one way in 9 s, then back (board `fr-breathe 9s alternate`).
    static let breathePeriod: TimeInterval = 9
    /// The rings' cycle (board `fr-ring 7s`), each a third later than the one before.
    static let ringPeriod: TimeInterval = 7

    /// Where the sparks sit, as shares of the page, and how large they are (board `fr-spark`).
    static let sparks: [(x: CGFloat, y: CGFloat, size: CGFloat, delay: Double)] = [
        (0.18, 0.30, 6, 0), (0.81, 0.22, 4, 1.2), (0.12, 0.72, 4, 2.4), (0.86, 0.64, 6, 3.1),
    ]

    /// The glow's breath at `time`: 0 at rest, 1 at its largest, eased in and out.
    static func breath(at time: TimeInterval) -> Double {
        let phase = time.truncatingRemainder(dividingBy: breathePeriod * 2) / breathePeriod
        let t = phase <= 1 ? phase : 2 - phase
        return t * t * (3 - 2 * t)
    }

    var body: some View {
        if LumenGlow.isShown(increasedContrast: contrast == .increased, differentiateWithoutColor: differentiateWithoutColor, eink: eink) {
            let moves = InkMotion.lumenMode == .full
            // Paused, and so still, with Reduce Motion and in e-ink mode (InkMotion.lumenMode).
            TimelineView(AnimationTimelineSchedule(minimumInterval: nil, paused: !moves)) { context in
                GeometryReader { proxy in
                    aura(in: proxy, time: moves ? context.date.timeIntervalSinceReferenceDate : nil)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private var dark: Bool { scheme == .dark }

    /// The board's glow radius (half of 1500 or 980) and the rings' diameters.
    private var glowRadius: CGFloat { wide ? 750 : 490 }
    private var rings: [(diameter: CGFloat, strength: Double)] {
        wide ? [(700, 1), (1000, 0.7), (1320, 0.45)] : [(440, 1), (640, 0.7), (860, 0.45)]
    }

    private func aura(in proxy: GeometryProxy, time: TimeInterval?) -> some View {
        let size = proxy.size
        // The board puts the centre at the bottom on an iPad, and 2 % above it on an iPhone.
        let centre = CGPoint(x: size.width / 2, y: size.height * (wide ? 1 : 0.98))
        let breath = time.map(Self.breath(at:)) ?? 0
        let ringTop = ringsBelow.map { max(0, $0 - proxy.frame(in: .global).minY + Tokens.Spacing.s3) } ?? 0
        return ZStack {
            // The two soft lights near the top (fr-a2, fr-a3), still.
            light(radius: wide ? 360 : 230, strength: 0.3)
                .position(x: wide ? 200 : 50, y: wide ? 110 : 70)
            light(radius: wide ? 310 : 210, strength: 0.34)
                .position(x: size.width + (wide ? 180 : 200) - (wide ? 310 : 210), y: (wide ? 120 : 220) + (wide ? 310 : 210))
            // The glow from the bottom centre (fr-a1): 62 % tint at its heart in light, 70 % in dark.
            light(radius: glowRadius, strength: dark ? 0.7 : 0.62, stops: [(1, 0), (dark ? 0.49 : 0.48, 0.37), (dark ? 0.17 : 0.16, 0.61), (0, 0.78)])
                .scaleEffect(1 + 0.06 * breath)
                .position(x: centre.x, y: centre.y - 14 * breath)
            // The horizon: rings round the same centre, kept below the buttons.
            ZStack {
                ForEach(Array(rings.enumerated()), id: \.offset) { index, ring in
                    let cycle = time.map { (($0 + Self.ringPeriod * Double(index) / 3).truncatingRemainder(dividingBy: Self.ringPeriod)) / Self.ringPeriod }
                    Circle()
                        .stroke(colors.tint, lineWidth: 1)
                        .frame(width: ring.diameter, height: ring.diameter)
                        .scaleEffect(cycle.map { 0.92 + 0.16 * $0 } ?? 1)
                        .opacity((dark ? 0.34 : 0.26) * ring.strength * (cycle.map(Self.ringFade) ?? 1))
                        .position(centre)
                }
            }
            .mask(alignment: .top) {
                Rectangle().padding(.top, ringTop)
            }
            ForEach(Array(Self.sparks.enumerated()), id: \.offset) { _, spark in
                let twinkle = time.map { 0.5 - 0.5 * cos(($0 + spark.delay) / 4 * 2 * .pi) } ?? 0.6
                Circle()
                    .fill(colors.tint)
                    .frame(width: spark.size, height: spark.size)
                    .shadow(color: colors.glow, radius: 7)
                    .scaleEffect(0.7 + 0.3 * twinkle)
                    .opacity(0.25 + 0.75 * twinkle)
                    .position(x: size.width * spark.x, y: size.height * spark.y)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    /// A ring's light over its cycle: it comes in over the first quarter and is gone at the end.
    static func ringFade(_ cycle: Double) -> Double {
        cycle < 0.25 ? cycle / 0.25 : 1 - (cycle - 0.25) / 0.75
    }

    /// A round light in the tint, fading to nothing at `radius`: `strength` at its heart, then each stop's share of it.
    private func light(radius: CGFloat, strength: Double, stops: [(Double, CGFloat)] = [(1, 0), (0, 1)]) -> some View {
        Circle()
            .fill(colors.tint)
            .frame(width: radius * 2, height: radius * 2)
            .mask {
                RadialGradient(stops: stops.map { Gradient.Stop(color: Color.primary.opacity($0.0), location: $0.1) },
                               center: .center, startRadius: 0, endRadius: radius)
            }
            .opacity(strength)
    }
}

/// The handwritten line under the welcome's mark (board `pl-draw`): one stroke in tint, 5 wide with round caps, on a
/// 320 by 90 field (260 by 90 on an iPhone), drawn on with the mark (1.2 s, emphasized). Drawn at once with Reduce
/// Motion and in e-ink mode.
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

/// The board's scribble: high loops that run out to the end, on its 320 by 90 view box, scaled to fit and centred.
struct LumenScribbleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / 320, rect.height / 90)
        let dx = rect.minX + (rect.width - 320 * scale) / 2
        let dy = rect.minY + (rect.height - 90 * scale) / 2
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: dx + x * scale, y: dy + y * scale) }
        var path = Path()
        path.move(to: p(10, 62))
        path.addCurve(to: p(56, 28), control1: p(28, 32), control2: p(44, 20))
        path.addCurve(to: p(64, 68), control1: p(68, 36), control2: p(50, 68))
        path.addCurve(to: p(104, 22), control1: p(78, 68), control2: p(86, 22))
        path.addCurve(to: p(126, 66), control1: p(122, 22), control2: p(108, 66))
        path.addCurve(to: p(156, 36), control1: p(144, 66), control2: p(144, 36))
        path.addCurve(to: p(178, 64), control1: p(168, 36), control2: p(164, 64))
        path.addCurve(to: p(206, 42), control1: p(192, 64), control2: p(192, 42))
        path.addCurve(to: p(228, 60), control1: p(220, 42), control2: p(216, 60))
        path.addCurve(to: p(258, 34), control1: p(240, 60), control2: p(246, 46))
        path.addCurve(to: p(286, 28), control1: p(270, 22), control2: p(278, 20))
        return path
    }
}
