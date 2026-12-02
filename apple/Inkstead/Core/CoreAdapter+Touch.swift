// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(InksteadCore)
import CoreGraphics
import Foundation
import InksteadCore

/// The core's palm radius for a palm size (PEN-04).
func corePalmRadius(_ size: PalmSize) -> CGFloat {
    let core: TouchPalmSize = switch size {
    case .small: .small
    case .medium: .medium
    case .large: .large
    }
    return CGFloat(palmRadiusPt(size: core))
}

/// The page's touch model through the core (ADR 0001).
final class CorePageTouchModel: PageTouchModel {
    private let model = InksteadCore.TouchModel()

    init() {
        // `-touch.record`: every gesture on a page goes to a JSON file in
        // Documents/Touch recordings, to play back in the core's tests
        // (docs/perf/touch-recordings.md).
        if ProcessInfo.processInfo.arguments.contains("-touch.record") {
            let dir = URL.documentsDirectory.appending(path: "Touch recordings", directoryHint: .isDirectory)
            model.recordTo(dir: dir.path(percentEncoded: false))
        }
    }

    func setRules(_ rules: PageTouchRules) {
        let hold: TouchHoldToShape = switch rules.holdToShape {
        case .off: .off
        case .short: .short
        case .long: .long
        }
        let hand: TouchHand? = switch rules.writingHand {
        case .left: .left
        case .right: .right
        case nil: nil
        }
        model.setRules(rules: TouchRules(
            fingerDrawing: rules.fingerDrawing, palmRadiusPt: Float(rules.palmRadius),
            undoTap: rules.undoTap, redoTap: rules.redoTap, readMode: rules.readMode, holdToShape: hold,
            writingHand: hand
        ))
    }

    func setWhiteboard(_ whiteboard: Bool) {
        model.setWhiteboard(whiteboard: whiteboard)
    }

    func touch(id: UInt64, pointer: PageTouchPointer, phase: PageTouchPhase, at point: CGPoint, radius: CGFloat?, timeMS: Double, onObject: Bool) -> PageTouchMeaning {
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
            radius: radius.map { Float($0) }, tMs: timeMS, onObject: onObject
        )
        return switch meaning {
        case .drawingStroke: .drawingStroke
        case .scroll: .scroll
        case .palm: .palm
        case .heldFinger: .heldFinger
        case .objectTap: .objectTap
        case .longPress: .longPress
        }
    }

    var heldFinger: CGPoint? {
        let p = model.heldFinger()
        return p.count == 2 ? CGPoint(x: CGFloat(p[0]), y: CGFloat(p[1])) : nil
    }

    func scrollBlocked(atMS now: Double) -> Bool {
        model.scrollBlocked(nowMs: now)
    }

    func longPress(atMS now: Double) -> Bool {
        model.longPress(nowMs: now)
    }

    func shapeHoldIn(atMS now: Double) -> Double? {
        let wait = model.shapeHoldIn(nowMs: now)
        return wait < 0 ? nil : wait
    }

    func tap(fingers: Int, taps: Int, startMS: Double, endMS: Double) -> PageTapAction {
        switch model.tap(fingers: UInt32(max(0, fingers)), taps: UInt32(max(0, taps)), startMs: startMS, endMs: endMS) {
        case .undo: .undo
        case .redo: .redo
        case .switchZoom: .switchZoom
        case .fitEverything: .fitEverything
        case .nothing: .nothing
        }
    }

    var doubleTapFingers: Int { Int(model.doubleTapFingers()) }

    func zoomLimits(pageWidth: CGFloat, wholePage: CGFloat?) -> ClosedRange<CGFloat> {
        let limits = model.zoomLimits(pageWidth: Double(pageWidth), wholePage: wholePage.map(Double.init))
        return CGFloat(limits.min)...CGFloat(max(limits.min, limits.max))
    }

    func switchZoom(current: CGFloat, pageWidth: CGFloat) -> CGFloat {
        CGFloat(model.switchZoom(current: Double(current), pageWidth: Double(pageWidth)))
    }

    func isPalmSized(radius: CGFloat) -> Bool { model.isPalmSized(radius: Float(radius)) }

    func letGoHeldFinger(atMS now: Double) -> Bool { model.letGoHeldFinger(tMs: now) }

    var downIDs: [UInt64] { model.downIds() }

    func wouldDraw(pointer: PageTouchPointer, radius: CGFloat?, atMS now: Double) -> Bool {
        let kind: TouchPointer = switch pointer {
        case .pen: .pen
        case .finger: .finger
        case .mouse: .mouse
        }
        return model.wouldDraw(pointer: kind, radius: radius.map { Float($0) }, tMs: now)
    }

    func reset() { model.reset() }
}
#endif
