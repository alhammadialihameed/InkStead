// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Tables in the iPad editor (docs/spec/tools/table.md T3): a one-finger drag that starts on a
/// table scrolls the page; it opens no cell and draws nothing. The finger tap that edits a cell
/// is `TouchInputUITests.testATableIsEditedWithAFingerAlone`.
final class TableUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testADragThatStartsOnATableScrollsAndOpensNoCell() throws {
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

        // A table from the long press menu, low on the page; its top left is at the spot and its
        // cells are 96 by 28 pt.
        let spot = CGVector(dx: 0.3, dy: 0.62)
        canvas.coordinate(withNormalizedOffset: spot).press(forDuration: 0.8)
        let table = app.menuItems["Table"].firstMatch
        XCTAssertTrue(table.waitForExistence(timeout: 5), "no menu after a long press")
        table.tap()
        // Leave the new table's selection, so the drag is not a move.
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.9)).tap()
        sleep(1)

        let strokes = strokeCount(canvas)
        let top = canvas.frame.minY
        let scale = canvas.frame.width / 595.28
        let start = canvas.coordinate(withNormalizedOffset: spot).withOffset(CGVector(dx: 144 * scale, dy: 42 * scale))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -260)), withVelocity: 600, thenHoldForDuration: 0.1)
        let scrolled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in canvas.frame.minY < top - 50 }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [scrolled], timeout: 5), .completed,
                       "the page did not scroll (top \(top), now \(canvas.frame.minY))")
        XCTAssertFalse(app.textViews["canvas.textEditor"].firstMatch.exists, "the drag opened a cell")
        XCTAssertEqual(strokeCount(canvas), strokes, "the drag drew")
    }

    private func strokeCount(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }
}
