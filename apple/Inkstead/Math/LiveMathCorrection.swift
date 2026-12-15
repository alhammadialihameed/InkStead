// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit

/// The pen color used to draw and insert live-math answers on the page (flow 12, Math settings).
enum InkMathAnswerColor: String, CaseIterable, Identifiable, Codable {
    case inkBlue
    case penColor
    case inkBlack
    case teal
    case crimson
    case forest
    case plum

    static let storageKey = "math.answerColor"
    static let didChangeNotification = Notification.Name("InkMathAnswerColor.didChange")

    var id: String { rawValue }

    var title: String {
        switch self {
        case .inkBlue: MathL10n.tr("Ink blue")
        case .penColor: MathL10n.tr("Pen color")
        case .inkBlack: MathL10n.tr("Black")
        case .teal: MathL10n.tr("Teal")
        case .crimson: MathL10n.tr("Red")
        case .forest: MathL10n.tr("Green")
        case .plum: MathL10n.tr("Purple")
        }
    }

    // ink-content-begin: live math answer ink palette colors drawn on the page
    /// Six-digit RGB hex for the fixed palette choices; nil for `.penColor` which follows the active pen.
    var swatchHex: String? {
        switch self {
        case .inkBlue: "#1F5FBF"
        case .penColor: nil
        case .inkBlack: "#1B2430"
        case .teal: "#00687A"
        case .crimson: "#B42318"
        case .forest: "#1B6E3D"
        case .plum: "#6E3FA3"
        }
    }

    /// Eight-digit `#RRGGBBFF` hex for inserting Keep as ink strokes on the page.
    func resolvedHex(penHex: String?) -> String {
        if self == .penColor, let normalized = Self.normalizedRGBAHex(penHex) {
            return normalized
        }
        return (swatchHex ?? "#1F5FBF") + "FF"
    }

    /// The UIColor used to render live-math answers on the page.
    func resolvedUIColor(penHex: String?, highContrast: Bool) -> UIColor {
        switch self {
        case .inkBlue:
            return highContrast ? UIColor(hexValue: 0x17478F) : UIColor(hexValue: 0x1F5FBF)
        case .penColor:
            if let penHex, let color = Self.uiColor(fromHex: penHex) { return color }
            return highContrast ? UIColor(hexValue: 0x17478F) : UIColor(hexValue: 0x1F5FBF)
        case .inkBlack:
            return UIColor(hexValue: 0x1B2430)
        case .teal:
            return highContrast ? UIColor(hexValue: 0x004E5C) : UIColor(hexValue: 0x00687A)
        case .crimson:
            return highContrast ? UIColor(hexValue: 0x8A1A12) : UIColor(hexValue: 0xB42318)
        case .forest:
            return highContrast ? UIColor(hexValue: 0x124F2B) : UIColor(hexValue: 0x1B6E3D)
        case .plum:
            return highContrast ? UIColor(hexValue: 0x522C7D) : UIColor(hexValue: 0x6E3FA3)
        }
    }
    // ink-content-end

    static func stored(in defaults: UserDefaults = .standard) -> InkMathAnswerColor {
        InkMathAnswerColor(rawValue: defaults.string(forKey: storageKey) ?? "") ?? .inkBlue
    }

    static func setStored(_ color: InkMathAnswerColor, in defaults: UserDefaults = .standard) {
        defaults.set(color.rawValue, forKey: storageKey)
        NotificationCenter.default.post(name: didChangeNotification, object: nil)
    }

    private static func normalizedRGBAHex(_ hex: String?) -> String? {
        guard let hex else { return nil }
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        if cleaned.count == 6, UInt64(cleaned, radix: 16) != nil { return "#" + cleaned.uppercased() + "FF" }
        if cleaned.count == 8, UInt64(cleaned, radix: 16) != nil { return "#" + cleaned.uppercased() }
        return nil
    }

    private static func uiColor(fromHex hex: String) -> UIColor? {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        let rgb = cleaned.count == 8 ? String(cleaned.prefix(6)) : cleaned
        guard rgb.count == 6, let value = UInt32(rgb, radix: 16) else { return nil }
        return UIColor(hexValue: value)
    }
}

/// Applies user corrections to recognized live-math variable values (flow 12: "Value of t")
/// and re-evaluates dependent lines through the core math engine.
enum LiveMathCorrection {
    struct EditableValue: Equatable, Identifiable {
        let symbol: String
        let currentValue: String
        let isCorrected: Bool

        var id: String { symbol }
    }

    /// Variables on the page that can be tapped and corrected from `line`'s card.
    static func editableValues(for line: LiveMathLine, in lines: [LiveMathLine], corrections: [String: String]) -> [EditableValue] {
        var symbols: [String] = []
        for used in line.uses where !symbols.contains(used) {
            symbols.append(used)
        }
        if let name = line.name, !symbols.contains(name), line.uses.isEmpty || !line.showsAnswer {
            symbols.append(name)
        }
        return symbols.compactMap { symbol in
            let corrected = corrections[symbol]
            let value = corrected ?? initialValue(of: symbol, in: lines)
            guard let value, !value.isEmpty else { return nil }
            return EditableValue(symbol: symbol, currentValue: value, isCorrected: corrected != nil)
        }
    }

    /// Returns a new `LiveMathReading` with `corrections` applied and dependent answers re-evaluated.
    static func apply(
        _ corrections: [String: String],
        to reading: LiveMathReading,
        engine: MathBackend = MathEngine.shared,
        settings: InkMathSettings = .current
    ) -> LiveMathReading {
        guard !corrections.isEmpty else { return reading }
        var values: [String: String] = [:]
        for line in reading.lines {
            if let name = line.name, let val = initialValue(of: name, in: reading.lines) {
                values[name] = val
            }
        }
        for (symbol, raw) in corrections {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if let evaluated = try? engine.evaluate(trimmed, settings: settings) {
                values[symbol] = evaluated.text
            } else {
                values[symbol] = trimmed
            }
        }

        var affected = Set(corrections.keys)
        var changed: [String] = []
        var updated: [Int] = []
        var resultLines: [LiveMathLine] = []

        for var line in reading.lines {
            if let name = line.name, let raw = corrections[name] {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    let formatted = values[name] ?? trimmed
                    line.answer = formatted
                    line.text = "\(name) = \(formatted)"
                    line.latex = "\(name) = \(formatted)"
                    line.filled = "\(name) = \(formatted)"
                    line.status = "ok"
                    if !changed.contains(name) { changed.append(name) }
                    updated.append(line.line)
                }
                resultLines.append(line)
                continue
            }

            if line.uses.contains(where: { affected.contains($0) }) {
                if let expression = extractExpression(from: line.text) {
                    let substituted = substitute(values, in: expression)
                    if let evaluated = try? engine.evaluate(substituted, settings: settings) {
                        line.answer = evaluated.text
                        line.status = "ok"
                        line.filled = (try? engine.displayText(substituted, settings: settings)) ?? substituted
                        if let name = line.name {
                            values[name] = evaluated.text
                            affected.insert(name)
                        }
                        updated.append(line.line)
                    }
                }
            }
            resultLines.append(line)
        }

        var next = reading
        next.lines = resultLines
        next.changed = changed
        next.updated = updated
        return next
    }

    private static func initialValue(of symbol: String, in lines: [LiveMathLine]) -> String? {
        guard let defining = lines.last(where: { $0.name == symbol }) else { return nil }
        if !defining.answer.isEmpty { return defining.answer }
        if let expr = extractExpression(from: defining.text), !expr.isEmpty { return expr }
        return nil
    }

    /// Extracts the evaluable expression from `"g = 4*pi^2*L/t^2 ="`, `"2 + t ="`, or `"t = 1.4"`.
    static func extractExpression(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var body = trimmed
        if body.hasSuffix("=") {
            body = String(body.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let eq = body.firstIndex(of: "=") {
            body = String(body[body.index(after: eq)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return body.isEmpty ? nil : body
    }

    /// Replaces standalone variable identifiers with their values without corrupting longer names (e.g. `t` inside `tan`).
    static func substitute(_ values: [String: String], in expression: String) -> String {
        let sortedKeys = values.keys.sorted { $0.count > $1.count }
        var output = expression
        for key in sortedKeys {
            guard let rawValue = values[key], !rawValue.isEmpty else { continue }
            let escaped = NSRegularExpression.escapedPattern(for: key)
            let pattern = "(?<![A-Za-z0-9_\\\\])\(escaped)(?![A-Za-z0-9_])"
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let replacement = NSRegularExpression.escapedTemplate(for: "(\(rawValue))")
            let range = NSRange(output.startIndex..<output.endIndex, in: output)
            output = regex.stringByReplacingMatches(in: output, range: range, withTemplate: replacement)
        }
        return output
    }
}

/// Live math omits lines starting with "=". Keep the reader's order and offer
/// a question mark only where the core hasn't already placed an answer.
enum LiveMathReview {
    static func markers(_ words: [RecognizedWordInfo], excluding lines: [LiveMathLine]) -> [LiveMathLine] {
        let groups = Dictionary(grouping: words, by: \.line)
        return groups.keys.sorted().compactMap { index in
            guard let group = groups[index] else { return nil }
            let text = group.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            guard text.first == "=" || text.first == "＝", text.contains(where: \.isNumber) else { return nil }
            let box = group.reduce(CGRect.null) { $0.union($1.rect) }
            guard !box.isEmpty, !lines.contains(where: { $0.bbox.intersects(box) }) else { return nil }
            // Core line numbers are unsigned and can differ from OCR indices after splitting sums.
            return LiveMathLine(line: -1 - index, text: text, bbox: box, showsAnswer: false,
                                status: "syntax", answer: "", answerAt: .zero, missing: [], loopLines: [],
                                duplicates: [], active: true, uses: [], latex: "", filled: "")
        }
    }

    static func evaluate(_ expression: String) -> InkMathAnswer? {
        guard !expression.contains("="), !expression.contains("＝") else { return nil }
        return try? MathEngine.shared.evaluate(expression, settings: .current)
    }
}
