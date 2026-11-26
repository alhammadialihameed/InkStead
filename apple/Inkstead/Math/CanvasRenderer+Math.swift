// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import UIKit

// Formula and graph objects on the page (AUD-18, AUD-19). The canvas API
// hands them over as objects of an unknown kind with their JSON; the type
// field says which they are.

extension InkObject {
    /// `math` or `graph` for the M5 objects, otherwise nil.
    var mathType: String? {
        guard kind == .unknown, let type = string("type"), type == "math" || type == "graph" else { return nil }
        return type
    }

    var isFormula: Bool { mathType == "math" }
    var isGraph: Bool { mathType == "graph" }
}

extension CanvasRenderer {
    /// Draws a formula or graph object; false for other unknown objects.
    static func drawMathObject(_ object: InkObject, in ctx: CGContext) -> Bool {
        switch object.mathType {
        case "math"?:
            drawFormula(object, in: ctx)
            return true
        case "graph"?:
            drawGraph(object, in: ctx)
            return true
        default:
            return false
        }
    }

    /// The formula as the core's display text (Unicode superscripts and
    /// symbols), always left to right. KaTeX renders it in the math sheet.
    static func drawFormula(_ object: InkObject, in ctx: CGContext) {
        let rect = object.rect.width > 0 && object.rect.height > 0
            ? object.rect : CGRect(x: object.rect.minX, y: object.rect.minY, width: 160, height: 40)
        let latex = object.string("latex") ?? ""
        let text = FormulaTextCache.text(latex)
        let size = max(12, min(rect.height * 0.6, 32))
        let paragraph = NSMutableParagraphStyle()
        paragraph.baseWritingDirection = .leftToRight
        paragraph.lineBreakMode = .byTruncatingTail
        let base = UIFont.systemFont(ofSize: size)
        let font = base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? base
        let color = cgColor(object.value(at: "style.color") as? String, fallback: UIColor(white: 0.1, alpha: 1).cgColor) // ink-content: a formula on the page is ink, near black without a color of its own
        let string = NSAttributedString(string: text.isEmpty ? latex : text, attributes: [
            .font: font, .foregroundColor: UIColor(cgColor: color), .paragraphStyle: paragraph,
        ])
        let height = string.boundingRect(with: CGSize(width: rect.width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil).height
        UIGraphicsPushContext(ctx)
        string.draw(with: CGRect(x: rect.minX, y: rect.midY - height / 2, width: rect.width, height: height), options: [.usesLineFragmentOrigin], context: nil)
        UIGraphicsPopContext()
    }

    static func drawGraph(_ object: InkObject, in ctx: CGContext) {
        let rect = object.rect
        guard rect.width > 4, rect.height > 4 else { return }
        let plot = GraphPlotCache.plot(object.json, size: rect.size)
        var style = GraphDrawing.Style()
        style.background = UIColor(white: 1, alpha: 0.9) // ink-content: a graph on the page sits on its own white paper
        style.showGrid = InkGraphFields(object.fields).grid
        GraphDrawing.draw(plot, in: rect, ctx: ctx, style: style, separator: InkMathSettings.current.separator)
        ctx.setStrokeColor(UIColor(white: 0.8, alpha: 1).cgColor) // ink-content: the graph's frame on the page, a print gray
        ctx.setLineWidth(1)
        ctx.stroke(rect)
    }
}

/// The core's display text per LaTeX source, so drawing a page does not
/// parse every formula again.
enum FormulaTextCache {
    private static var texts: [String: String] = [:]
    private static let lock = NSLock()

    static func text(_ latex: String) -> String {
        lock.lock()
        if let text = texts[latex] {
            lock.unlock()
            return text
        }
        lock.unlock()
        let text = (try? MathEngine.shared.displayText(latex, settings: InkMathSettings.current)) ?? latex
        lock.lock()
        if texts.count > 256 { texts.removeAll() }
        texts[latex] = text
        lock.unlock()
        return text
    }
}
