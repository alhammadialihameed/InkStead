// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

/// Math without the core, for previews and for builds without the Rust
/// core. It reads plain numbers and sums of numbers only; the real parser,
/// solver and graph sampler are in the core.
final class StubMath: MathBackend {
    var hasMathModel: Bool { false }

    private func sum(_ formula: String, settings: InkMathSettings) throws -> Double {
        var cleaned = formula.replacingOccurrences(of: " ", with: "")
        if settings.separator != "." { cleaned = cleaned.replacingOccurrences(of: settings.separator, with: ".") }
        guard !cleaned.isEmpty else { throw InkMathFailure(code: "syntax", detail: "") }
        var total = 0.0
        for part in cleaned.split(separator: "+", omittingEmptySubsequences: false) {
            guard let value = Double(part) else {
                if part.contains(where: \.isLetter) { throw InkMathFailure(code: "unknowns", detail: "") }
                throw InkMathFailure(code: "syntax", detail: "")
            }
            total += value
        }
        return total
    }

    private func format(_ value: Double, settings: InkMathSettings) -> String {
        let text = String(format: "%.\(settings.decimals)f", value)
        var trimmed = text.contains(".") ? String(text.reversed().drop { $0 == "0" }.reversed()) : text
        if trimmed.hasSuffix(".") { trimmed.removeLast() }
        return trimmed.replacingOccurrences(of: ".", with: settings.separator)
    }

    func evaluate(_ formula: String, settings: InkMathSettings) throws -> InkMathAnswer {
        let value = try sum(formula, settings: settings)
        return InkMathAnswer(value: value, text: format(value, settings: settings), latex: formula)
    }

    func solve(_ formula: String, settings: InkMathSettings, from: Double, to: Double) throws -> InkMathSolution {
        throw InkMathFailure(code: "unsupported", detail: "")
    }

    func latex(_ formula: String, settings: InkMathSettings) throws -> String {
        formula.trimmingCharacters(in: .whitespaces)
    }

    func displayText(_ formula: String, settings: InkMathSettings) throws -> String {
        formula.trimmingCharacters(in: .whitespaces)
    }

    func abilities(_ formula: String, settings: InkMathSettings) throws -> InkMathAbilities {
        let evaluates = (try? sum(formula, settings: settings)) != nil
        return InkMathAbilities(evaluate: evaluates, solve: false, graph: formula.contains("x"), unknowns: [])
    }

    func mathObjectJSON(latex: String, at point: CGPoint, fromStrokes: [String]) -> String {
        var object: [String: Any] = ["type": "math", "latex": latex, "x": Double(point.x), "y": Double(point.y), "w": 160, "h": 40]
        if !fromStrokes.isEmpty { object["fromStrokes"] = fromStrokes }
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    func formatNumber(_ value: Double, settings: InkMathSettings) -> String {
        format(value, settings: settings)
    }

    func plot(_ objectJSON: String, size: CGSize, settings: InkMathSettings) -> InkGraphPlot {
        let fields = InkGraphFields(json: objectJSON)
        let curves = fields.series.map {
            InkGraphCurve(segments: [], points: [], color: $0.color, style: $0.style, error: nil, label: $0.expr)
        }
        return InkGraphPlot(
            xmin: fields.xmin, xmax: fields.xmax, ymin: fields.ymin ?? -10, ymax: fields.ymax ?? 10,
            xTicks: [], yTicks: [], curves: curves
        )
    }

    func features(_ objectJSON: String, settings: InkMathSettings) -> [InkGraphFeature] { [] }

    func trace(_ objectJSON: String, series: Int, at point: CGPoint, settings: InkMathSettings) -> CGPoint? { nil }

    func graphObjectJSON(exprs: [String], at point: CGPoint, settings: InkMathSettings) -> String {
        var fields = InkGraphFields()
        let colors = ["#1F6FEB", "#D1453B", "#1E8E3E", "#8A3FFC", "#E37400", "#00687A"]
        for (i, expr) in exprs.enumerated() where !expr.trimmingCharacters(in: .whitespaces).isEmpty {
            fields.series.append(.init(expr: expr, color: colors[i % colors.count], style: "solid"))
        }
        return fields.json(base: ["type": "graph", "x": Double(point.x), "y": Double(point.y), "w": 440, "h": 360])
    }

    func parameters(_ exprs: [String], settings: InkMathSettings) -> [String] { [] }
}

/// The stub page cannot read handwriting as a formula.
extension StubPageBackend: MathPageBackend {
    func recognizeMath(strokes ids: [String], settings: InkMathSettings) throws -> InkMathRecognition {
        InkMathRecognition(candidates: [], engine: "", fromText: true)
    }
}
