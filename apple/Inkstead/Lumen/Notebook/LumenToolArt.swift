// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The 36 × 84 toolArt view box. Barrels extend to 90 so the tray, including a
/// rotated rail, cuts the base off at its own edge.
struct LumenToolArt: View {
    let glyph: TrayGlyph
    let ink: Color
    @Environment(\.inkEInk) private var eink

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 36, size.height / 84)
            context.translateBy(x: (size.width - 36 * scale) / 2, y: (size.height - 84 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            draw(&context)
        }
        .shadow(color: Self.edge.opacity(eink ? 0 : 0.14), radius: 1.5, y: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static let edge = rgb(0x0A0E1E)
    private static func rgb(_ value: Int) -> Color {
        InkColor(red: Double(value >> 16) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255).color
    }

    private enum Finish {
        case barrel, metal, dark, wood

        var gradient: Gradient {
            let stops: (Int, Int, CGFloat, Int) = switch self {
            case .barrel: (0xFFFFFF, 0xF7F8FA, 0.55, 0xDADDE4)
            case .metal: (0xF4F5F8, 0xC9CED8, 0.45, 0x8E95A3)
            case .dark: (0x4A4F5C, 0x22252D, 0.5, 0x121318)
            case .wood: (0xF3D9B1, 0xE2BE8A, 0.6, 0xC79D63)
            }
            return Gradient(stops: [.init(color: rgb(stops.0), location: 0),
                                    .init(color: rgb(stops.1), location: stops.2),
                                    .init(color: rgb(stops.3), location: 1)])
        }
    }

    private func draw(_ context: inout GraphicsContext) {
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat = 0) -> Path {
            Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius)
        }
        func line(_ points: (CGFloat, CGFloat)...) -> Path {
            var path = Path()
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            return path
        }
        func surface(_ path: Path, _ finish: Finish = .barrel) {
            let box = path.boundingRect
            context.fill(path, with: .linearGradient(finish.gradient, startPoint: CGPoint(x: box.minX, y: 0),
                                                     endPoint: CGPoint(x: box.maxX, y: 0)))
            if finish != .dark { edge(path) }
        }
        func edge(_ path: Path) {
            context.stroke(path, with: .color(Self.edge.opacity(eink ? 1 : 0.16)), lineWidth: eink ? 1.2 : 0.6)
        }
        func band(_ x: CGFloat, _ y: CGFloat, _ height: CGFloat) {
            context.fill(rect(x, y, 36 - 2 * x, height), with: .color(ink))
        }
        func point(_ x: CGFloat, _ y: CGFloat, _ top: CGFloat, _ cx: CGFloat, _ cy: CGFloat, _ opacity: Double = 1) {
            var path = Path()
            path.move(to: CGPoint(x: x, y: y))
            path.addQuadCurve(to: CGPoint(x: 18, y: top), control: CGPoint(x: cx, y: cy))
            path.addQuadCurve(to: CGPoint(x: 36 - x, y: y), control: CGPoint(x: 36 - cx, y: cy))
            context.fill(path, with: .color(ink.opacity(opacity)))
        }
        let slate = GraphicsContext.Shading.color(Self.rgb(0x5B6170))
        let nib = GraphicsContext.Shading.color(Self.rgb(0x3B404C))
        switch glyph {
        case .fountain:
            var body = line((8, 90), (8, 41))
            body.addQuadCurve(to: CGPoint(x: 13.5, y: 31), control: CGPoint(x: 8, y: 34))
            body.addLine(to: CGPoint(x: 22.5, y: 31))
            body.addQuadCurve(to: CGPoint(x: 28, y: 41), control: CGPoint(x: 28, y: 34))
            body.addLine(to: CGPoint(x: 28, y: 90))
            surface(body)
            band(8, 47, 4.5)
            surface(line((12.5, 31), (14.2, 19.5), (21.8, 19.5), (23.5, 31)), .dark)
            surface(line((14.2, 19.5), (18, 3.5), (21.8, 19.5), (14.2, 19.5)), .metal)
            context.stroke(line((18, 5.5), (18, 15)), with: nib, lineWidth: 0.8)
            context.fill(Path(ellipseIn: CGRect(x: 16.9, y: 14.3, width: 2.2, height: 2.2)), with: nib)
            context.fill(Path(ellipseIn: CGRect(x: 16.7, y: 2.9, width: 2.6, height: 2.6)), with: .color(ink))
        case .ballpoint, .pencil:
            surface(rect(9, 34, 18, 56))
            band(9, 44, 4)
            if glyph == .pencil {
                surface(line((9, 34), (18, 10), (27, 34), (9, 34)), .wood)
                context.fill(line((15.2, 17.5), (18, 10), (20.8, 17.5)), with: .color(ink))
            } else {
                surface(line((9, 34), (16.3, 15), (19.7, 15), (27, 34), (9, 34)))
                context.fill(line((16.3, 15), (18, 9.5), (19.7, 15)), with: .color(ink))
            }
        case .brush, .watercolor:
            let wet = glyph == .watercolor
            surface(rect(10, wet ? 42 : 40, 16, wet ? 48 : 50), wet ? .wood : .barrel)
            band(10, wet ? 50 : 48, 4)
            surface(rect(11, wet ? 36 : 33, 14, wet ? 6 : 7), .metal)
            point(12, wet ? 36 : 33, 9, wet ? 11 : 12, wet ? 24 : 23, wet ? 0.75 : 1)
        case .softPaint, .excerpt:
            surface(rect(8, 36, 20, 54))
            band(8, 46, 5)
            surface(rect(11, 27, 14, 9))
            point(13, 27, 15, 13, 18)
        case .highlighter:
            surface(rect(7, 37, 22, 53))
            band(7, 47, 4.5)
            surface(rect(10.5, 25, 15, 12))
            let tip = line((12.5, 25), (12.5, 13), (23.5, 19.5), (23.5, 25), (12.5, 25))
            context.fill(tip, with: .color(ink))
            context.stroke(tip, with: .color(Self.rgb(0x785A00).opacity(0.25)), lineWidth: 0.6)
        case .calligraphy:
            surface(rect(9, 38, 18, 52), .dark)
            band(9, 46, 3.5)
            surface(line((11, 38), (14, 26), (22, 26), (25, 38), (11, 38)), .metal)
            surface(line((14, 26), (15, 12), (21, 12), (22, 26), (14, 26)), .metal)
            band(15, 10, 2)
        case .tape:
            surface(rect(4, 30, 28, 60, 5))
            context.stroke(Path(ellipseIn: CGRect(x: 9, y: 43, width: 18, height: 18)), with: .color(Self.rgb(0xB7BCC7)), lineWidth: 2)
            context.fill(rect(8, 14, 20, 16), with: .color(ink.opacity(0.85)))
            for y: CGFloat in [18, 23] { context.stroke(line((8, y), (28, y)), with: .color(.white.opacity(0.6)), lineWidth: 1.6) }
        case .eraser:
            func cap(_ bottom: CGFloat) -> Path {
                var path = line((8, bottom), (8, 24))
                path.addQuadCurve(to: CGPoint(x: 16, y: 16), control: CGPoint(x: 8, y: 16))
                path.addLine(to: CGPoint(x: 20, y: 16))
                path.addQuadCurve(to: CGPoint(x: 28, y: 24), control: CGPoint(x: 28, y: 16))
                path.addLine(to: CGPoint(x: 28, y: bottom))
                path.closeSubpath()
                return path
            }
            surface(cap(90))
            context.fill(cap(32), with: .color(Self.rgb(0xEDE6E1)))
            edge(cap(32))
            context.fill(rect(8, 32, 20, 3), with: .color(Self.rgb(0xC9CED8)))
        case .lasso:
            surface(line((9, 90), (9, 31), (18, 14), (27, 31), (27, 90)))
            context.fill(line((14.5, 21), (18, 14), (21.5, 21)), with: slate)
            context.stroke(Path(ellipseIn: CGRect(x: 12, y: 42.6, width: 12, height: 8.8)), with: slate,
                           style: StrokeStyle(lineWidth: 1.3, dash: [2.2, 2]))
            var tail = Path()
            tail.move(to: CGPoint(x: 21.5, y: 50.5))
            tail.addQuadCurve(to: CGPoint(x: 21, y: 56), control: CGPoint(x: 23, y: 53.5))
            context.stroke(tail, with: slate, style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
        case .measure:
            context.translateBy(x: 18, y: 50)
            context.rotate(by: .degrees(-14))
            context.translateBy(x: -18, y: -50)
            surface(rect(9, 12, 18, 80, 2.5))
            for i in 0..<10 {
                let y = CGFloat(18 + i * 6)
                context.stroke(line((9, y), (i.isMultiple(of: 2) ? 16 : 13, y)), with: .color(Self.rgb(0x7A8090)), lineWidth: 0.9)
            }
        case .shapes, .text:
            surface(rect(8, 30, 20, 60))
            if glyph == .shapes {
                context.stroke(Path(ellipseIn: CGRect(x: 8, y: 13, width: 14, height: 14)), with: slate, lineWidth: 1.6)
                context.stroke(rect(17, 18, 10, 10, 1), with: slate, lineWidth: 1.6)
            } else {
                for stroke in [line((12, 14), (24, 14)), line((18, 14), (18, 28))] {
                    context.stroke(stroke, with: nib, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                }
            }
        case .laser, .space:
            context.draw(Image(systemName: glyph == .laser ? "laser.pointer" : "arrow.up.and.down"), at: CGPoint(x: 18, y: 42))
        }
    }
}
