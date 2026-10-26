// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Opens a notebook from All notes, draws a stroke with a synthesized touch,
/// then undoes and redoes it. The simulator has no Apple Pencil, so the test
/// turns on finger drawing through the launch arguments (PEN-04 "always").
final class DrawingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testDrawUndoRedo() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
        }

        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"]
        app.launch()

        if !isPad {
            app.tabBars.buttons["Notes"].tap()
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(allNotes.waitForExistence(timeout: 5), "All notes row not found")
            allNotes.tap()
        }

        // A new library starts with one notebook.
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()

        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")
        let before = strokes(canvas)

        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.2))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.25))
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(wait(for: canvas, strokes: before + 1), "the stroke was not added")

        let undo = app.buttons["editor.undo"].firstMatch
        XCTAssertTrue(undo.isEnabled)
        undo.tap()
        XCTAssertTrue(wait(for: canvas, strokes: before), "undo did not remove the stroke")

        app.buttons["editor.redo"].firstMatch.tap()
        XCTAssertTrue(wait(for: canvas, strokes: before + 1), "redo did not bring the stroke back")

        // The pen box opens from the color button in the tray (or the phone's fan).
        if !isPad {
            app.buttons["tool.fan"].tap()
        }
        app.buttons["tool.penBox"].firstMatch.tap()
        XCTAssertTrue(app.buttons["penBox.save"].firstMatch.waitForExistence(timeout: 5), "pen box did not open")
    }

    @MainActor
    func testAddPageFromThePaperPicker() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        let app = XCUIApplication()
        app.launch()
        if !isPad {
            app.tabBars.buttons["Notes"].tap()
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10))
        notebook.tap()

        let pageNumber = app.staticTexts["editor.pageNumber"].firstMatch
        XCTAssertTrue(pageNumber.waitForExistence(timeout: 10))
        let countBefore = pageCount(pageNumber.label)

        app.buttons["editor.more"].firstMatch.tap()
        app.buttons["Add page"].firstMatch.tap()
        let grid = app.buttons["template.grid"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 5), "paper picker not shown")
        grid.tap()
        app.buttons["template.confirm"].firstMatch.tap()

        let expected = NSPredicate { _, _ in self.pageCount(pageNumber.label) == countBefore + 1 }
        let added = XCTNSPredicateExpectation(predicate: expected, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [added], timeout: 5), .completed, "page was not added")
    }

    /// "Page 2 of 3" -> 3
    private func pageCount(_ label: String) -> Int {
        Int(label.split(separator: " ").last ?? "") ?? 0
    }

    /// The canvas reports "1 stroke" or "N strokes" as its accessibility value.
    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }

    private func wait(for canvas: XCUIElement, strokes expected: Int) -> Bool {
        let predicate = NSPredicate { _, _ in self.strokes(canvas) == expected }
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }
}
