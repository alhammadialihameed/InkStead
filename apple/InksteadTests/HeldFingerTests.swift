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
}
