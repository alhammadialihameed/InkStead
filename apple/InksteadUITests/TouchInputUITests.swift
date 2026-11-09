// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Touch input (#179, ADR 0001): with finger drawing off, one finger on its
/// own scrolls the page. It makes no stroke and never shows the held finger's
/// chip ("Straight line"). A one-finger double tap switches between page width
/// and the previous zoom. The held finger and taps while the pen writes need a
/// real Apple Pencil; their rules are covered by the core's tests.
final class TouchInputUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testAOneFingerDragScrollsWithoutAStrokeOrTheChip() throws {
        let (app, canvas) = try openNotebook()

        let strokesBefore = strokes(canvas)
        let top = canvas.frame.minY
        // The finger rests a moment, as a hand does, and then drags up.
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        start.press(forDuration: 0.3, thenDragTo: end, withVelocity: 600, thenHoldForDuration: 0.1)

        XCTAssertFalse(app.staticTexts["Straight line"].exists, "a finger on its own showed the held finger's chip")
        let scrolled = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in canvas.frame.minY < top - 50 }, object: nil
        )
        XCTAssertEqual(XCTWaiter().wait(for: [scrolled], timeout: 5), .completed,
                       "the page did not scroll (top \(top), now \(canvas.frame.minY))")
        XCTAssertEqual(strokes(canvas), strokesBefore, "the drag made a stroke")
        XCTAssertFalse(app.buttons["editor.undo"].firstMatch.isEnabled, "the drag changed the page")
    }

    @MainActor
    func testADoubleTapSwitchesBetweenPageWidthAndThePreviousZoom() throws {
        let (app, canvas) = try openNotebook()
        let pageWidth = canvas.frame.width
        // Zoom in with a pinch, then double tap: page width, and back.
        app.windows.firstMatch.pinch(withScale: 3, velocity: 1)
        XCTAssertTrue(wait { canvas.frame.width > pageWidth * 1.1 }, "the pinch did not zoom in: \(canvas.frame.width)")
        let zoomed = canvas.frame.width
        // The middle of the window is on the page at any zoom.
        let screen = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        screen.doubleTap()
        XCTAssertTrue(wait { abs(canvas.frame.width - pageWidth) < 2 }, "not back to page width: \(canvas.frame.width)")
        // At page width the middle is on a text box, which takes the tap
        // (#193); lower down the page is empty.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).doubleTap()
        XCTAssertTrue(wait { abs(canvas.frame.width - zoomed) < zoomed * 0.03 },
                      "not back to the previous zoom: \(canvas.frame.width), was \(zoomed)")
        XCTAssertFalse(app.buttons["editor.undo"].firstMatch.isEnabled, "the double tap changed the page")
    }

    /// A finger tap on a text box edits it while the pen tool is on (#193);
    /// table cells go the same way (#173).
    @MainActor
    func testAFingerTapOnATextBoxEditsIt() throws {
        let (app, _) = try openNotebook()
        XCTAssertTrue(app.buttons["tool.ballpoint"].firstMatch.isSelected, "the pen tool is not on")
        let box = app.staticTexts["Text box: Swipe left for the next page"].firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 5), "the welcome page changed")
        box.tap()
        let editor = app.textViews["canvas.textEditor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "a finger tap on the text box did not edit it")
        XCTAssertTrue((editor.value as? String ?? "").contains("Swipe left for the next page"), "\(editor.value ?? "")")
    }

    @MainActor
    func testPinchZoomStopsAtFourHundredPercentOfPageWidth() throws {
        let (app, canvas) = try openNotebook()
        let pageWidth = canvas.frame.width
        let window = app.windows.firstMatch
        // Far in: 400 % of page width at most (the core's limit).
        window.pinch(withScale: 8, velocity: 2)
        XCTAssertTrue(wait { canvas.frame.width > pageWidth * 1.5 }, "the pinch did not zoom in")
        window.pinch(withScale: 8, velocity: 2)
        XCTAssertTrue(wait { abs(canvas.frame.width / pageWidth - 4) < 0.05 },
                      "not 400 %: \(canvas.frame.width / pageWidth)")
        // 50 %: XCUITest's own pinch in does not zoom this page out, so the
        // lower limit is checked by the unit tests and by hand (argent).
    }

    /// The sample notebook, with finger drawing off. Portrait: the page fills
    /// the width and is taller than the view.
    @MainActor
    private func openNotebook() throws -> (XCUIApplication, XCUIElement) {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "never"]
        app.launchArguments += UITestLaunch.fresh()
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        return (app, canvas)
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
