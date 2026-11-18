// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The ruler in the iPad editor (docs/spec/tools/ruler.md): a stroke along its edge is kept as a
/// ruled line with its length shown (T1), and one finger moves it without drawing (T4). The
/// simulator has no Apple Pencil, so fingers draw (PEN-04 "always"). A palm can't be made in
/// XCUITest; `RulerTests.testAPalmDoesNotMoveTheRuler` checks that rule.
final class RulerUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func openRuler(fingerDrawing: String = "always") throws -> (XCUIApplication, XCUIElement, XCUIElement) {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", fingerDrawing]
        app.launchArguments += UITestLaunch.fresh()
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        app.buttons["tool.more"].firstMatch.tap()
        let tile = app.buttons["aid.ruler"].firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "no Ruler in More tools")
        tile.tap()
        let ruler = app.otherElements["editor.ruler"].firstMatch
        XCTAssertTrue(ruler.waitForExistence(timeout: 5), "the ruler did not show")
        return (app, canvas, ruler)
    }

    private func point(_ app: XCUIApplication, _ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    /// T1: a finger drawn just above the ruler's edge, with a wobble XCUITest can't make, is
    /// kept as one stroke and the ruled line's length shows.
    @MainActor
    func testAStrokeAlongTheEdgeIsARuledLine() throws {
        let (app, canvas, ruler) = try openRuler()
        let before = strokes(canvas)
        let edge = ruler.frame
        point(app, edge.minX + 60, edge.minY - 6).press(forDuration: 0.05, thenDragTo: point(app, edge.maxX - 60, edge.minY - 4))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "no stroke kept: \(strokes(canvas))")
        let length = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' cm' OR label ENDSWITH ' in'")).firstMatch
        XCTAssertTrue(length.waitForExistence(timeout: 5), "the ruled line's length did not show")
    }

    /// T4: one finger on the ruler moves it and draws nothing.
    @MainActor
    func testOneFingerMovesTheRuler() throws {
        let (app, canvas, ruler) = try openRuler()
        let before = strokes(canvas)
        let frame = ruler.frame
        point(app, frame.midX, frame.midY).press(forDuration: 0.1, thenDragTo: point(app, frame.midX + 80, frame.midY + 120))
        XCTAssertTrue(wait { abs(ruler.frame.midY - frame.midY - 120) < 12 }, "the ruler did not follow the finger: \(ruler.frame)")
        XCTAssertEqual(ruler.frame.midX - frame.midX, 80, accuracy: 12)
        XCTAssertEqual(strokes(canvas), before, "moving the ruler drew a stroke")
    }

    /// T5: a tap on the angle opens the field; 37.5 typed is kept and shown on the ruler.
    @MainActor
    func testTappingTheAngleLetsYouTypeOne() throws {
        let (app, _, ruler) = try openRuler(fingerDrawing: "never")
        let frame = ruler.frame
        // The angle sits in the middle of the ruler, 44 pt from its edge.
        point(app, frame.midX, frame.minY + 44).tap()
        let field = app.textFields["ruler.angleField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "a tap on the angle did not open the field")
        field.tap()
        field.typeText("37.5")
        app.buttons["ruler.angleDone"].firstMatch.tap()
        XCTAssertTrue(wait { (ruler.value as? String) == "37.5°" }, "the ruler is at \(ruler.value ?? "")")
    }

    private func wait(_ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }

    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }
}
