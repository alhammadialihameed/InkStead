// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The Lumen first run's mark (motion board InkMark): the arch's outline drawn as one stroke, from the bottom of the
/// leading side over the top and down, in 1.2 s on the emphasized curve; then the arch and its yellow door fill in
/// while the stroke fades. Still, as the plain `BrandMark`, with Reduce Motion and in e-ink mode, and once drawn.
/// Decoration: hidden from VoiceOver, like `BrandMark`.
struct LumenInkMark: View {
    /// On the brand tile (`LumenBrandTile`) the arch is the icon's white; elsewhere the accent.
    var onTile = false

    @Environment(\.inkColors) private var colors
    @State private var start = Date()
    @State private var drawn = false

    /// How long the outline takes to draw.
    static let drawDuration: TimeInterval = 1.2
    /// How long the fill takes after it.
    static var fillDuration: TimeInterval { Tokens.Motion.long }

    var body: some View {
        if drawn || InkMotion.lumenMode != .full {
            if onTile { LumenBrandArch() } else { BrandMark() }
        } else {
            TimelineView(.animation) { context in
                let elapsed = context.date.timeIntervalSince(start)
                frame(stroke: Self.strokeProgress(at: elapsed), fill: Self.fillProgress(at: elapsed))
            }
            .aspectRatio(LumenMarkGeometry.width / LumenMarkGeometry.height, contentMode: .fit)
            .accessibilityHidden(true)
            .task {
                start = Date()
                try? await Task.sleep(for: .seconds(Self.drawDuration + Self.fillDuration))
                drawn = true
            }
        }
    }

    private func frame(stroke: Double, fill: Double) -> some View {
        GeometryReader { proxy in
            let line = max(1.5, proxy.size.height / 28)
            ZStack {
                LumenMarkOutline()
                    .trim(from: 0, to: stroke)
                    .stroke(archColor, style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
                    .opacity(1 - fill)
                LumenMarkArch()
                    .fill(archColor, style: FillStyle(eoFill: true))
                    .opacity(fill)
                LumenMarkDoor()
                    .fill(Tokens.Ink.hlYellow)
                    .opacity(fill)
            }
        }
    }

    private var archColor: Color { onTile ? LumenBrandArt.arch : colors.accent }

    /// The share of the outline drawn after `elapsed` seconds, eased on `ease-emphasized`.
    static func strokeProgress(at elapsed: TimeInterval) -> Double {
        let t = min(max(elapsed / drawDuration, 0), 1)
        return Tokens.Motion.easeEmphasized.value(at: t)
    }

    /// How far the fill has come after `elapsed` seconds: nothing while the outline draws.
    static func fillProgress(at elapsed: TimeInterval) -> Double {
        min(max((elapsed - drawDuration) / fillDuration, 0), 1)
    }
}

extension Tokens.Motion.Curve {
    /// The curve's progress at time `t` (0 to 1): the cubic Bézier from (0, 0) to (1, 1) through the two control
    /// points, solved for x by Newton's method with a bisection fallback.
    func value(at t: Double) -> Double {
        guard t > 0 else { return 0 }
        guard t < 1 else { return 1 }
        let ax = 1 + 3 * Double(x1) - 3 * Double(x2), bx = 3 * Double(x2) - 6 * Double(x1), cx = 3 * Double(x1)
        let ay = 1 + 3 * Double(y1) - 3 * Double(y2), by = 3 * Double(y2) - 6 * Double(y1), cy = 3 * Double(y1)
        func x(_ s: Double) -> Double { ((ax * s + bx) * s + cx) * s }
        func dx(_ s: Double) -> Double { (3 * ax * s + 2 * bx) * s + cx }
        var s = t
        for _ in 0..<8 {
            let error = x(s) - t
            let slope = dx(s)
            if abs(error) < 1e-6 { break }
            guard abs(slope) > 1e-6 else { break }
            s -= error / slope
        }
        if abs(x(s) - t) > 1e-4 || s < 0 || s > 1 {
            var low = 0.0, high = 1.0
            s = t
            for _ in 0..<40 {
                if x(s) < t { low = s } else { high = s }
                s = (low + high) / 2
            }
        }
        return ((ay * s + by) * s + cy) * s
    }
}

/// The mark's box: 56 wide, 66 high, as `BrandMark` (design/logo, the SVG's 120 grid cropped).
private enum LumenMarkGeometry {
    static let width: CGFloat = 56
    static let height: CGFloat = 66

    static func transform(in rect: CGRect) -> CGAffineTransform {
        let scale = min(rect.width / width, rect.height / height)
        let dx = rect.minX + (rect.width - width * scale) / 2
        let dy = rect.minY + (rect.height - height * scale) / 2
        return CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale)
    }

    /// Straight sides from `bottom` up to a half circle whose top is `top`, started at the leading bottom so a trim
    /// draws it the way a pen would.
    static func arch(left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat) -> Path {
        let radius = (right - left) / 2
        let center = CGPoint(x: left + radius, y: top + radius)
        var path = Path()
        path.move(to: CGPoint(x: left, y: bottom))
        path.addLine(to: CGPoint(x: left, y: center.y))
        path.addArc(center: center, radius: radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        path.addLine(to: CGPoint(x: right, y: bottom))
        path.closeSubpath()
        return path
    }
}

/// The arch's outline, the one stroke.
private struct LumenMarkOutline: Shape {
    func path(in rect: CGRect) -> Path {
        LumenMarkGeometry.arch(left: 0, right: 56, top: 0, bottom: 66).applying(LumenMarkGeometry.transform(in: rect))
    }
}

/// The filled arch with the dot of the i cut out (even-odd).
private struct LumenMarkArch: Shape {
    func path(in rect: CGRect) -> Path {
        var path = LumenMarkGeometry.arch(left: 0, right: 56, top: 0, bottom: 66)
        path.addEllipse(in: CGRect(x: 23, y: 11, width: 10, height: 10))
        return path.applying(LumenMarkGeometry.transform(in: rect))
    }
}

private struct LumenMarkDoor: Shape {
    func path(in rect: CGRect) -> Path {
        LumenMarkGeometry.arch(left: 20, right: 36, top: 34, bottom: 66).applying(LumenMarkGeometry.transform(in: rect))
    }
}
