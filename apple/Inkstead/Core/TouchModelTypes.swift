// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// The touch model (ADR 0001): the page reports every pen and finger touch
// and the core says what it is. Words as in GLOSSARY.md (Touch input).
// Without a linked core the stub below follows the same rules.

/// What touched the page.
enum PageTouchPointer: Equatable {
    case pen, finger, mouse
}

/// Where a touch is in its life.
enum PageTouchPhase: Equatable {
    case down, move, up, cancel
}

/// What a touch is.
enum PageTouchMeaning: Equatable {
    case drawingStroke, scroll, palm, heldFinger
}

/// The touch model of one page. Positions and radius in pt, time in ms on
/// the clock of `UITouch.timestamp` and `CACurrentMediaTime()`.
protocol PageTouchModel: AnyObject {
    /// The rules' settings; a change applies to the next touch.
    func setRules(fingerDrawing: Bool, palmRadius: CGFloat)
    func touch(id: UInt64, pointer: PageTouchPointer, phase: PageTouchPhase, at point: CGPoint, radius: CGFloat?, timeMS: Double) -> PageTouchMeaning
    /// Where the held finger landed, while there is one.
    var heldFinger: CGPoint? { get }
    /// Whether finger scrolling and zooming must wait now.
    func scrollBlocked(atMS now: Double) -> Bool
    func reset()
}

enum PageTouches {
    /// The page's touch model: the core's when it is linked.
    static func makeModel() -> PageTouchModel {
        #if canImport(InksteadCore)
        return CorePageTouchModel()
        #else
        return StubPageTouchModel()
        #endif
    }
}

// MARK: - Stub (no core linked)

final class StubPageTouchModel: PageTouchModel {
    private var fingerDrawing = false
    private var palmRadius: CGFloat = 40
    private var down: [(id: UInt64, meaning: PageTouchMeaning, start: CGPoint, travelled: Bool)] = []
    private var pen: UInt64?
    private var penUpMS: Double?
    private let guardMS: Double = 300
    private let moveLimit: CGFloat = 10

    func setRules(fingerDrawing: Bool, palmRadius: CGFloat) {
        self.fingerDrawing = fingerDrawing
        self.palmRadius = palmRadius
    }

    func touch(id: UInt64, pointer: PageTouchPointer, phase: PageTouchPhase, at point: CGPoint, radius: CGFloat?, timeMS: Double) -> PageTouchMeaning {
        let index = down.firstIndex { $0.id == id }
        var meaning: PageTouchMeaning
        switch phase {
        case .down:
            meaning = landed(pointer: pointer, radius: radius, timeMS: timeMS, id: id)
            down.append((id, meaning, point, false))
        case .move:
            guard let index else { return .palm }
            if hypot(point.x - down[index].start.x, point.y - down[index].start.y) > moveLimit {
                down[index].travelled = true
            }
            let palmSized = pointer == .finger && (radius ?? 0) >= palmRadius
            let current = down[index].meaning
            if current == .scroll || current == .heldFinger,
               palmSized || (current == .heldFinger && down[index].travelled) {
                down[index].meaning = .palm
            }
            meaning = down[index].meaning
        case .up, .cancel:
            meaning = index.map { down[$0].meaning } ?? .palm
            down.removeAll { $0.id == id }
            if pen == id {
                pen = nil
                penUpMS = timeMS
            }
        }
        return meaning
    }

    private func landed(pointer: PageTouchPointer, radius: CGFloat?, timeMS: Double, id: UInt64) -> PageTouchMeaning {
        switch pointer {
        case .pen:
            pen = id
            // A finger resting still when the pen lands is the held finger now.
            if heldFinger == nil, let k = down.firstIndex(where: { $0.meaning == .scroll && !$0.travelled }) {
                down[k].meaning = .heldFinger
            }
            return .drawingStroke
        case .mouse:
            return .drawingStroke
        case .finger:
            if let radius, radius >= palmRadius { return .palm }
            if pen != nil { return heldFinger == nil ? .heldFinger : .palm }
            if justLifted(timeMS) { return .palm }
            if fingerDrawing, !down.contains(where: { $0.meaning == .drawingStroke && $0.id != pen }) {
                return .drawingStroke
            }
            return .scroll
        }
    }

    private func justLifted(_ timeMS: Double) -> Bool {
        penUpMS.map { timeMS - $0 < guardMS } ?? false
    }

    var heldFinger: CGPoint? { down.first { $0.meaning == .heldFinger }?.start }

    func scrollBlocked(atMS now: Double) -> Bool {
        pen != nil || justLifted(now) || down.contains { $0.meaning == .palm || $0.meaning == .heldFinger }
    }

    func reset() {
        down.removeAll()
        pen = nil
    }
}
