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

    /// The iPad tests turn the simulator to landscape; put it back.
    override func tearDown() {
        MainActor.assumeIsolated {
            XCUIDevice.shared.orientation = .portrait
        }
        super.tearDown()
    }

    @MainActor
    func testDrawUndoRedo() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
        }

        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"]
        // UI-15: past the first run, in a new library with only the sample.
        app.launchArguments += UITestLaunch.fresh()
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
        // UI-15: past the first run, in a new library with only the sample.
        app.launchArguments += UITestLaunch.fresh()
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

        // "More" is a menu: XCUITest sees it as a pop-up button, not a button.
        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "More menu not found")
        more.tap()
        let addPage = app.buttons["editor.addPage"].firstMatch
        XCTAssertTrue(addPage.waitForExistence(timeout: 5), "Add page not in the menu")
        addPage.tap()
        let grid = app.buttons["template.grid"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 5), "paper picker not shown")
        grid.tap()
        app.buttons["template.confirm"].firstMatch.tap()

        let expected = NSPredicate { _, _ in self.pageCount(pageNumber.label) == countBefore + 1 }
        let added = XCTNSPredicateExpectation(predicate: expected, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [added], timeout: 5), .completed, "page was not added")

        // Leave the notebook as it was: delete the page the test added.
        more.tap()
        let delete = app.buttons["editor.deletePage"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "Delete page not in the menu")
        delete.tap()
        let removed = NSPredicate { _, _ in self.pageCount(pageNumber.label) == countBefore }
        XCTAssertEqual(
            XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: removed, object: nil)], timeout: 5),
            .completed, "the added page was not deleted again"
        )
    }

    /// Flow 2: Notebook info in the title bar, and the pen box with its
    /// opacity, the color wheel and the trash for the chosen saved pen.
    @MainActor
    func testNotebookInfoAndThePenBox() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("the title bar's info is on iPad") }
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10))
        notebook.tap()

        let info = app.buttons["editor.info"].firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 10), "no Notebook info in the title bar")
        info.tap()
        let panel = app.descendants(matching: .any).matching(identifier: "notebookInfo").firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "the info panel did not open")
        XCTAssertTrue(app.staticTexts["Pages, 4"].exists || app.staticTexts["Pages"].exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()

        app.buttons["tool.penBox"].firstMatch.tap()
        XCTAssertTrue(app.sliders["penBox.opacity"].firstMatch.waitForExistence(timeout: 5), "no opacity in the pen box")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "penBox.wheel").firstMatch.exists, "no color wheel")
        XCTAssertTrue(app.buttons["penBox.delete"].firstMatch.exists, "no trash for the chosen pen")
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
