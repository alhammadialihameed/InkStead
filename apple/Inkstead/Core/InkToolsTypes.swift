// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// M10: finger modifiers (PEN-31), fill within lines (PEN-32) and live math
// (AUD-21). The rules live in the core; these types carry them to the
// editor. Without a linked core the stubs below follow the same table.

/// A second behavior a held finger gives the pen.
enum FingerBehavior: String, CaseIterable, Hashable {
    case fill, straightLine, otherEraser, addToSelection, removeFromSelection, keepProportions, fromCenter, nothing
}

/// The tools with a second behavior, one row each in Settings → Pen and
/// handwriting → Finger held.
enum FingerToolGroup: String, CaseIterable, Hashable {
    case highlighter, pen, eraser, lasso, shapes

    /// The default first, Nothing last (PEN-31).
    var choices: [FingerBehavior] {
        switch self {
        case .highlighter: [.fill, .straightLine, .nothing]
        case .pen: [.straightLine, .nothing]
        case .eraser: [.otherEraser, .nothing]
        case .lasso: [.addToSelection, .removeFromSelection, .nothing]
        case .shapes: [.keepProportions, .fromCenter, .nothing]
        }
    }

    /// The group of an editor tool.
    init?(tool: EditorTool) {
        switch tool {
        case .pen(.highlighter): self = .highlighter
        case .pen(.tape): return nil
        case .pen: self = .pen
        case .eraser: self = .eraser
        case .lasso: self = .lasso
        case .shape: self = .shapes
        default: return nil
        }
    }
}

/// The synced finger modifier settings (`gestures.fingerModifier.*`).
struct FingerModifierSettings: Equatable {
    var enabled = true
    var behaviors: [FingerToolGroup: FingerBehavior] = Dictionary(
        uniqueKeysWithValues: FingerToolGroup.allCases.map { ($0, $0.choices[0]) }
    )

    subscript(group: FingerToolGroup) -> FingerBehavior {
        get { behaviors[group] ?? group.choices[0] }
        set { if group.choices.contains(newValue) { behaviors[group] = newValue } }
    }

    /// What a held finger does with `tool` now (the rule of PEN-31).
    func behavior(for tool: EditorTool, fingerDrawing: Bool, readMode: Bool) -> FingerBehavior {
        guard enabled, !fingerDrawing, !readMode, let group = FingerToolGroup(tool: tool) else { return .nothing }
        return self[group]
    }
}

/// A fill being drawn (the wet fill). Rings in page points, filled with the
/// nonzero rule.
protocol FillStrokeBackend: AnyObject {
    func add(_ points: [CGPoint]) -> [[CGPoint]]
    var outline: [[CGPoint]] { get }
    var canPaint: Bool { get }
}

/// The live math switch of a page (AUD-21, Q-AUD-12).
enum LiveMathMode: String, CaseIterable, Hashable {
    case off, page, notebook

    var title: String {
        switch self {
        case .off: MathL10n.tr("Off")
        case .page: MathL10n.tr("This page")
        case .notebook: MathL10n.tr("Notebook")
        }
    }
}

/// One math line of a page, as the core read it.
struct LiveMathLine: Equatable, Identifiable {
    var line: Int
    var text: String
    var bbox: CGRect
    var name: String?
    var nameSpan: CGRect?
    var showsAnswer: Bool
    /// `ok`, `missing`, `loop`, `undefined` or `syntax`.
    var status: String
    var answer: String
    var answerAt: CGPoint
    var missing: [String]
    var loopLines: [Int]
    var duplicates: [Int]
    var active: Bool
    var uses: [String]
    var latex: String
    var filled: String

    var id: Int { line }
    var isError: Bool { status != "ok" }
    /// What goes after the `=`: the answer, "Loop", "Undefined", or "?" for a missing name or a line that can't be read.
    var shown: String {
        switch status {
        case "ok": answer
        case "loop": MathL10n.tr("Loop")
        case "undefined": MathL10n.tr("Undefined")
        default: "?"
        }
    }
}

/// A reading of a page's live math.
struct LiveMathReading: Equatable {
    var on = false
    var lines: [LiveMathLine] = []
    /// Names written anew since the last reading ("p changed").
    var changed: [String] = []
    /// Lines whose answer changed with them.
    var updated: [Int] = []
}

/// The M10 calls on a page.
protocol InkToolsPageBackend: AnyObject {
    func beginFill(at point: CGPoint, view: CGRect, widthMM: Float, gapMM: Float) -> FillStrokeBackend?
    /// Keeps the fill under the ink of the active layer. Nil when nothing was painted.
    func commitFill(_ fill: FillStrokeBackend, color: String, opacity: Float) throws -> InkPageChange?
    func liveMath(settings: InkMathSettings) throws -> LiveMathReading
}

/// The M10 calls on a notebook.
protocol InkToolsNotebookBackend: AnyObject {
    func liveMathMode(pageID: String) -> LiveMathMode
    func setLiveMathMode(pageID: String, mode: LiveMathMode) throws
}

/// The M10 synced settings of a library.
protocol InkToolsLibraryBackend: AnyObject {
    func fingerModifiers() -> FingerModifierSettings
    func setFingerModifiers(_ settings: FingerModifierSettings) throws
    func fillGapMM() -> Float
    func setFillGapMM(_ mm: Float) throws
}

enum InkTools {
    /// Gaps up to this many mm hold paint by default (PEN-32).
    static let defaultGapMM: Float = 2
    static let maxGapMM: Float = 5
    /// Opacity of a kept fill.
    static let fillOpacity: Float = 0.6
    static let mmPerPoint: Float = 25.4 / 72

    /// A stroke once a held finger turned on the straight line at sample
    /// `from`; the finger may land mid-stroke (PEN-31 T4). The samples up to
    /// `from` stay as drawn, then the straight tail runs to the last sample:
    /// the core's `straighten_from`. Before the first or at the last sample
    /// nothing changes.
    static func straightenFrom(_ points: [InkSample], from: Int, step: Float = 0) -> [InkSample] {
        guard from >= 0, from < points.count - 1, let last = points.last else { return points }
        return Array(points[...from]) + straightTail(from: points[from], to: last, step: step)
    }

    /// The straight part of a stroke once a held finger turned on the straight line at `start`,
    /// with the pen now at `last` (PEN-31): snapped to 15° steps, a sample every `step` pt (0: only
    /// the end), pressure and tilt from `last`, times from `start` to `last`.
    static func straightTail(from start: InkSample, to last: InkSample, step: Float = 0) -> [InkSample] {
        #if canImport(InksteadCore)
        return CoreInkTools.straightTail(from: start, to: last, step: step)
        #else
        let end = snapStraight(from: start.point, to: last.point)
        let length = Float(hypot(end.x - start.point.x, end.y - start.point.y))
        let n = step > 0 ? max(2, Int(length / step)) : 1
        return (1...n).map { k in
            let t = Float(k) / Float(n)
            return InkSample(
                x: start.x + (Float(end.x) - start.x) * t,
                y: start.y + (Float(end.y) - start.y) * t,
                pressure: last.pressure >= 0 ? last.pressure : start.pressure,
                altitude: last.altitude >= 0 ? last.altitude : start.altitude,
                azimuth: last.azimuth.isNaN ? start.azimuth : last.azimuth,
                tMs: start.tMs + UInt32((Float(last.tMs &- start.tMs) * t).rounded())
            )
        }
        #endif
    }

    /// The end of a straight line snapped to 15° steps, length kept.
    static func snapStraight(from start: CGPoint, to end: CGPoint) -> CGPoint {
        #if canImport(InksteadCore)
        return CoreInkTools.snapStraight(from: start, to: end)
        #else
        let dx = end.x - start.x, dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length > 0 else { return end }
        let step = CGFloat.pi / 12
        let angle = (atan2(dy, dx) / step).rounded() * step
        let c = abs(cos(angle)) < 1e-12 ? 0 : cos(angle)
        let s = abs(sin(angle)) < 1e-12 ? 0 : sin(angle)
        return CGPoint(x: start.x + c * length, y: start.y + s * length)
        #endif
    }

    /// Splits a flat `[x0, y0, ...]` list with `NaN, NaN` between rings.
    static func rings(_ flat: [Float]) -> [[CGPoint]] {
        var rings: [[CGPoint]] = []
        var ring: [CGPoint] = []
        var i = 0
        while i + 1 < flat.count {
            let x = flat[i], y = flat[i + 1]
            if x.isNaN || y.isNaN {
                if !ring.isEmpty { rings.append(ring); ring = [] }
            } else {
                ring.append(CGPoint(x: CGFloat(x), y: CGFloat(y)))
            }
            i += 2
        }
        if !ring.isEmpty { rings.append(ring) }
        return rings
    }

    /// One path of all rings (nonzero rule).
    static func path(_ rings: [[CGPoint]]) -> CGPath? {
        let path = CGMutablePath()
        for ring in rings where ring.count >= 3 {
            path.addLines(between: ring)
            path.closeSubpath()
        }
        return path.isEmpty ? nil : path
    }
}

extension InkObject {
    /// A fill within lines (PEN-32): an object of type `fill`, drawn from `path`.
    var isFill: Bool { kind == .unknown && string("type") == "fill" }

    /// The fill's rings where it is now.
    var fillRings: [[CGPoint]] { InkTools.rings(path) }

    /// The fill's color and its opacity (color alpha times `opacity`).
    var fillPaint: (color: String, opacity: CGFloat) {
        let color = string("color") ?? "#FFD84DFF"
        var base: CGFloat = 1
        if color.count == 9, let a = UInt8(color.suffix(2), radix: 16) { base = CGFloat(a) / 255 }
        let opacity = number("opacity").map { CGFloat($0) } ?? CGFloat(InkTools.fillOpacity)
        return (color, base * max(0, min(1, opacity)))
    }
}

// MARK: - Stubs (no core linked)

