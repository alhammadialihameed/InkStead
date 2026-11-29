// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import UIKit

/// Draws a sampled graph (AUD-19) with Core Graphics: grid, axes, tick
/// labels, curves and points. The page renderer and the graph sheet both
/// use it, so a graph looks the same in both. The core samples; this only
/// draws lines between its points.
enum GraphDrawing {
    struct Style {
        var background: UIColor? = nil
        var grid = UIColor(white: 0.88, alpha: 1) // ink-content: a graph's grid, drawn on paper
        var axis = UIColor(white: 0.45, alpha: 1) // ink-content: a graph's axes, drawn on paper
        var label = UIColor(white: 0.4, alpha: 1) // ink-content: a graph's axis numbers, drawn on paper
        var showGrid = true
        var lineWidth: CGFloat = 2
        var fontSize: CGFloat = 9
    }

    static func draw(_ plot: InkGraphPlot, in rect: CGRect, ctx: CGContext, style: Style = Style(), separator: String = ".") {
        guard rect.width > 2, rect.height > 2 else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: rect)
        if let background = style.background {
            ctx.setFillColor(background.cgColor)
            ctx.fill(rect)
        }
        func at(_ x: Double, _ y: Double) -> CGPoint {
            let p = plot.point(CGPoint(x: x, y: y), in: rect.size)
            return CGPoint(x: rect.minX + p.x, y: rect.minY + p.y)
        }
        let origin = at(0, 0)
        let axisX = min(max(origin.x, rect.minX), rect.maxX)
        let axisY = min(max(origin.y, rect.minY), rect.maxY)

        if style.showGrid {
            ctx.setStrokeColor(style.grid.cgColor)
            ctx.setLineWidth(0.5)
            for x in plot.xTicks {
                let p = at(x, 0)
                ctx.move(to: CGPoint(x: p.x, y: rect.minY))
                ctx.addLine(to: CGPoint(x: p.x, y: rect.maxY))
            }
            for y in plot.yTicks {
                let p = at(0, y)
                ctx.move(to: CGPoint(x: rect.minX, y: p.y))
                ctx.addLine(to: CGPoint(x: rect.maxX, y: p.y))
            }
            ctx.strokePath()
        }

        ctx.setStrokeColor(style.axis.cgColor)
        ctx.setLineWidth(1)
        ctx.move(to: CGPoint(x: rect.minX, y: axisY))
        ctx.addLine(to: CGPoint(x: rect.maxX, y: axisY))
        ctx.move(to: CGPoint(x: axisX, y: rect.minY))
        ctx.addLine(to: CGPoint(x: axisX, y: rect.maxY))
        ctx.strokePath()

        UIGraphicsPushContext(ctx)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: style.fontSize, weight: .regular),
            .foregroundColor: style.label,
        ]
        for x in plot.xTicks where abs(x) > 1e-12 {
            let p = at(x, 0)
            let text = NSAttributedString(string: tickText(x, separator: separator), attributes: attributes)
            let size = text.size()
            let y = axisY + 2 + size.height > rect.maxY ? axisY - 2 - size.height : axisY + 2
            text.draw(at: CGPoint(x: p.x - size.width / 2, y: y))
        }
        for y in plot.yTicks where abs(y) > 1e-12 {
            let p = at(0, y)
            let text = NSAttributedString(string: tickText(y, separator: separator), attributes: attributes)
            let size = text.size()
            let x = axisX + 3 + size.width > rect.maxX ? axisX - 3 - size.width : axisX + 3
            text.draw(at: CGPoint(x: x, y: p.y - size.height / 2))
        }
        UIGraphicsPopContext()

        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setLineWidth(style.lineWidth)
        for curve in plot.curves {
            let color = CanvasRenderer.cgColor(curve.color, fallback: UIColor.systemBlue.cgColor) // ink-content: a curve's default color
            ctx.setStrokeColor(color)
            ctx.setFillColor(color)
            switch curve.style {
            case "dashed": ctx.setLineDash(phase: 0, lengths: [6, 4])
            case "dotted": ctx.setLineDash(phase: 0, lengths: [1, 4])
            default: ctx.setLineDash(phase: 0, lengths: [])
            }
            for segment in curve.segments where segment.count > 1 {
                ctx.move(to: at(Double(segment[0].x), Double(segment[0].y)))
                for p in segment.dropFirst() { ctx.addLine(to: at(Double(p.x), Double(p.y))) }
                ctx.strokePath()
            }
            ctx.setLineDash(phase: 0, lengths: [])
            for p in curve.points {
                let c = at(Double(p.x), Double(p.y))
                ctx.fillEllipse(in: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6))
            }
        }
    }

    /// A tick value without trailing zeros, with the formula separator.
    static func tickText(_ value: Double, separator: String) -> String {
        var text = String(format: "%.6g", value)
        if separator != "." { text = text.replacingOccurrences(of: ".", with: separator) }
        return text.replacingOccurrences(of: "-", with: "\u{2212}")
    }
}

/// Plots the core made for graph objects on the page, by object JSON and
/// size, so redrawing the page does not sample every curve again.
enum GraphPlotCache {
    private static var plots: [String: InkGraphPlot] = [:]
    private static var order: [String] = []
    private static let lock = NSLock()

    static func plot(_ json: String, size: CGSize) -> InkGraphPlot {
        let settings = InkMathSettings.current
        let key = "\(Int(size.width))x\(Int(size.height))|\(settings.degrees)|\(json)"
        lock.lock()
        if let plot = plots[key] {
            lock.unlock()
            return plot
        }
        lock.unlock()
        let plot = MathEngine.shared.plot(json, size: size, settings: settings)
        lock.lock()
        plots[key] = plot
        order.append(key)
        if order.count > 64 { plots.removeValue(forKey: order.removeFirst()) }
        lock.unlock()
        return plot
    }
}
