// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(InksteadCore)
import CoreGraphics
import Foundation
import InksteadCore

/// The page's touch model through the core (ADR 0001).
final class CorePageTouchModel: PageTouchModel {
    private let model = InksteadCore.TouchModel()

    func setRules(fingerDrawing: Bool, palmRadius: CGFloat) {
        model.setRules(rules: TouchRules(fingerDrawing: fingerDrawing, palmRadiusPt: Float(palmRadius)))
    }

    func touch(id: UInt64, pointer: PageTouchPointer, phase: PageTouchPhase, at point: CGPoint, radius: CGFloat?, timeMS: Double) -> PageTouchMeaning {
        let kind: TouchPointer = switch pointer {
        case .pen: .pen
        case .finger: .finger
        case .mouse: .mouse
        }
        let step: TouchPhase = switch phase {
        case .down: .down
        case .move: .move
        case .up: .up
        case .cancel: .cancel
        }
        let meaning = model.touch(
            id: id, pointer: kind, phase: step, x: Float(point.x), y: Float(point.y),
            radius: radius.map { Float($0) }, tMs: timeMS
        )
        return switch meaning {
        case .drawingStroke: .drawingStroke
        case .scroll: .scroll
        case .palm: .palm
        case .heldFinger: .heldFinger
        }
    }

    var heldFinger: CGPoint? {
        let p = model.heldFinger()
        return p.count == 2 ? CGPoint(x: CGFloat(p[0]), y: CGFloat(p[1])) : nil
    }

    func scrollBlocked(atMS now: Double) -> Bool {
        model.scrollBlocked(nowMs: now)
    }

    func reset() { model.reset() }
}
#endif
