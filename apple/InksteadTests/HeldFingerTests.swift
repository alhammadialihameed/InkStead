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
            model.setRules(PageTouchRules())
            _ = model.touch(id: 1, pointer: .pen, phase: .down, at: CGPoint(x: 400, y: 400), radius: nil, timeMS: 0, onObject: false)
            let held = model.touch(id: 2, pointer: .finger, phase: .down, at: CGPoint(x: 520, y: 470), radius: 8, timeMS: 50, onObject: false)
            XCTAssertEqual(held, .heldFinger, "with no hand set the side counts for nothing, \(type(of: model))")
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
    func testAHeldFingerWhoseEndNeverCameIsDropped() {
        let state = PageTouchState()
        state.model.setRules(PageTouchRules())
        _ = state.model.touch(id: 41, pointer: .finger, phase: .down, at: CGPoint(x: 100, y: 100), radius: 8, timeMS: 0, onObject: false)
        _ = state.model.touch(id: 42, pointer: .pen, phase: .down, at: CGPoint(x: 400, y: 400), radius: nil, timeMS: 200, onObject: false)
        state.behavior = .straightLine
        XCTAssertTrue(state.isHeld)
        let dropped = state.dropLostTouches(alive: [], keep: [42], atMS: 5000)
        XCTAssertEqual(dropped, 1)
        XCTAssertFalse(state.isHeld)
        XCTAssertEqual(state.behavior, .nothing)
        XCTAssertEqual(state.model.downIDs, [42])
        // A touch UIKit let go of is lost; with no event, only the touch itself decides.
        XCTAssertTrue(PageTouchState.isLost(nil, alive: nil))
        XCTAssertTrue(PageTouchState.isLost(nil, alive: []))
    }

    /// Leaving the app resets a page with no stroke under way.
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
