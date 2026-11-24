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
        UITestLaunch.silenceLogs(app)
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
        // Leave the new table's selection, so the drag is not a move: tap the empty paper to the
        // right of it. The selection bar sits low on the page, so not there (its Delete is at the
        // bottom right).
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.66)).tap()
        // The tap on empty paper ends the selection: the selection bar goes.
        XCTAssertTrue(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            !app.otherElements["selectionBar"].firstMatch.exists
        }, object: nil)], timeout: 5) == .completed, "a tap on empty paper did not end the table's selection")
        sleep(1)

        // Follow this page by its label: after a scroll, "first match" can be the next page.
        let page = app.otherElements.matching(identifier: "editor.canvas").matching(NSPredicate(format: "label == %@", canvas.label)).firstMatch
        let strokes = strokeCount(page)
        let top = page.frame.minY
        let scale = canvas.frame.width / 595.28
        let start = canvas.coordinate(withNormalizedOffset: spot).withOffset(CGVector(dx: 144 * scale, dy: 42 * scale))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -260)), withVelocity: 600, thenHoldForDuration: 0.1)
        // Scrolled: this page moved up, or left the screen altogether.
        let scrolled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in !page.exists || page.frame.minY < top - 50 }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [scrolled], timeout: 5), .completed,
                       "the page did not scroll (top \(top), now \(page.frame.minY))")
        XCTAssertFalse(app.textViews["canvas.textEditor"].firstMatch.exists, "the drag opened a cell")
        if page.exists { XCTAssertEqual(strokeCount(page), strokes, "the drag drew") }
    }

    private func strokeCount(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }
}
