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
    /// A quick tap on an object; said when the touch lifts (#193).
    case objectTap
    /// A finger that rested still: the page shows its menu (#194).
    case longPress
}

/// What a tap with fingers does.
enum PageTapAction: Equatable {
    case undo, redo
    /// A double tap in a notebook: page width, or back to the previous zoom.
    case switchZoom
    /// A double tap on a whiteboard: fit everything.
    case fitEverything
    case nothing
}

/// Hold to shape (PEN-18): how long a drawing stroke rests at its end
/// before it becomes a shape.
enum HoldToShape: String, CaseIterable, Identifiable {
    case off, short, long

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: CanvasL10n.tr("Off")
        case .short: CanvasL10n.tr("Short (0.5 s)")
        case .long: CanvasL10n.tr("Long (1 s)")
        }
    }

    var delayMS: Double? {
        switch self {
        case .off: nil
        case .short: 500
        case .long: 1000
        }
    }
}

/// The settings the touch rules read.
struct PageTouchRules: Equatable {
    var fingerDrawing = false
    var palmRadius: CGFloat = 40
    var undoTap = true
    var redoTap = true
    /// Read mode: nothing draws, the pen scrolls like a finger.
    var readMode = false
    var holdToShape = HoldToShape.short
    /// The hand that holds the pen: a finger in the palm area on its side of the pen is that hand's palm, never
    /// the held finger (PEN-31). nil: the palm area is on both sides of the pen.
    var writingHand: WritingHand?
}

/// The touch model of one page. Positions and radius in pt, time in ms on
/// the clock of `UITouch.timestamp` and `CACurrentMediaTime()`.
protocol PageTouchModel: AnyObject {
    /// The rules' settings; a change applies to the next touch.
    func setRules(_ rules: PageTouchRules)
    func setWhiteboard(_ whiteboard: Bool)
    /// `onObject`: an object is under the touch (read on `.down`).
    func touch(id: UInt64, pointer: PageTouchPointer, phase: PageTouchPhase, at point: CGPoint, radius: CGFloat?, timeMS: Double, onObject: Bool) -> PageTouchMeaning
    /// Where the held finger landed, while there is one.
    var heldFinger: CGPoint? { get }
    /// Whether finger scrolling and zooming must wait now.
    func scrollBlocked(atMS now: Double) -> Bool
    /// Whether a finger has rested still long enough to be a long press; it
    /// becomes one and no longer scrolls, draws or taps.
    func longPress(atMS now: Double) -> Bool
    /// Hold to shape: how long (ms) until the drawing stroke has rested
    /// long enough to become a shape; zero when it has, nil when nothing can
    /// (off, or no drawing stroke: a scroll never becomes a shape).
    func shapeHoldIn(atMS now: Double) -> Double?
    /// What a tap with `fingers` fingers, `taps` times, from its first touch
    /// to its end does. It counts only without the pen, a palm or a held
    /// finger during it.
    func tap(fingers: Int, taps: Int, startMS: Double, endMS: Double) -> PageTapAction
    /// How many fingers a double tap takes.
    var doubleTapFingers: Int { get }
    /// The smallest and largest zoom; in a notebook relative to `pageWidth`.
    /// `wholePage`, in the horizontal page flow, the zoom at which the whole
    /// page fits: always within reach.
    func zoomLimits(pageWidth: CGFloat, wholePage: CGFloat?) -> ClosedRange<CGFloat>
    /// Whether a contact of this radius is a palm by its size alone.
    func isPalmSized(radius: CGFloat) -> Bool
    /// Whether a touch that lands now would draw a stroke; asking changes nothing.
    func wouldDraw(pointer: PageTouchPointer, radius: CGFloat?, atMS now: Double) -> Bool
    /// The zoom a double tap goes to from `current`.
    func switchZoom(current: CGFloat, pageWidth: CGFloat) -> CGFloat
    /// The held finger lets go without lifting (a tap on its chip, a new tool): until it lifts it counts as a palm.
    /// True when there was one.
    func letGoHeldFinger(atMS now: Double) -> Bool
    /// The ids of the touches that are down, to check against the touches the page still has.
    var downIDs: [UInt64] { get }
    func reset()
}

enum PageTouches {
    /// Touches at least this wide (major radius, points) are a palm: the
    /// core's size for each palm size setting.
    static func palmRadius(_ size: PalmSize) -> CGFloat {
        #if canImport(InksteadCore)
        return corePalmRadius(size)
        #else
        switch size {
        case .small: return 34
        case .medium: return 40
        case .large: return 52
        }
        #endif
    }

    /// A long press is asked again this often while the core does not agree yet (the finger still
    /// settling, #247, or the pen just lifted), as Android does.
    static let longPressPollMS: Double = 60
    /// How long after the finger landed a long press is still asked: twice the core's half second.
    static let longPressAskUntilMS: Double = 1000

    /// Whether to ask the core again `sinceDownMS` after the finger landed.
    static func asksLongPressAgain(sinceDownMS: Double) -> Bool {
        sinceDownMS < longPressAskUntilMS
    }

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
    private var rules = PageTouchRules()
    private var whiteboard = false
    private var previousZoom: (zoom: CGFloat, pageWidth: CGFloat)?
    private var palmMS: Double?
    private let pageWidthTolerance: CGFloat = 0.02
    private var down: [(id: UInt64, pointer: PageTouchPointer, meaning: PageTouchMeaning, start: CGPoint, startMS: Double,
                        travelled: Bool, farthest: CGFloat, onObject: Bool, crowded: Bool, restAt: CGPoint, restMS: Double,
                        stillAt: CGPoint, stillMS: Double, at: CGPoint)] = []
    private var pen: UInt64?
    private var penUpMS: Double?
    private let guardMS: Double = 300
    private let moveLimit: CGFloat = 10
    /// A finger is resting while its end moves less than this (pt), and on its way when it moved
    /// within `stillMS`: then it is no long press and not the held finger (#247).
    private let stillSlop: CGFloat = 2
    private let stillMS: Double = 150

    func setRules(_ rules: PageTouchRules) {
        self.rules = rules
    }

    func setWhiteboard(_ whiteboard: Bool) {
        self.whiteboard = whiteboard
    }

    func touch(id: UInt64, pointer: PageTouchPointer, phase: PageTouchPhase, at point: CGPoint, radius: CGFloat?, timeMS: Double, onObject: Bool) -> PageTouchMeaning {
        let meaning = meaning(id: id, pointer: pointer, phase: phase, at: point, radius: radius, timeMS: timeMS, onObject: onObject)
        if meaning == .palm || meaning == .heldFinger { palmMS = timeMS }
        return meaning
    }

    private func meaning(id: UInt64, pointer: PageTouchPointer, phase: PageTouchPhase, at point: CGPoint, radius: CGFloat?, timeMS: Double,
                         onObject: Bool) -> PageTouchMeaning {
        let index = down.firstIndex { $0.id == id }
        var meaning: PageTouchMeaning
        switch phase {
        case .down:
            meaning = landed(pointer: pointer, radius: radius, timeMS: timeMS, id: id, at: point)
            // Two fingers at once are a gesture, not a tap on an object.
            var crowded = false
            if pointer == .finger, meaning != .palm {
                for k in down.indices where down[k].pointer == .finger && down[k].meaning != .palm {
                    down[k].crowded = true
                    crowded = true
                }
            }
            down.append((id, pointer, meaning, point, timeMS, false, 0, onObject, crowded, point, timeMS, point, timeMS, point))
        case .move:
            guard let index else { return .palm }
            let distance = hypot(point.x - down[index].start.x, point.y - down[index].start.y)
            down[index].at = point
            down[index].farthest = max(down[index].farthest, distance)
            if hypot(point.x - down[index].restAt.x, point.y - down[index].restAt.y) > 3 {
                down[index].restAt = point
                down[index].restMS = timeMS
            }
            if hypot(point.x - down[index].stillAt.x, point.y - down[index].stillAt.y) > stillSlop {
                down[index].stillAt = point
                down[index].stillMS = timeMS
            }
            if distance > moveLimit {
                down[index].travelled = true
            }
            let palmSized = pointer == .finger && (radius ?? 0) >= rules.palmRadius
            let current = down[index].meaning
            if current == .scroll || current == .heldFinger,
               palmSized || (current == .heldFinger && down[index].travelled) {
                down[index].meaning = .palm
            }
            meaning = down[index].meaning
        case .up, .cancel:
            meaning = index.map { down[$0].meaning } ?? .palm
            if phase == .up, let index {
                // A quick tap on an object without moving is an object tap.
                let d = down[index]
                let distance = max(d.farthest, hypot(point.x - d.start.x, point.y - d.start.y))
                let (slop, time): (CGFloat, Double) = d.pointer == .finger ? (moveLimit, 500) : (4, 350)
                if d.onObject, !d.crowded, d.meaning == .scroll || d.meaning == .drawingStroke, distance <= slop, timeMS - d.startMS <= time {
                    meaning = .objectTap
                }
            }
            down.removeAll { $0.id == id }
            if pen == id {
                pen = nil
                penUpMS = timeMS
            }
        }
        return meaning
    }

    private func landed(pointer: PageTouchPointer, radius: CGFloat?, timeMS: Double, id: UInt64, at point: CGPoint) -> PageTouchMeaning {
        if rules.readMode {
            // Nothing draws: the pen and the mouse scroll like a finger.
            if pointer == .finger, let radius, radius >= rules.palmRadius { return .palm }
            return .scroll
        }
        switch pointer {
        case .pen:
            pen = id
            // A finger resting in the palm area next to the pen is the writing hand's palm (PEN-31); one that
            // scrolls stays a scroll (#182).
            for k in down.indices where down[k].pointer == .finger && down[k].meaning == .scroll && !down[k].travelled
                && resting(down[k].startMS, down[k].stillMS, timeMS) && inPalmArea(down[k].at, pen: point) {
                down[k].meaning = .palm
            }
            // A finger resting still when the pen lands is the held finger now; one on its way
            // stays a scroll (#247).
            if heldFinger == nil, let k = down.firstIndex(where: { $0.meaning == .scroll && !$0.travelled && resting($0.startMS, $0.stillMS, timeMS) }) {
                down[k].meaning = .heldFinger
            }
            return .drawingStroke
        case .mouse:
            return .drawingStroke
        case .finger:
            if let radius, radius >= rules.palmRadius { return .palm }
            // The writing hand's palm comes down next to the pen (PEN-31).
            if let penAt, inPalmArea(point, pen: penAt) { return .palm }
            if pen != nil { return heldFinger == nil ? .heldFinger : .palm }
            if justLifted(timeMS) { return .palm }
            if rules.fingerDrawing, !down.contains(where: { $0.meaning == .drawingStroke && $0.id != pen }) {
                return .drawingStroke
            }
            return .scroll
        }
    }

    /// Where the pen is while it writes.
    private var penAt: CGPoint? {
        guard let pen else { return nil }
        return down.first { $0.id == pen }?.at
    }

    /// The core's palm area (PEN-31): within 250 pt of the pen, at most 120 pt above it, on the writing hand's side
    /// with 35 pt across the pen's x; with no hand set within 180 pt on either
    /// side, from 20 pt below the pen.
    static let palmAreaPT: CGFloat = 250
    static let palmSideSlackPT: CGFloat = 35
    static let palmAbovePT: CGFloat = 120
    static let palmBelowPT: CGFloat = 20
    static let palmAreaNoHandPT: CGFloat = 180

    /// Whether `point` is in the writing hand's palm area around the pen, as the person sees the screen.
    private func inPalmArea(_ point: CGPoint, pen: CGPoint) -> Bool {
        let dx = point.x - pen.x, dy = point.y - pen.y
        guard hypot(dx, dy) <= Self.palmAreaPT, dy >= -Self.palmAbovePT else { return false }
        switch rules.writingHand {
        case .right: return dx >= -Self.palmSideSlackPT
        case .left: return dx <= Self.palmSideSlackPT
        case nil: return dy >= Self.palmBelowPT && hypot(dx, dy) <= Self.palmAreaNoHandPT
        }
    }

    func letGoHeldFinger(atMS now: Double) -> Bool {
        guard let k = down.firstIndex(where: { $0.meaning == .heldFinger }) else { return false }
        down[k].meaning = .palm
        palmMS = now
        return true
    }

    var downIDs: [UInt64] { down.map(\.id) }

    /// Not on its way: it hasn't moved more than `stillSlop` since it landed, or not lately.
    private func resting(_ startMS: Double, _ stillMSAt: Double, _ now: Double) -> Bool {
        stillMSAt == startMS || now - stillMSAt >= stillMS
    }

    private func justLifted(_ timeMS: Double) -> Bool {
        penUpMS.map { timeMS - $0 < guardMS } ?? false
    }

    var heldFinger: CGPoint? { down.first { $0.meaning == .heldFinger }?.start }

    func scrollBlocked(atMS now: Double) -> Bool {
        pen != nil || justLifted(now) || down.contains { $0.meaning == .palm || $0.meaning == .heldFinger || $0.meaning == .longPress }
    }

    func shapeHoldIn(atMS now: Double) -> Double? {
        guard let delay = rules.holdToShape.delayMS, let d = down.first(where: { $0.meaning == .drawingStroke }) else { return nil }
        guard d.travelled else { return delay }
        return max(0, d.restMS + delay - now)
    }

    func longPress(atMS now: Double) -> Bool {
        guard !rules.readMode, pen == nil, !justLifted(now) else { return false }
        let fingers = down.indices.filter { down[$0].pointer == .finger && down[$0].meaning != .palm }
        guard fingers.count == 1, let i = fingers.first else { return false }
        let d = down[i]
        guard !d.crowded, !d.travelled, d.farthest <= moveLimit, d.meaning == .scroll || d.meaning == .drawingStroke,
              resting(d.startMS, d.stillMS, now), now - d.startMS >= 500 else { return false }
        down[i].meaning = .longPress
        return true
    }

    func tap(fingers: Int, taps: Int, startMS: Double, endMS: Double) -> PageTapAction {
        let penDuring = pen != nil || penUpMS.map { $0 + guardMS > startMS && $0 <= endMS } ?? false
        let palmDuring = down.contains { $0.meaning == .palm || $0.meaning == .heldFinger }
            || palmMS.map { $0 >= startMS && $0 <= endMS } ?? false
        guard !penDuring, !palmDuring else { return .nothing }
        switch (fingers, taps) {
        case (2, 1) where rules.undoTap: return .undo
        case (3, 1) where rules.redoTap: return .redo
        case (doubleTapFingers, 2): return whiteboard ? .fitEverything : .switchZoom
        default: return .nothing
        }
    }

    var doubleTapFingers: Int { rules.fingerDrawing ? 2 : 1 }

    func zoomLimits(pageWidth: CGFloat, wholePage: CGFloat?) -> ClosedRange<CGFloat> {
        whiteboard ? 0.1...8 : min(0.5 * pageWidth, wholePage ?? .infinity)...(4 * pageWidth)
    }

    func isPalmSized(radius: CGFloat) -> Bool { radius >= rules.palmRadius }

    func wouldDraw(pointer: PageTouchPointer, radius: CGFloat?, atMS now: Double) -> Bool {
        guard !rules.readMode else { return false }
        switch pointer {
        case .pen, .mouse:
            return true
        case .finger:
            if let radius, radius >= rules.palmRadius { return false }
            if pen != nil || justLifted(now) { return false }
            return rules.fingerDrawing && !down.contains { $0.meaning == .drawingStroke && $0.id != pen }
        }
    }

    func switchZoom(current: CGFloat, pageWidth: CGFloat) -> CGFloat {
        if abs(current / pageWidth - 1) >= pageWidthTolerance {
            previousZoom = (current, pageWidth)
            return pageWidth
        }
        guard let previousZoom, abs(previousZoom.pageWidth / pageWidth - 1) < pageWidthTolerance else { return pageWidth }
        return previousZoom.zoom
    }

    func reset() {
        down.removeAll()
        pen = nil
    }
}
