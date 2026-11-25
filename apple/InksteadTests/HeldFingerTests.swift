// SPDX-License-Identifier: GPL-3.0-or-later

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
            XCTAssertFalse(InkCanvasView.allowsHeldFinger(strokeIsFinger: true, externalPen: false), "\(type(of: model))")
        }
    }

    /// The pen's stroke still gets its held finger, from Apple Pencil or from the zoom window's pen.
    func testThePensStrokeKeepsItsHeldFinger() {
        XCTAssertTrue(InkCanvasView.allowsHeldFinger(strokeIsFinger: false, externalPen: false))
        XCTAssertTrue(InkCanvasView.allowsHeldFinger(strokeIsFinger: false, externalPen: true))
        XCTAssertTrue(InkCanvasView.allowsHeldFinger(strokeIsFinger: true, externalPen: true))
    }
}
