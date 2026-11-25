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
    private func openRuler() throws -> (XCUIApplication, XCUIElement, XCUIElement) {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        app.buttons["tool.more"].firstMatch.tap()
        // The aids are the last section of More tools, below the fold on an iPad in portrait.
        let tile = MoreToolsPanel.tile(app, "aid.ruler")
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "no Ruler in More tools")
        Thread.sleep(forTimeInterval: 0.8)
        tile.tap()
        // An adjustable element, so not a plain group.
        let ruler = app.descendants(matching: .any)["editor.ruler"].firstMatch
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
        // Along the part of the edge on the page: the ruler is wider than the screen.
        let page = canvas.frame
        let from = max(edge.minX, page.minX) + 60, to = min(edge.maxX, page.maxX) - 60
        point(app, from, edge.minY - 6).press(forDuration: 0.05, thenDragTo: point(app, to, edge.minY - 4))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "no stroke kept: \(strokes(canvas))")
        let length = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' cm' OR label ENDSWITH ' in'")).firstMatch
        XCTAssertTrue(length.waitForExistence(timeout: 5), "the ruled line's length did not show")
    }

    /// T1 after #658: a stroke that starts just above the edge and drifts away from it while drawing is still the
    /// ruled line (its length shows), as Ali expected on iPhone and iPad.
    @MainActor
    func testADriftingStrokeIsStillARuledLine() throws {
        let (app, canvas, ruler) = try openRuler()
        let before = strokes(canvas)
        let edge = ruler.frame
        let page = canvas.frame
        let from = max(edge.minX, page.minX) + 60, to = min(edge.maxX, page.maxX) - 60
        point(app, from, edge.minY - 6).press(forDuration: 0.05, thenDragTo: point(app, to, edge.minY - 34))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "no stroke kept: \(strokes(canvas))")
        let length = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' cm' OR label ENDSWITH ' in'")).firstMatch
        XCTAssertTrue(length.waitForExistence(timeout: 5), "the drifting stroke was not ruled (no length shown)")
    }

    /// T4: one finger on the ruler moves it and draws nothing.
    @MainActor
    func testOneFingerMovesTheRuler() throws {
        let (app, canvas, ruler) = try openRuler()
        let before = strokes(canvas)
        let frame = ruler.frame
        // Hold it in the middle of the part on the page: the ruler is wider than the screen.
        let page = canvas.frame
        let x = (max(frame.minX, page.minX) + min(frame.maxX, page.maxX)) / 2
        point(app, x, frame.midY).press(forDuration: 0.1, thenDragTo: point(app, x + 80, frame.midY + 120))
        XCTAssertEqual(strokes(canvas), before, "moving the ruler drew a stroke")
        // Still a ruler for VoiceOver after the move. Where it went is not read back here: the
        // frame XCUITest gets through SwiftUI's accessibility bridge does not follow the ruler
        // (the move itself shows in the test's screen recording).
        XCTAssertTrue(ruler.exists, "the ruler's element went away")
        XCTAssertEqual(ruler.label, "Ruler")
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

