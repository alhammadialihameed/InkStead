// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Tables in the iPad editor (docs/spec/tools/table.md): the grid picker (T1), a one-finger drag
/// that starts on a table scrolls the page and opens no cell (T3), and the plus buttons at the
/// edges (T5). The finger tap that edits a cell is `TouchInputUITests.testATableIsEditedWithAFingerAlone`.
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
        let insert = app.buttons["newTable.insert"].firstMatch
        XCTAssertTrue(insert.waitForExistence(timeout: 5), "no grid picker")
        insert.tap()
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

    /// T1 and T5: Insert › Table with the grid picker set to 3 rows and 2 columns makes that table
    /// where the finger rested; while a cell is open, the plus buttons sit at its right and bottom
    /// edges and add a column and a row at the end, and typing goes on in the new cell.
    @MainActor
    func testInsertATableOfThreeByTwoAndGrowItWithThePlusButtons() throws {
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

        let spot = CGVector(dx: 0.3, dy: 0.62)
        canvas.coordinate(withNormalizedOffset: spot).press(forDuration: 0.8)
        let table = app.menuItems["Table"].firstMatch
        XCTAssertTrue(table.waitForExistence(timeout: 5), "no menu after a long press")
        table.tap()
        // Rows: 3 (as it comes); Columns: 2.
        let columns = app.buttons["newTable.columns"].firstMatch
        XCTAssertTrue(columns.waitForExistence(timeout: 5), "no grid picker")
        XCTAssertTrue(app.buttons["newTable.rows"].firstMatch.label.contains("3"))
        columns.tap()
        let two = app.buttons["2"].firstMatch.exists ? app.buttons["2"].firstMatch : app.menuItems["2"].firstMatch
        XCTAssertTrue(two.waitForExistence(timeout: 5), "the columns menu did not open")
        two.tap()
        XCTAssertTrue(columns.label.contains("2"), columns.label)
        app.buttons["newTable.insert"].firstMatch.tap()

        // The third row's second cell opens with a finger: the cells are 96 by 28 pt.
        let scale = canvas.frame.width / 595.28
        let origin = canvas.coordinate(withNormalizedOffset: spot)
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.9)).tap()
        sleep(1)
        origin.withOffset(CGVector(dx: 144 * scale, dy: 70 * scale)).tap()
        let editor = app.textViews["canvas.textEditor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "no cell in the third row and second column")
        // The plus buttons at the edges of a table 192 by 84 pt.
        let plusColumn = app.buttons["table.plusColumn"].firstMatch
        let plusRow = app.buttons["table.plusRow"].firstMatch
        XCTAssertTrue(plusColumn.waitForExistence(timeout: 5), "no plus for a column")
        XCTAssertTrue(plusRow.exists, "no plus for a row")
        let start = origin.screenPoint
        XCTAssertEqual(plusColumn.frame.minX, start.x + 192 * scale + 4, accuracy: 6, "the column plus is not at the right edge")
        XCTAssertEqual(plusRow.frame.minY, start.y + 84 * scale + 4, accuracy: 6, "the row plus is not at the bottom edge")
        XCTAssertGreaterThanOrEqual(plusRow.frame.width, 44)
        // A row at the end: typing goes on there, and the row plus moves down one row.
        let rowY = plusRow.frame.minY
        plusRow.tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "the plus closed the cell")
        XCTAssertTrue(wait { abs(plusRow.frame.minY - (rowY + 28 * scale)) < 6 }, "no new row: \(plusRow.frame)")
        // A column at the end: the column plus moves right one column.
        let columnX = plusColumn.frame.minX
        plusColumn.tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "the plus closed the cell")
        XCTAssertTrue(wait { abs(plusColumn.frame.minX - (columnX + 96 * scale)) < 6 }, "no new column: \(plusColumn.frame)")
    }

    private func wait(_ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }

    private func strokeCount(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }
}
