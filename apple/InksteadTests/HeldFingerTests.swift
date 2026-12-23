// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// A held finger (PEN-31) is for the pen's stroke. With finger drawing on, two fingers that scroll must not show
/// "Straight line" (Ali, 2026-11-24): the touch model calls the second finger held as soon as a stroke is underway,
/// and the canvas lets that count only for a pen's stroke, as Android does with !penIsFinger.
final class HeldFingerTests: XCTestCase {
    private func models() -> [PageTouchModel] {
        var all: [PageTouchModel] = [StubPageTouchModel()]
        #if canImport(InksteadCore)
        all.append(CorePageTouchModel())
        #endif
        return all
    }

    /// Two fingers, the second 60 ms after the first, then both move: the model may call the second one held, but
    /// the canvas doesn't let it act, so no chip shows and nothing becomes a straight line.
    func testASecondFingerBesideAFingersStrokeIsNotAHeldFinger() {
        for model in models() {
            var rules = PageTouchRules()
            rules.fingerDrawing = true
            model.setRules(rules)
            _ = model.touch(id: 1, pointer: .finger, phase: .down, at: CGPoint(x: 100, y: 300), radius: 8, timeMS: 0, onObject: false)
            _ = model.touch(id: 2, pointer: .finger, phase: .down, at: CGPoint(x: 160, y: 300), radius: 8, timeMS: 60, onObject: false)
            for step in 1...5 {
                let y = 300 - CGFloat(step) * 20
                _ = model.touch(id: 1, pointer: .finger, phase: .move, at: CGPoint(x: 100, y: y), radius: 8, timeMS: 60 + Double(step) * 16, onObject: false)
                _ = model.touch(id: 2, pointer: .finger, phase: .move, at: CGPoint(x: 160, y: y), radius: 8, timeMS: 60 + Double(step) * 16, onObject: false)
            }
            // Whatever the model says about the second finger, a finger's stroke gets no held finger.
            XCTAssertFalse(InkPageView.allowsHeldFinger(strokeIsFinger: true, externalPen: false), "\(type(of: model))")
        }
    }

    /// The pen's stroke still gets its held finger, from Apple Pencil or from the zoom window's pen.
    func testThePensStrokeKeepsItsHeldFinger() {
        XCTAssertTrue(InkPageView.allowsHeldFinger(strokeIsFinger: false, externalPen: false))
        XCTAssertTrue(InkPageView.allowsHeldFinger(strokeIsFinger: false, externalPen: true))
        XCTAssertTrue(InkPageView.allowsHeldFinger(strokeIsFinger: true, externalPen: true))
    }

    /// Ali (#182): "every time I want to scroll, it says straight line and touches the page". A finger starts a
    /// scroll and has moved 6 pt (under the model's 10 pt, so the model may still call it resting); then the pen
    /// lands. The canvas gives it no held finger (no chip, no straight line) and the pen leaves the scroll going.
    func testAPenLandingWhileAFingerScrollsIsNoStraightLine() {
        for model in models() {
            model.setRules(PageTouchRules())
            _ = model.touch(id: 1, pointer: .finger, phase: .down, at: CGPoint(x: 200, y: 400), radius: 8, timeMS: 0, onObject: false)
            _ = model.touch(id: 1, pointer: .finger, phase: .move, at: CGPoint(x: 200, y: 397), radius: 8, timeMS: 16, onObject: false)
            _ = model.touch(id: 1, pointer: .finger, phase: .move, at: CGPoint(x: 200, y: 394), radius: 8, timeMS: 32, onObject: false)
            _ = model.touch(id: 2, pointer: .pen, phase: .down, at: CGPoint(x: 400, y: 300), radius: nil, timeMS: 40, onObject: false)
            // Whatever the model says about finger 1, a scroll under way gives the pen no held finger.
            let scrolling = InkPageView.scrollUnderway(.changed)
            XCTAssertTrue(scrolling)
            XCTAssertFalse(InkPageView.allowsHeldFinger(strokeIsFinger: false, externalPen: false, scrolling: scrolling),
                           "\(type(of: model))")
            XCTAssertFalse(InkPageView.penWrites(scrolling: scrolling), "the pen stopped the scroll and drew")
        }
        // No scroll: the pen writes, and a finger resting beside it still gives its held finger.
        XCTAssertFalse(InkPageView.scrollUnderway(.possible))
        XCTAssertFalse(InkPageView.scrollUnderway(.ended))
        XCTAssertTrue(InkPageView.penWrites(scrolling: false))
        XCTAssertTrue(InkPageView.allowsHeldFinger(strokeIsFinger: false, externalPen: false, scrolling: false))
    }

    /// With finger drawing on, a second finger just after the first one's stroke began makes the two a scroll or
    /// pinch: the first stroke is taken back, so no mark is left. Later, it is a finger beside a stroke.
    func testASecondFingerSoonAfterTakesTheFirstFingersStrokeBack() {
        XCTAssertTrue(InkPageView.secondFingerCancelsStroke(strokeIsFinger: true, landingIsFinger: true, sinceStroke: 0.06))
        XCTAssertTrue(InkPageView.secondFingerCancelsStroke(strokeIsFinger: true, landingIsFinger: true, sinceStroke: 0.2))
        XCTAssertFalse(InkPageView.secondFingerCancelsStroke(strokeIsFinger: true, landingIsFinger: true, sinceStroke: 0.4),
                       "a finger landing long after the stroke began took it back")
        XCTAssertFalse(InkPageView.secondFingerCancelsStroke(strokeIsFinger: false, landingIsFinger: true, sinceStroke: 0.06),
                       "a finger beside the pen's stroke took the pen's ink back")
        XCTAssertFalse(InkPageView.secondFingerCancelsStroke(strokeIsFinger: true, landingIsFinger: false, sinceStroke: 0.06),
                       "the pen landing took a finger's stroke back")
    }

    // MARK: Ali's iPad test, 2 Dec: Straight line stayed on

    /// A right hand writes and its palm rests beside the pen with a small contact: that is the palm, never the held
    /// finger. A finger on the other side still holds; a left hand mirrors the side; with no hand no side counts.
    func testTheWritingHandsPalmIsNeverTheHeldFinger() {
        for model in models() {
            var rules = PageTouchRules()
            rules.writingHand = .right
            model.setRules(rules)
            _ = model.touch(id: 1, pointer: .pen, phase: .down, at: CGPoint(x: 400, y: 400), radius: nil, timeMS: 0, onObject: false)
            let palm = model.touch(id: 2, pointer: .finger, phase: .down, at: CGPoint(x: 520, y: 470), radius: 8, timeMS: 50, onObject: false)
            XCTAssertEqual(palm, .palm, "\(type(of: model))")
            XCTAssertNil(model.heldFinger, "\(type(of: model))")
            let held = model.touch(id: 3, pointer: .finger, phase: .down, at: CGPoint(x: 150, y: 400), radius: 8, timeMS: 60, onObject: false)
            XCTAssertEqual(held, .heldFinger, "\(type(of: model))")
        }
        for model in models() {
            var rules = PageTouchRules()
            rules.writingHand = .left
            model.setRules(rules)
            // The left hand's palm rests first, then the pen lands to its right.
            _ = model.touch(id: 1, pointer: .finger, phase: .down, at: CGPoint(x: 200, y: 500), radius: 8, timeMS: 0, onObject: false)
            _ = model.touch(id: 2, pointer: .pen, phase: .down, at: CGPoint(x: 400, y: 400), radius: nil, timeMS: 300, onObject: false)
            XCTAssertNil(model.heldFinger, "the left hand's palm became the held finger, \(type(of: model))")
        }
        for model in models() {
            // No hand set: the palm area is on both sides of the pen; a finger far from the pen still holds.
            model.setRules(PageTouchRules())
            _ = model.touch(id: 1, pointer: .pen, phase: .down, at: CGPoint(x: 500, y: 300), radius: nil, timeMS: 0, onObject: false)
            let palm = model.touch(id: 2, pointer: .finger, phase: .down, at: CGPoint(x: 380, y: 400), radius: 8, timeMS: 50, onObject: false)
            XCTAssertEqual(palm, .palm, "a left hand that never said so, \(type(of: model))")
            let held = model.touch(id: 3, pointer: .finger, phase: .down, at: CGPoint(x: 100, y: 600), radius: 8, timeMS: 60, onObject: false)
            XCTAssertEqual(held, .heldFinger, "a finger far from the pen, \(type(of: model))")
        }
        for model in models() {
            // The little finger curls in just past the tip; the pen near the left margin with the other hand far
            // to the right still holds.
            var rules = PageTouchRules()
            rules.writingHand = .right
            model.setRules(rules)
            _ = model.touch(id: 1, pointer: .pen, phase: .down, at: CGPoint(x: 300, y: 300), radius: nil, timeMS: 0, onObject: false)
            XCTAssertEqual(model.touch(id: 2, pointer: .finger, phase: .down, at: CGPoint(x: 295, y: 380), radius: 8, timeMS: 20, onObject: false),
                           .palm, "\(type(of: model))")
            _ = model.touch(id: 1, pointer: .pen, phase: .up, at: CGPoint(x: 300, y: 300), radius: nil, timeMS: 30, onObject: false)
            _ = model.touch(id: 2, pointer: .finger, phase: .up, at: CGPoint(x: 295, y: 380), radius: 8, timeMS: 30, onObject: false)
            _ = model.touch(id: 3, pointer: .pen, phase: .down, at: CGPoint(x: 60, y: 300), radius: nil, timeMS: 2000, onObject: false)
            XCTAssertEqual(model.touch(id: 4, pointer: .finger, phase: .down, at: CGPoint(x: 500, y: 350), radius: 8, timeMS: 2020, onObject: false),
                           .heldFinger, "\(type(of: model))")
        }
    }

    /// The page passes no hand while none was chosen: a left hand that never said so rests its small palm 60 pt left
    /// of the tip, and that is never the held finger.
    @MainActor
    func testWithNoHandChosenTheLeftHandsPalmIsNoHeldFinger() {
        XCTAssertNil(InkPageView.palmSide(for: nil), "not set was sent as a hand")
        XCTAssertEqual(InkPageView.palmSide(for: .left), .left)
        for model in models() {
            var rules = PageTouchRules()
            rules.writingHand = InkPageView.palmSide(for: nil)
            model.setRules(rules)
            _ = model.touch(id: 1, pointer: .pen, phase: .down, at: CGPoint(x: 500, y: 300), radius: nil, timeMS: 0, onObject: false)
            let palm = model.touch(id: 2, pointer: .finger, phase: .down, at: CGPoint(x: 440, y: 330), radius: 8, timeMS: 40, onObject: false)
            XCTAssertEqual(palm, .palm, "\(type(of: model))")
            XCTAssertNil(model.heldFinger, "\(type(of: model))")
        }
    }

    /// No hand chosen and a finger level with the pen: that is the other hand's (on a phone it can't be far away).
    func testWithNoHandChosenAFingerLevelWithThePenStillHolds() {
        for model in models() {
            model.setRules(PageTouchRules())
            _ = model.touch(id: 1, pointer: .finger, phase: .down, at: CGPoint(x: 49, y: 320), radius: 4, timeMS: 0, onObject: false)
            _ = model.touch(id: 2, pointer: .pen, phase: .down, at: CGPoint(x: 156, y: 320), radius: nil, timeMS: 80, onObject: false)
            XCTAssertNotNil(model.heldFinger, "\(type(of: model))")
        }
    }

    /// #182: fingers scroll and the pen grazes the glass next to them: they stay a scroll, so the scroll goes on
    /// once the pen lifts.
    func testAPenGrazingTheGlassDuringAScrollNeverFreezesIt() {
        for model in models() {
            var rules = PageTouchRules()
            rules.writingHand = .right
            model.setRules(rules)
            _ = model.touch(id: 1, pointer: .finger, phase: .down, at: CGPoint(x: 400, y: 500), radius: 8, timeMS: 0, onObject: false)
            for (k, y) in [470.0, 440.0].enumerated() {
                _ = model.touch(id: 1, pointer: .finger, phase: .move, at: CGPoint(x: 400, y: y), radius: 8, timeMS: 40 + Double(k) * 30, onObject: false)
            }
            _ = model.touch(id: 2, pointer: .pen, phase: .down, at: CGPoint(x: 380, y: 400), radius: nil, timeMS: 80, onObject: false)
            _ = model.touch(id: 2, pointer: .pen, phase: .up, at: CGPoint(x: 381, y: 400), radius: nil, timeMS: 100, onObject: false)
            let still = model.touch(id: 1, pointer: .finger, phase: .move, at: CGPoint(x: 400, y: 410), radius: 8, timeMS: 110, onObject: false)
            XCTAssertEqual(still, .scroll, "\(type(of: model))")
            XCTAssertFalse(model.scrollBlocked(atMS: 100 + 301), "the scroll froze, \(type(of: model))")
        }
    }

    /// A tap on the chip lets the held finger go: it is a palm until it lifts, and the next stroke is normal.
    func testAHeldFingerLetsGo() {
        for model in models() {
            model.setRules(PageTouchRules())
            _ = model.touch(id: 1, pointer: .finger, phase: .down, at: CGPoint(x: 100, y: 100), radius: 8, timeMS: 0, onObject: false)
            _ = model.touch(id: 2, pointer: .pen, phase: .down, at: CGPoint(x: 400, y: 400), radius: nil, timeMS: 200, onObject: false)
            XCTAssertNotNil(model.heldFinger, "\(type(of: model))")
            XCTAssertTrue(model.letGoHeldFinger(atMS: 300), "\(type(of: model))")
            XCTAssertNil(model.heldFinger, "\(type(of: model))")
            XCTAssertFalse(model.letGoHeldFinger(atMS: 310), "\(type(of: model))")
            XCTAssertEqual(Set(model.downIDs), [1, 2], "\(type(of: model))")
        }
    }

    /// The end of the held finger's touch never reached the page: the next touch drops it, so the chip goes and the
    /// strokes are no longer straight. The zoom window's pen, which has no UITouch, is kept.
    @MainActor
    func testAHeldFingerWhoseEndNeverCameIsDropped() {
        let state = PageTouchState()
        state.model.setRules(PageTouchRules())
        let finger = FakeTouch(phase: .stationary, window: UIWindow(), time: 1, at: CGPoint(x: 100, y: 100))
        let id = state.id(for: finger)
        _ = state.model.touch(id: id, pointer: .finger, phase: .down, at: CGPoint(x: 100, y: 100), radius: 8, timeMS: 1000, onObject: false)
        _ = state.model.touch(id: 4242, pointer: .pen, phase: .down, at: CGPoint(x: 400, y: 400), radius: nil, timeMS: 1200, onObject: false)
        state.behavior = .straightLine
        XCTAssertTrue(state.isHeld)
        // Still in the window and in the event: kept.
        XCTAssertEqual(state.dropLostTouches(alive: [finger], now: 5, keep: [4242]), 0)
        XCTAssertTrue(state.isHeld)
        // Its window is gone (the end never came): dropped; the pen without a UITouch stays.
        finger.fakeWindow = nil
        XCTAssertEqual(state.dropLostTouches(alive: [], now: 5, keep: [4242]), 1)
        XCTAssertFalse(state.isHeld)
        XCTAssertEqual(state.behavior, .nothing)
        XCTAssertEqual(state.model.downIDs, [4242])
    }

    /// A quick tap whose end a tap recognizer holds back (about 0.3 s), then the pen: the ended touch is kept, so the
    /// tap still reaches the page. An end older than a second is no longer on its way.
    @MainActor
    func testAnEndStillOnItsWayIsKept() {
        let window = UIWindow()
        let tap = FakeTouch(phase: .ended, window: window, time: 10, at: .zero)
        XCTAssertFalse(PageTouchState.isLost(tap, alive: [], now: 10.3), "a late end was dropped")
        XCTAssertFalse(PageTouchState.isLost(tap, alive: nil, now: 10.9))
        XCTAssertTrue(PageTouchState.isLost(tap, alive: [], now: 11.5), "an old end stayed")
        tap.fakePhase = .cancelled
        XCTAssertFalse(PageTouchState.isLost(tap, alive: [], now: 10.3))
        // A live touch stays while it is in its window and in the event.
        let live = FakeTouch(phase: .moved, window: window, time: 10, at: .zero)
        XCTAssertFalse(PageTouchState.isLost(live, alive: [live], now: 20))
        XCTAssertFalse(PageTouchState.isLost(live, alive: nil, now: 20))
        XCTAssertTrue(PageTouchState.isLost(live, alive: [], now: 20), "not in the event")
        live.fakeWindow = nil
        XCTAssertTrue(PageTouchState.isLost(live, alive: [live], now: 20), "out of its window")
        XCTAssertTrue(PageTouchState.isLost(nil, alive: nil, now: 20), "released by UIKit")
    }

    /// Only a short, still touch is a tap on the chip; a scroll or a long rest that lifts there is not.
    @MainActor
    func testOnlyAShortStillTouchTapsTheChip() {
        let state = PageTouchState()
        let touch = FakeTouch(phase: .began, window: UIWindow(), time: 3, at: CGPoint(x: 200, y: 200))
        _ = state.id(for: touch)
        XCTAssertTrue(state.wasTap(touch, at: CGPoint(x: 203, y: 201), time: 3.2))
        XCTAssertFalse(state.wasTap(touch, at: CGPoint(x: 240, y: 200), time: 3.2), "a scroll")
        XCTAssertFalse(state.wasTap(touch, at: CGPoint(x: 200, y: 200), time: 3.8), "a long rest")
        let other = FakeTouch(phase: .began, window: UIWindow(), time: 3, at: .zero)
        XCTAssertFalse(state.wasTap(other, at: .zero, time: 3.1), "a touch the page doesn't know")
    }

    /// Leaving the app resets a page with no stroke under way.
    @MainActor
    func testResetForgetsTheHeldFinger() {
        let state = PageTouchState()
        _ = state.model.touch(id: 1, pointer: .finger, phase: .down, at: CGPoint(x: 100, y: 100), radius: 8, timeMS: 0, onObject: false)
        _ = state.model.touch(id: 2, pointer: .pen, phase: .down, at: CGPoint(x: 400, y: 400), radius: nil, timeMS: 200, onObject: false)
        state.heldTool = .eraser
        XCTAssertTrue(state.isHeld)
        state.reset()
        XCTAssertFalse(state.isHeld)
        XCTAssertNil(state.heldTool)
        XCTAssertTrue(state.model.downIDs.isEmpty)
    }
}

/// A touch with the phase, window, time and place a test gives it.
private final class FakeTouch: UITouch {
    var fakePhase: UITouch.Phase
    var fakeWindow: UIWindow?
    let fakeTime: TimeInterval
    let fakePoint: CGPoint

    init(phase: UITouch.Phase, window: UIWindow?, time: TimeInterval, at point: CGPoint) {
        fakePhase = phase
        fakeWindow = window
        fakeTime = time
        fakePoint = point
        super.init()
    }

    override var phase: UITouch.Phase { fakePhase }
    override var window: UIWindow? { fakeWindow }
    override var timestamp: TimeInterval { fakeTime }
    override var type: UITouch.TouchType { .direct }
    override func location(in view: UIView?) -> CGPoint { fakePoint }
}
