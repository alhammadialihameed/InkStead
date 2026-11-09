// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Touch input (#179, ADR 0001): with finger drawing off, one finger on its
/// own scrolls the page. It makes no stroke and never shows the held finger's
/// chip ("Straight line"). The held finger with the pen needs a real Apple
/// Pencil; its rule is covered by the core's tests.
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
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        // Portrait: the page fills the width and is taller than the view.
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

    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }
}
