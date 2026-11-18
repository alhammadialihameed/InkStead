// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(InksteadCore)
import CoreGraphics
import Foundation
import InksteadCore

// M10 (PEN-31, PEN-32, AUD-21) through the core.

enum CoreInkTools {
    static func snapStraight(from start: CGPoint, to end: CGPoint) -> CGPoint {
        let e = InksteadCore.snapStraightLine(x0: Float(start.x), y0: Float(start.y), x1: Float(end.x), y1: Float(end.y))
        guard e.count == 2 else { return end }
        return CGPoint(x: CGFloat(e[0]), y: CGFloat(e[1]))
    }

    /// The straight part of a stroke from `start` toward `last` (PEN-31), from the core.
    static func straightTail(from start: InkSample, to last: InkSample, step: Float) -> [InkSample] {
        InksteadCore.straightLineTail(start: start.core, last: last.core, stepPt: step).map {
            InkSample(x: $0.x, y: $0.y, pressure: $0.pressure, altitude: $0.altitude, azimuth: $0.azimuth, tMs: $0.tMs)
        }
    }

    static func settings(_ m: FingerModifiers) -> FingerModifierSettings {
        var s = FingerModifierSettings()
        s.enabled = m.enabled
        for (group, name) in [(FingerToolGroup.highlighter, m.highlighter), (.pen, m.pen), (.eraser, m.eraser),
                              (.lasso, m.lasso), (.shapes, m.shapes)] {
            if let b = FingerBehavior(rawValue: name) { s[group] = b }
        }
        return s
    }

    static func core(_ s: FingerModifierSettings) -> FingerModifiers {
        FingerModifiers(
            enabled: s.enabled,
            highlighter: s[.highlighter].rawValue,
            pen: s[.pen].rawValue,
            eraser: s[.eraser].rawValue,
            lasso: s[.lasso].rawValue,
            shapes: s[.shapes].rawValue
        )
    }
}

final class CoreFillStroke: FillStrokeBackend {
    let stroke: FillStroke

    init(_ stroke: FillStroke) {
        self.stroke = stroke
    }

    func add(_ points: [CGPoint]) -> [[CGPoint]] {
        let samples = points.map {
            InkPoint(x: Float($0.x), y: Float($0.y), pressure: -1, altitude: -1, azimuth: .nan, tMs: 0)
        }
        return InkTools.rings(stroke.addPoints(points: samples))
    }

    var outline: [[CGPoint]] { InkTools.rings(stroke.outline()) }
    var canPaint: Bool { stroke.canPaint() }
}

extension CorePageBackend: InkToolsPageBackend {
    func beginFill(at point: CGPoint, view: CGRect, widthMM: Float, gapMM: Float) -> FillStrokeBackend? {
        let rect = Rect(x: Float(view.minX), y: Float(view.minY), width: Float(view.width), height: Float(view.height))
        let stroke = page.beginFill(x: Float(point.x), y: Float(point.y), view: rect, widthMm: widthMM, gapMm: gapMM, pdf: nil)
        return CoreFillStroke(stroke)
    }

    func commitFill(_ fill: FillStrokeBackend, color: String, opacity: Float) throws -> InkPageChange? {
        guard let fill = fill as? CoreFillStroke,
              let object = try page.commitFill(fill: fill.stroke, color: color, opacity: opacity) else { return nil }
        return InkPageChange(addedObjects: [InkObject(object)])
    }

    func liveMath(settings: InkMathSettings) throws -> LiveMathReading {
        let read = try page.liveMath(settings: settings.core)
        return LiveMathReading(
            on: read.on,
            lines: read.lines.map(LiveMathLine.init),
            changed: read.changed,
            updated: read.updated.map { Int($0) }
        )
    }
}

private func rect(_ b: [Double]) -> CGRect {
    guard b.count == 4 else { return .zero }
    return CGRect(x: b[0], y: b[1], width: b[2] - b[0], height: b[3] - b[1])
}

extension LiveMathLine {
    init(_ l: InksteadCore.LiveMathLine) {
        self.init(
            line: Int(l.line),
            text: l.text,
            bbox: rect(l.bbox),
            name: l.name,
            nameSpan: l.nameSpan.map { rect($0.bbox) },
            showsAnswer: l.showsAnswer,
            status: l.status,
            answer: l.answer,
            answerAt: l.answerAt.count == 2 ? CGPoint(x: l.answerAt[0], y: l.answerAt[1]) : .zero,
            missing: l.missing,
            loopLines: l.loopLines.map { Int($0) },
            duplicates: l.duplicates.map { Int($0) },
            active: l.active,
            uses: l.uses,
            latex: l.latex,
            filled: l.filled
        )
    }
}

extension CoreNotebookBackend: InkToolsNotebookBackend {
    func liveMathMode(pageID: String) -> LiveMathMode {
        (try? notebook.liveMathMode(pageId: pageID)).flatMap(LiveMathMode.init(rawValue:)) ?? .off
    }

    func setLiveMathMode(pageID: String, mode: LiveMathMode) throws {
        try notebook.setLiveMathMode(pageId: pageID, mode: mode.rawValue)
    }
}

extension CoreLibraryBackend: InkToolsLibraryBackend {
    func fingerModifiers() -> FingerModifierSettings {
        (try? library.fingerModifiers()).map(CoreInkTools.settings) ?? FingerModifierSettings()
    }

    func setFingerModifiers(_ settings: FingerModifierSettings) throws {
        try library.setFingerModifiers(modifiers: CoreInkTools.core(settings))
    }

    func fillGapMM() -> Float {
        (try? library.fillGapMm()) ?? InkTools.defaultGapMM
    }

    func setFillGapMM(_ mm: Float) throws {
        try library.setFillGapMm(mm: mm)
    }
}
#endif
