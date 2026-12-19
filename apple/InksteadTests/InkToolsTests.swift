// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// M10 on the iPad: finger modifiers (PEN-31), fill within lines (PEN-32)
/// and live math (AUD-21).
final class InkToolsTests: XCTestCase {
    // MARK: Without the core

    func testTheRuleGivesEachToolItsSecondBehavior() {
        let s = FingerModifierSettings()
        XCTAssertEqual(s.behavior(for: .pen(.highlighter), fingerDrawing: false, readMode: false), .fill)
        XCTAssertEqual(s.behavior(for: .pen(.fountain), fingerDrawing: false, readMode: false), .straightLine)
        XCTAssertEqual(s.behavior(for: .eraser, fingerDrawing: false, readMode: false), .otherEraser)
        XCTAssertEqual(s.behavior(for: .lasso, fingerDrawing: false, readMode: false), .addToSelection)
        XCTAssertEqual(s.behavior(for: .shape, fingerDrawing: false, readMode: false), .keepProportions)
        XCTAssertEqual(s.behavior(for: .pen(.tape), fingerDrawing: false, readMode: false), .nothing)
        XCTAssertEqual(s.behavior(for: .text, fingerDrawing: false, readMode: false), .nothing)
        // Off while fingers draw, in read mode, or with the switch off.
        XCTAssertEqual(s.behavior(for: .pen(.highlighter), fingerDrawing: true, readMode: false), .nothing)
        XCTAssertEqual(s.behavior(for: .pen(.highlighter), fingerDrawing: false, readMode: true), .nothing)
        XCTAssertEqual(FingerModifierSettings(enabled: false).behavior(for: .eraser, fingerDrawing: false, readMode: false), .nothing)
        for group in FingerToolGroup.allCases {
            XCTAssertEqual(group.choices.last, .nothing, "Nothing is last for \(group)")
        }
        // A choice a tool can't make is ignored.
        var t = s
        t[.pen] = .fill
        XCTAssertEqual(t[.pen], .straightLine)
    }

    /// Object taps (#193), the same with the core and the stub.
    func testAQuickTapOnAnObjectIsAnObjectTap() {
        let model = PageTouches.makeModel()
        model.setRules(PageTouchRules())
        func touch(_ id: UInt64, _ pointer: PageTouchPointer, _ phase: PageTouchPhase, _ x: CGFloat, _ t: Double,
                   onObject: Bool = true) -> PageTouchMeaning {
            model.touch(id: id, pointer: pointer, phase: phase, at: CGPoint(x: x, y: 500),
                        radius: pointer == .finger ? 12 : nil, timeMS: t, onObject: onObject)
        }
        // A finger tap acts on the object; a drag on it still scrolls.
        XCTAssertEqual(touch(1, .finger, .down, 300, 0), .scroll)
        XCTAssertEqual(touch(1, .finger, .up, 302, 80), .objectTap)
        XCTAssertEqual(touch(2, .finger, .down, 300, 1000), .scroll)
        XCTAssertEqual(touch(2, .finger, .move, 300, 1020), .scroll)
        XCTAssertEqual(touch(2, .finger, .move, 360, 1040), .scroll)
        XCTAssertEqual(touch(2, .finger, .up, 360, 1060), .scroll)
        // Beside objects, or slow, it is no tap.
        XCTAssertEqual(touch(3, .finger, .down, 300, 2000, onObject: false), .scroll)
        XCTAssertEqual(touch(3, .finger, .up, 300, 2050), .scroll)
        XCTAssertEqual(touch(4, .finger, .down, 300, 3000), .scroll)
        XCTAssertEqual(touch(4, .finger, .up, 300, 3900), .scroll)
        // Two fingers tapping are a gesture.
        XCTAssertEqual(touch(5, .finger, .down, 300, 5000), .scroll)
        XCTAssertEqual(touch(6, .finger, .down, 400, 5010), .scroll)
        XCTAssertEqual(touch(5, .finger, .up, 300, 5060), .scroll)
        XCTAssertEqual(touch(6, .finger, .up, 400, 5070), .scroll)
        // The pen: a tap toggles, a short dash draws.
        XCTAssertEqual(touch(7, .pen, .down, 300, 6000), .drawingStroke)
        XCTAssertEqual(touch(7, .pen, .up, 301, 6040), .objectTap)
        XCTAssertEqual(touch(8, .pen, .down, 300, 7000), .drawingStroke)
        XCTAssertEqual(touch(8, .pen, .move, 308, 7020), .drawingStroke)
        XCTAssertEqual(touch(8, .pen, .up, 308, 7040), .drawingStroke)
        // In read mode the pen scrolls, and still taps objects.
        var rules = PageTouchRules()
        rules.readMode = true
        model.setRules(rules)
        XCTAssertEqual(touch(9, .pen, .down, 300, 9000, onObject: false), .scroll)
        XCTAssertEqual(touch(9, .pen, .move, 300, 9020), .scroll)
        XCTAssertFalse(model.scrollBlocked(atMS: 9030))
        XCTAssertEqual(touch(9, .pen, .up, 300, 9040), .scroll)
        XCTAssertEqual(touch(10, .pen, .down, 300, 10000), .scroll)
        XCTAssertEqual(touch(10, .pen, .up, 300, 10040), .objectTap)
    }

    /// A click with a mouse or trackpad is the mouse, which draws (#197).
    func testAPointerClickIsTheMouse() {
        XCTAssertEqual(InkPageView.pointer(of: .indirectPointer), .mouse)
        XCTAssertEqual(InkPageView.pointer(of: .pencil), .pen)
        XCTAssertEqual(InkPageView.pointer(of: .direct), .finger)
        let model = PageTouches.makeModel()
        model.setRules(PageTouchRules())
        XCTAssertEqual(model.touch(id: 1, pointer: .mouse, phase: .down, at: CGPoint(x: 100, y: 100), radius: nil, timeMS: 0, onObject: false), .drawingStroke)
        XCTAssertFalse(model.scrollBlocked(atMS: 10), "a mouse never holds up a trackpad scroll")
        var rules = PageTouchRules()
        rules.readMode = true
        model.setRules(rules)
        XCTAssertEqual(model.touch(id: 2, pointer: .mouse, phase: .down, at: CGPoint(x: 100, y: 100), radius: nil, timeMS: 100, onObject: false), .scroll)
    }

    /// Hold to shape (#196), the same with the core and the stub.
    func testADrawingStrokeThatRestsBecomesAShapeAndAScrollNever() {
        let model = PageTouches.makeModel()
        var rules = PageTouchRules()
        rules.holdToShape = .long
        model.setRules(rules)
        func touch(_ id: UInt64, _ pointer: PageTouchPointer, _ phase: PageTouchPhase, _ x: CGFloat, _ t: Double) {
            _ = model.touch(id: id, pointer: pointer, phase: phase, at: CGPoint(x: x, y: 300),
                            radius: pointer == .finger ? 12 : nil, timeMS: t, onObject: false)
        }
        touch(1, .pen, .down, 100, 0)
        XCTAssertEqual(model.shapeHoldIn(atMS: 10), 1000, "a stroke that went nowhere waits")
        touch(1, .pen, .move, 200, 100)
        touch(1, .pen, .move, 201, 200)
        XCTAssertEqual(model.shapeHoldIn(atMS: 600), 500)
        XCTAssertEqual(model.shapeHoldIn(atMS: 1100), 0)
        touch(1, .pen, .up, 201, 1200)
        XCTAssertNil(model.shapeHoldIn(atMS: 1300))
        // A scroll that pauses never becomes a shape.
        touch(2, .finger, .down, 300, 5000)
        touch(2, .finger, .move, 400, 5100)
        XCTAssertNil(model.shapeHoldIn(atMS: 9000))
        touch(2, .finger, .up, 400, 9100)
        // Off.
        rules.holdToShape = .off
        model.setRules(rules)
        touch(3, .pen, .down, 100, 20000)
        touch(3, .pen, .move, 200, 20100)
        XCTAssertNil(model.shapeHoldIn(atMS: 30000))
    }

    func testHoldToShapeKeepsAnOldSwitchedOffSetting() {
        let defaults = UserDefaults(suiteName: "hold-\(UUID().uuidString)")!
        XCTAssertEqual(CanvasSettings(defaults: defaults).holdToShape, .short)
        defaults.set(false, forKey: "canvas.holdForShape")
        XCTAssertEqual(CanvasSettings(defaults: defaults).holdToShape, .off)
        let settings = CanvasSettings(defaults: defaults)
        settings.holdToShape = .long
        XCTAssertEqual(CanvasSettings(defaults: defaults).holdToShape, .long)
    }

    /// Long press (#194), the same with the core and the stub.
    func testAStillFingerBecomesALongPress() {
        let model = PageTouches.makeModel()
        model.setRules(PageTouchRules())
        func touch(_ id: UInt64, _ phase: PageTouchPhase, _ y: CGFloat, _ t: Double) -> PageTouchMeaning {
            model.touch(id: id, pointer: .finger, phase: phase, at: CGPoint(x: 300, y: y), radius: 12, timeMS: t, onObject: false)
        }
        XCTAssertEqual(touch(1, .down, 300, 0), .scroll)
        XCTAssertFalse(model.longPress(atMS: 400))
        XCTAssertTrue(model.longPress(atMS: 520))
        XCTAssertTrue(model.scrollBlocked(atMS: 530))
        // It never scrolls afterwards.
        XCTAssertEqual(touch(1, .move, 200, 600), .longPress)
        XCTAssertEqual(touch(1, .up, 200, 620), .longPress)
        // A finger that moved is no long press.
        XCTAssertEqual(touch(2, .down, 300, 1000), .scroll)
        XCTAssertEqual(touch(2, .move, 340, 1100), .scroll)
        XCTAssertEqual(touch(2, .move, 300, 1200), .scroll)
        XCTAssertFalse(model.longPress(atMS: 1600))
    }

    /// A finger that settles a moment before the press time (a 3 pt move at 450 ms) is not resting yet
    /// when the press recognizer fires at 550 ms. The page asks the core again every 60 ms until 1 s, as
    /// Android does, so it still becomes a long press; asked once it never did (iOS and HarmonyOS).
    func testAFingerThatSettlesLateStillBecomesALongPressWhenAskedAgain() {
        func press(settlingAt settle: Double, dy: CGFloat) -> (once: Bool, polled: Bool) {
            func run(polling: Bool) -> Bool {
                let model = PageTouches.makeModel()
                model.setRules(PageTouchRules())
                _ = model.touch(id: 1, pointer: .finger, phase: .down, at: CGPoint(x: 300, y: 300), radius: 12, timeMS: 0, onObject: false)
                _ = model.touch(id: 1, pointer: .finger, phase: .move, at: CGPoint(x: 300, y: 300 + dy), radius: 12, timeMS: settle, onObject: false)
                var t = 550.0
                if model.longPress(atMS: t) { return true }
                guard polling else { return false }
                while true {
                    t += PageTouches.longPressPollMS
                    guard PageTouches.asksLongPressAgain(sinceDownMS: t) else { return false }
                    if model.longPress(atMS: t) { return true }
                }
            }
            return (run(polling: false), run(polling: true))
        }
        let settled = press(settlingAt: 450, dy: 3)
        XCTAssertFalse(settled.once, "the core does not count a finger that moved 100 ms ago as resting")
        XCTAssertTrue(settled.polled, "asked again, the settled finger is a long press")
        // Asking again never makes a finger that went away a long press.
        let moved = press(settlingAt: 450, dy: 40)
        XCTAssertFalse(moved.polled)
        XCTAssertFalse(PageTouches.asksLongPressAgain(sinceDownMS: 1000))
    }

    /// #247: a scroll that starts slowly, or after a slight hold, scrolls: no long press, and a
    /// finger on its way is not the held finger when the pen lands (no Straight line chip). The
    /// same with the core and the stub.
    func testASlowStartOrASlightHoldScrollsAndIsNeitherALongPressNorHeld() {
        func creep(_ model: PageTouchModel, from: Double, to: Double, pt: CGFloat, y: CGFloat) -> (meanings: [PageTouchMeaning], pressed: Bool) {
            var meanings: [PageTouchMeaning] = []
            var pressed = false
            var t = from
            var dy: CGFloat = 0
            while t + 50 <= to {
                t += 50
                dy += pt
                meanings.append(model.touch(id: 1, pointer: .finger, phase: .move, at: CGPoint(x: 300, y: y - dy), radius: 12, timeMS: t, onObject: false))
                if t >= 500 { pressed = model.longPress(atMS: t + 5) || pressed }
            }
            return (meanings, pressed)
        }
        // A slow start.
        var model = PageTouches.makeModel()
        model.setRules(PageTouchRules())
        _ = model.touch(id: 1, pointer: .finger, phase: .down, at: CGPoint(x: 300, y: 500), radius: 12, timeMS: 0, onObject: true)
        var run = creep(model, from: 0, to: 900, pt: 0.75, y: 500)
        XCTAssertFalse(run.pressed, "a slow start became a long press")
        XCTAssertTrue(run.meanings.allSatisfy { $0 == .scroll }, "\(run.meanings)")
        // A slight hold, then a slow start.
        model = PageTouches.makeModel()
        model.setRules(PageTouchRules())
        _ = model.touch(id: 1, pointer: .finger, phase: .down, at: CGPoint(x: 300, y: 500), radius: 12, timeMS: 0, onObject: true)
        _ = model.touch(id: 1, pointer: .finger, phase: .move, at: CGPoint(x: 300.5, y: 500), radius: 12, timeMS: 120, onObject: false)
        run = creep(model, from: 300, to: 1100, pt: 0.75, y: 500)
        XCTAssertFalse(run.pressed, "a slight hold then a slow start became a long press")
        XCTAssertTrue(run.meanings.allSatisfy { $0 == .scroll }, "\(run.meanings)")
        // A finger on its way when the pen lands.
        model = PageTouches.makeModel()
        model.setRules(PageTouchRules())
        _ = model.touch(id: 1, pointer: .finger, phase: .down, at: CGPoint(x: 300, y: 600), radius: 12, timeMS: 0, onObject: false)
        _ = creep(model, from: 0, to: 200, pt: 1.25, y: 600)
        XCTAssertEqual(model.touch(id: 2, pointer: .pen, phase: .down, at: CGPoint(x: 100, y: 100), radius: nil, timeMS: 205, onObject: false), .drawingStroke)
        XCTAssertEqual(model.touch(id: 1, pointer: .finger, phase: .move, at: CGPoint(x: 300, y: 594), radius: 12, timeMS: 215, onObject: false), .scroll)
        XCTAssertNil(model.heldFinger, "the scrolling finger became the held finger")
    }

    func testAFingerOnItsOwnScrollsAndAStillOneWhileThePenWritesIsHeld() {
        let model = PageTouches.makeModel()
        model.setRules(PageTouchRules())
        func touch(_ id: UInt64, _ pointer: PageTouchPointer, _ phase: PageTouchPhase, _ x: CGFloat, _ y: CGFloat, _ t: Double) -> PageTouchMeaning {
            model.touch(id: id, pointer: pointer, phase: phase, at: CGPoint(x: x, y: y), radius: pointer == .finger ? 12 : nil, timeMS: t, onObject: false)
        }
        // A finger alone scrolls and is never held.
        XCTAssertEqual(touch(1, .finger, .down, 300, 500, 0), .scroll)
        XCTAssertEqual(touch(1, .finger, .move, 300, 400, 16), .scroll)
        XCTAssertNil(model.heldFinger)
        XCTAssertFalse(model.scrollBlocked(atMS: 20))
        XCTAssertEqual(touch(1, .finger, .up, 300, 400, 32), .scroll)
        // A still finger while the pen writes is the held finger.
        XCTAssertEqual(touch(2, .pen, .down, 100, 100, 100), .drawingStroke)
        XCTAssertEqual(touch(3, .finger, .down, 400, 600, 110), .heldFinger)
        XCTAssertEqual(model.heldFinger, CGPoint(x: 400, y: 600))
        XCTAssertTrue(model.scrollBlocked(atMS: 120))
        XCTAssertEqual(touch(3, .finger, .move, 404, 603, 130), .heldFinger)
        XCTAssertEqual(touch(2, .pen, .up, 200, 100, 150), .drawingStroke)
        XCTAssertEqual(touch(3, .finger, .up, 404, 603, 160), .heldFinger)
        // Just after the pen lifts a finger is a palm.
        XCTAssertEqual(touch(4, .finger, .down, 300, 300, 200), .palm)
        // A large contact is a palm.
        XCTAssertEqual(model.touch(id: 5, pointer: .finger, phase: .down, at: .zero, radius: 45, timeMS: 1000, onObject: false), .palm)
        XCTAssertEqual(model.touch(id: 5, pointer: .finger, phase: .up, at: .zero, radius: 45, timeMS: 1010, onObject: false), .palm)
        // A finger resting still when the pen lands becomes the held finger.
        XCTAssertEqual(touch(6, .finger, .down, 500, 500, 2000), .scroll)
        XCTAssertEqual(touch(7, .pen, .down, 100, 100, 2400), .drawingStroke)
        XCTAssertEqual(model.heldFinger, CGPoint(x: 500, y: 500))
    }

    func testTapsWaitForThePenAndTheDoubleTapFollowsFingerDrawing() {
        let model = PageTouches.makeModel()
        model.setRules(PageTouchRules())
        XCTAssertEqual(model.tap(fingers: 2, taps: 1, startMS: 0, endMS: 0), .undo)
        XCTAssertEqual(model.tap(fingers: 3, taps: 1, startMS: 0, endMS: 0), .redo)
        XCTAssertEqual(model.doubleTapFingers, 1)
        XCTAssertEqual(model.tap(fingers: 1, taps: 2, startMS: 0, endMS: 0), .switchZoom)
        // While the pen writes, a tap with the hand does nothing.
        _ = model.touch(id: 1, pointer: .pen, phase: .down, at: .zero, radius: nil, timeMS: 100, onObject: false)
        XCTAssertEqual(model.tap(fingers: 2, taps: 1, startMS: 150, endMS: 150), .nothing)
        _ = model.touch(id: 1, pointer: .pen, phase: .up, at: .zero, radius: nil, timeMS: 200, onObject: false)
        XCTAssertEqual(model.tap(fingers: 2, taps: 1, startMS: 250, endMS: 250), .nothing)
        // A tap that began while the pen wrote does nothing either.
        XCTAssertEqual(model.tap(fingers: 2, taps: 1, startMS: 150, endMS: 700), .nothing)
        XCTAssertEqual(model.tap(fingers: 2, taps: 1, startMS: 600, endMS: 600), .undo)
        // Finger drawing: two fingers double tap; the switch turns undo off.
        model.setRules(PageTouchRules(fingerDrawing: true, undoTap: false))
        XCTAssertEqual(model.doubleTapFingers, 2)
        XCTAssertEqual(model.tap(fingers: 2, taps: 2, startMS: 600, endMS: 600), .switchZoom)
        XCTAssertEqual(model.tap(fingers: 2, taps: 1, startMS: 600, endMS: 600), .nothing)
        model.setWhiteboard(true)
        XCTAssertEqual(model.tap(fingers: 2, taps: 2, startMS: 600, endMS: 600), .fitEverything)
        // Page width and back.
        XCTAssertEqual(model.switchZoom(current: 2.5, pageWidth: 1), 1)
        XCTAssertEqual(model.switchZoom(current: 1, pageWidth: 1), 2.5)
    }

    func testZoomStaysBetweenTheLimits() {
        let model = PageTouches.makeModel()
        XCTAssertEqual(model.zoomLimits(pageWidth: 1.2, wholePage: nil), 0.6...4.8)
        // Side by side the whole page stays within reach (#199).
        XCTAssertEqual(model.zoomLimits(pageWidth: 1.2, wholePage: 0.5), 0.5...4.8)
        model.setWhiteboard(true)
        XCTAssertEqual(model.zoomLimits(pageWidth: 1.2, wholePage: nil), 0.1...8)
    }

    func testStraightLinesSnapToFifteenDegrees() {
        let end = InkTools.snapStraight(from: .zero, to: CGPoint(x: 100, y: 27))
        XCTAssertEqual(atan2(end.y, end.x) * 180 / .pi, 15, accuracy: 1e-6)
        XCTAssertEqual(InkTools.snapStraight(from: .zero, to: CGPoint(x: 100, y: 3)).y, 0)
    }

    /// Held finger T4: a finger landing mid-stroke straightens it from that
    /// sample on; what was drawn before stays.
    func testAFingerLandingMidStrokeSwitchesFromThatSample() {
        let wavy = (0..<40).map { i in
            InkSample(x: 100 + Float(i) * 3, y: 100 + sin(Float(i) * 0.4) * 4, pressure: 0.5, altitude: 1, azimuth: 0.5, tMs: UInt32(i * 8))
        }
        let out = InkTools.straightenFrom(wavy, from: 20)
        XCTAssertEqual(Array(out[...20]), Array(wavy[...20]))
        XCTAssertEqual(out.count, 22)
        // Almost level: snapped flat at the height where the finger landed. With the core linked
        // the samples go through its stored points, which keep 1/100 pt (PEN-16: x and y in
        // hundredths), so the height comes back rounded to 0.01 pt: within half of that.
        XCTAssertEqual(out.last?.y ?? 0, wavy[20].y, accuracy: 0.005)
        XCTAssertEqual(out.last?.tMs, wavy.last?.tMs)
        XCTAssertEqual(InkTools.straightenFrom(wavy, from: 39), wavy)
        XCTAssertEqual(InkTools.straightenFrom(wavy, from: -1), wavy)
    }

    /// Held finger T2: the chip names what will happen (the eraser names its
    /// other mode), and near the edge it moves inward to stay whole.
    @MainActor
    func testTheChipNamesTheBehaviorAndStaysWholeNearTheEdge() {
        let chip = ModifierChipView()
        chip.show(.straightLine, eraser: .precise)
        XCTAssertEqual(chip.accessibilityLabel, CanvasL10n.tr("Straight line"))
        chip.show(.otherEraser, eraser: .precise)
        XCTAssertEqual(chip.accessibilityLabel, CanvasL10n.tr("Whole stroke"))
        chip.show(.otherEraser, eraser: .wholeStroke)
        XCTAssertEqual(chip.accessibilityLabel, CanvasL10n.tr("Precise"))
        chip.show(.addToSelection, eraser: .precise)
        XCTAssertEqual(chip.accessibilityLabel, CanvasL10n.tr("Add to selection"))

        let bounds = CGRect(x: 0, y: 0, width: 820, height: 1100)
        let middle = ModifierChipView.frame(fitting: 140, above: CGPoint(x: 400, y: 500), in: bounds, topInset: 24)
        XCTAssertEqual(middle, CGRect(x: 330, y: 429, width: 140, height: 36))
        let right = ModifierChipView.frame(fitting: 140, above: CGPoint(x: 815, y: 500), in: bounds, topInset: 24)
        XCTAssertEqual(right.maxX, 812)
        let left = ModifierChipView.frame(fitting: 140, above: CGPoint(x: 3, y: 500), in: bounds, topInset: 24)
        XCTAssertEqual(left.minX, 8)
        // No room above the finger: below it.
        let top = ModifierChipView.frame(fitting: 140, above: CGPoint(x: 400, y: 40), in: bounds, topInset: 24)
        XCTAssertGreaterThan(top.minY, 40)
        XCTAssertTrue(bounds.contains(top))
    }

    func testFlatRingsSplitAtNaN() {
        let rings = InkTools.rings([0, 0, 10, 0, 10, 10, .nan, .nan, 2, 2, 4, 2, 4, 4])
        XCTAssertEqual(rings.count, 2)
        XCTAssertEqual(rings[1].first, CGPoint(x: 2, y: 2))
        XCTAssertNotNil(InkTools.path(rings))
    }

    func testAFillObjectIsRecognizedAndPainted() {
        let object = InkObject(id: "o-1", kind: .unknown, layer: "l-main", z: "a0", x: 0, y: 0, w: 10, h: 10, rot: 0,
                               locked: false, json: ##"{"type":"fill","color":"#F2B8A8FF","opacity":0.5}"##,
                               path: [0, 0, 10, 0, 10, 10])
        XCTAssertTrue(object.isFill)
        XCTAssertEqual(object.fillPaint.opacity, 0.5, accuracy: 1e-9)
        XCTAssertEqual(object.fillRings.count, 1)
    }

    // MARK: With the core

    private func coreNotebook() throws -> (LibraryBackend, NotebookBackend, PageBackend, String) {
        try XCTSkipUnless(CoreBridge.isLinked, "needs the core")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-m10-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let root = folder.appendingPathComponent("Library", isDirectory: true)
        let library = try CoreBridge.openLibrary(path: root.path(percentEncoded: false))
        let entry = try library.createNotebook(in: "", title: "Camp trip")
        let notebook = try library.openNotebook(id: try XCTUnwrap(entry.notebookID))
        let pageID = try XCTUnwrap(try notebook.pages().first?.id)
        return (library, notebook, try notebook.openPage(id: pageID), pageID)
    }

    private func line(_ a: CGPoint, _ b: CGPoint) -> [InkSample] {
        (0...20).map { k in
            let t = Float(k) / 20
            return InkSample(x: Float(a.x) + (Float(b.x) - Float(a.x)) * t, y: Float(a.y) + (Float(b.y) - Float(a.y)) * t,
                             pressure: 0.5, altitude: -1, azimuth: .nan, tMs: UInt32(k * 8))
        }
    }

    func testAFillStaysInsideDrawnLinesAndIsKeptUnderTheInk() throws {
        let (_, _, page, _) = try coreNotebook()
        let pen = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1)
        let corners = [CGPoint(x: 100, y: 100), CGPoint(x: 300, y: 100), CGPoint(x: 300, y: 300), CGPoint(x: 100, y: 300)]
        for i in 0..<4 {
            _ = try page.addStroke(style: pen, points: line(corners[i], corners[(i + 1) % 4]))
        }
        let tools = try XCTUnwrap(page as? InkToolsPageBackend)
        let fill = try XCTUnwrap(tools.beginFill(at: CGPoint(x: 150, y: 200), view: CGRect(x: 0, y: 0, width: 595, height: 842),
                                                 widthMM: 12, gapMM: 2))
        XCTAssertTrue(fill.canPaint)
        let rings = fill.add((0...60).map { CGPoint(x: 150 + CGFloat($0) * 5, y: 200) })
        XCTAssertFalse(rings.isEmpty)
        XCTAssertLessThan(rings.flatMap { $0 }.map(\.x).max() ?? 999, 302, "the paint stays inside the box")
        let change = try XCTUnwrap(try tools.commitFill(fill, color: "#F2B8A8FF", opacity: InkTools.fillOpacity))
        let object = try XCTUnwrap(change.addedObjects.first)
        XCTAssertTrue(object.isFill)
        XCTAssertFalse(object.fillRings.isEmpty)
        let strokes = try page.strokes()
        XCTAssertTrue(strokes.allSatisfy { $0.z > object.z }, "the fill sits under the ink")
        XCTAssertTrue(page.canUndo())
    }

    func testFingerModifierAndGapSettingsAreSynced() throws {
        let (library, _, _, _) = try coreNotebook()
        let tools = try XCTUnwrap(library as? InkToolsLibraryBackend)
        XCTAssertEqual(tools.fingerModifiers(), FingerModifierSettings())
        var s = FingerModifierSettings()
        s[.highlighter] = .straightLine
        s[.lasso] = .nothing
        s.enabled = false
        try tools.setFingerModifiers(s)
        XCTAssertEqual(tools.fingerModifiers(), s)
        XCTAssertEqual(tools.fillGapMM(), 2)
        try tools.setFillGapMM(3.5)
        XCTAssertEqual(tools.fillGapMM(), 3.5)
        try tools.setFillGapMM(9)
        XCTAssertEqual(tools.fillGapMM(), 5, "clamped to 5 mm")
    }

    /// Live math T1: turned on where the handwriting can't be read, the app
    /// "Couldn't read the sum": live math on, the reader ran, a sum ends in "=" and no line was made of it.
    func testCouldntReadIsSaidOnlyForAnUnreadSum() {
        var on = LiveMathReading()
        on.on = true
        XCTAssertTrue(LiveMathNotice.couldntRead(text: "12 + 30 =", reading: on))
        XCTAssertFalse(LiveMathNotice.couldntRead(text: "Shopping list", reading: on), "no sum on the page")
        XCTAssertFalse(LiveMathNotice.couldntRead(text: nil, reading: on), "nothing read")
        var off = on
        off.on = false
        XCTAssertFalse(LiveMathNotice.couldntRead(text: "12 + 30 =", reading: off), "live math is off")
    }

    /// The one-time tip (the owner, 27 Nov): a sum ending in "=" written with live math off; once per device, never
    /// with tips off.
    func testTheLiveMathTipWaitsForASumEndingInEquals() throws {
        XCTAssertTrue(LiveMathTip.asksForAnswer("Lab notes\n12 + 30 ="))
        XCTAssertTrue(LiveMathTip.asksForAnswer("2 x 3 ="))
        XCTAssertTrue(LiveMathTip.asksForAnswer("7 · 6 ="))
        XCTAssertFalse(LiveMathTip.asksForAnswer("12 + 30 = 42"), "already answered")
        XCTAssertFalse(LiveMathTip.asksForAnswer("Total ="), "no number")
        XCTAssertFalse(LiveMathTip.asksForAnswer("x = 4 ="), "two equals signs")
        XCTAssertFalse(LiveMathTip.asksForAnswer("Shopping list"))
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "livemath-tip-\(UUID().uuidString)"))
        XCTAssertTrue(LiveMathTip.isDue(tipsOn: true, defaults: defaults))
        XCTAssertFalse(LiveMathTip.isDue(tipsOn: false, defaults: defaults), "tips are off")
        LiveMathTip.markShown(defaults: defaults)
        XCTAssertFalse(LiveMathTip.isDue(tipsOn: true, defaults: defaults), "shown once already")
    }

    /// says so; off, or with a reader, it says nothing.
    @MainActor
    func testTurningLiveMathOnWithoutAReaderSaysSo() {
        XCTAssertNotNil(LiveMathNotice.afterSwitch(to: .page, couldRead: false))
        XCTAssertNotNil(LiveMathNotice.afterSwitch(to: .notebook, couldRead: false))
        XCTAssertNil(LiveMathNotice.afterSwitch(to: .off, couldRead: false))
        XCTAssertNil(LiveMathNotice.afterSwitch(to: .page, couldRead: true))
    }

    /// VoiceOver hears each answer that changed, "?" for a missing name, and
    /// nothing for a hidden answer or a declaration.
    @MainActor
    func testChangedAnswersAreReadOut() {
        // Compares English strings; the library can be left in another language (TestLanguage).
        TestLanguage.pinEnglish(for: self)
        func line(_ n: Int, _ status: String, _ answer: String, shows: Bool = true) -> LiveMathLine {
            LiveMathLine(line: n, text: "", bbox: .zero, name: nil, nameSpan: nil, showsAnswer: shows, status: status,
                         answer: answer, answerAt: .zero, missing: [], loopLines: [], duplicates: [], active: true,
                         uses: [], latex: "", filled: "")
        }
        let reading = LiveMathReading(on: true, lines: [line(0, "ok", "", shows: false), line(1, "ok", "42"),
                                                        line(2, "missing", ""), line(3, "ok", "8")],
                                      changed: [], updated: [0, 1, 2, 3])
        XCTAssertEqual(LiveMathNotice.newAnswers(in: reading, hidden: [3]).count, 2)
        XCTAssertTrue(LiveMathNotice.newAnswers(in: reading, hidden: [3])[0].hasSuffix("42"))
        XCTAssertTrue(LiveMathNotice.newAnswers(in: reading, hidden: [3])[1].hasSuffix("?"))
    }

    /// VoiceOver (and a UI test) reads an answer's element after the page handed it over, so the
    /// page keeps each one. Made anew on every read and kept by nothing, all but the last read as
    /// empty: the first iPad and iPhone gate runs found "Answer 10" and not the 11 drawn above it.
    @MainActor
    func testThePageKeepsEachAnswersElement() throws {
        let view = InkPageView(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        func line(_ n: Int, _ answer: String, y: CGFloat) -> LiveMathLine {
            LiveMathLine(line: n, text: "", bbox: CGRect(x: 72, y: y, width: 220, height: 40), name: nil, nameSpan: nil,
                         showsAnswer: true, status: "ok", answer: answer, answerAt: CGPoint(x: 300, y: y + 20),
                         missing: [], loopLines: [], duplicates: [], active: true, uses: [], latex: "", filled: "")
        }
        view.liveMathLayer.show(LiveMathReading(on: true, lines: [line(1, "11", y: 180), line(2, "10", y: 260)]),
                                hidden: [], flash: false)
        weak var first: UIAccessibilityElement?
        weak var second: UIAccessibilityElement?
        autoreleasepool {
            let elements = view.liveMathElements().compactMap { $0 as? UIAccessibilityElement }
            XCTAssertEqual(elements.count, 2)
            first = elements.first
            second = elements.last
        }
        XCTAssertNotNil(first, "nothing keeps the first answer's element")
        XCTAssertNotNil(second, "nothing keeps the second answer's element")
        XCTAssertTrue(view.liveMathElements().first as AnyObject === first, "a new element on each read")
        XCTAssertEqual(first?.accessibilityLabel, MathL10n.format("Answer %@", "11"))
        XCTAssertEqual(second?.accessibilityLabel, MathL10n.format("Answer %@", "10"))
        // A new reading updates the kept element; a line with no answer any more has none.
        view.liveMathLayer.show(LiveMathReading(on: true, lines: [line(1, "15", y: 180)]), hidden: [], flash: false)
        let now = view.liveMathElements()
        XCTAssertEqual(now.count, 1)
        XCTAssertTrue(now.first as AnyObject === first)
        XCTAssertEqual(first?.accessibilityLabel, MathL10n.format("Answer %@", "15"))
    }

    func testTheLiveMathSwitchHasThreePositions() throws {
        let (_, notebook, page, pageID) = try coreNotebook()
        let tools = try XCTUnwrap(notebook as? InkToolsNotebookBackend)
        XCTAssertEqual(tools.liveMathMode(pageID: pageID), .off)
        XCTAssertFalse(try XCTUnwrap(page as? InkToolsPageBackend).liveMath(settings: InkMathSettings()).on)
        try tools.setLiveMathMode(pageID: pageID, mode: .page)
        XCTAssertEqual(tools.liveMathMode(pageID: pageID), .page)
        try tools.setLiveMathMode(pageID: pageID, mode: .notebook)
        XCTAssertEqual(tools.liveMathMode(pageID: pageID), .notebook)
        XCTAssertTrue(try XCTUnwrap(page as? InkToolsPageBackend).liveMath(settings: InkMathSettings()).on)
        try tools.setLiveMathMode(pageID: pageID, mode: .off)
        XCTAssertEqual(tools.liveMathMode(pageID: pageID), .off)
    }

    func testHandwrittenLinesGetAnswers() throws {
        // Compares English strings; the library can be left in another language (TestLanguage).
        TestLanguage.pinEnglish(for: self)
        let (_, notebook, page, pageID) = try coreNotebook()
        try XCTUnwrap(notebook as? InkToolsNotebookBackend).setLiveMathMode(pageID: pageID, mode: .page)
        let style = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 2.2)
        for (text, y) in [("p = 11", 120.0), ("m = p + 4 =", 220.0)] {
            for row in DemoContent.inkRows(text, at: CGPoint(x: 72, y: y)) {
                _ = try page.addStroke(style: style, points: row)
            }
        }
        try page.save()
        _ = try page.recognizePage()
        let reading = try XCTUnwrap(page as? InkToolsPageBackend).liveMath(settings: InkMathSettings())
        XCTAssertTrue(reading.on)
        try XCTSkipIf(reading.lines.isEmpty, "the text recognizer read nothing on this simulator")
        let declared = reading.lines.first { $0.name == "p" }
        XCTAssertNotNil(declared?.nameSpan, "the name gets its highlight")
        let formula = try XCTUnwrap(reading.lines.first { $0.showsAnswer })
        XCTAssertEqual(formula.status, "ok", formula.text)
        XCTAssertEqual(formula.answer, "15")
        XCTAssertEqual(formula.uses, ["p"])
    }

    func testKeepAsInkPastesStrokesInOneStep() throws {
        let (_, _, page, _) = try coreNotebook()
        let board = try XCTUnwrap(page as? CanvasPageBackend)
        let strokes = LiveMathInk.strokes("33", at: .zero, height: 24, step: 0.9)
        XCTAssertFalse(strokes.isEmpty)
        let fragment = try XCTUnwrap(NotebookEditorModel.fragment(strokes, color: "#4580DBFF", width: 0.9))
        let change = try board.paste(fragment, x: 200, y: 300)
        XCTAssertEqual(change.added.count, strokes.count)
        XCTAssertGreaterThanOrEqual(change.added.compactMap { $0.bbox.minX }.min() ?? 0, 199)
        _ = try page.undo()
        XCTAssertTrue(try page.strokes().isEmpty, "one undo takes the whole answer away")
    }
}
