// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// M10 in the editor: the highlighter fills within lines (PEN-32) and the
/// page menu has the Live math switch (AUD-21). The simulator has no Apple
/// Pencil, so fingers draw (PEN-04 "always") and finger modifiers are off;
/// their rule is covered by the unit tests.
final class InkToolsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func openNotebook() throws -> XCUIApplication {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        // Portrait: the strokes below land on empty paper of the welcome page.
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always", "-pen.highlighterFill", "NO"]
        app.launchArguments += UITestLaunch.fresh()
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 10), "canvas not shown")
        return app
    }

    @MainActor
    func testTheHighlighterFillsInsteadOfDrawingAStroke() throws {
        let app = try openNotebook()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        let before = strokes(canvas)
        app.buttons["tool.highlighter"].firstMatch.tap()
        app.buttons["tool.penBox"].firstMatch.tap()
        let mode = app.segmentedControls["penBox.fillMode"].firstMatch
        XCTAssertTrue(mode.waitForExistence(timeout: 5), "the highlighter panel has no Stroke | Fill within lines")
        mode.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.sliders["penBox.fillGap"].firstMatch.waitForExistence(timeout: 3), "no gap closing")
        // Close the panel by choosing the highlighter again.
        app.buttons["tool.penBox"].firstMatch.tap()

        // Low on the welcome page, where there is only paper.
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.72))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.73))
        start.press(forDuration: 0.1, thenDragTo: end)
        let undo = app.buttons["editor.undo"].firstMatch
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: undo)
        XCTAssertEqual(XCTWaiter().wait(for: [enabled], timeout: 5), .completed, "nothing was kept")
        XCTAssertEqual(strokes(canvas), before, "a fill is an object, not a stroke")
    }

    @MainActor
    func testThePageMenuHasTheLiveMathSwitch() throws {
        let app = try openNotebook()
        app.buttons["editor.more"].firstMatch.tap()
        let row = app.buttons["editor.liveMath"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "no Live math in the page menu")
        XCTAssertTrue(row.label.hasSuffix("Off"), row.label)
        XCTAssertTrue(app.buttons["editor.deletePage"].firstMatch.exists, "the page menu still holds Delete page")
        row.tap()
        let page = app.buttons["This page"].firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Notebook"].firstMatch.exists)
        page.tap()
        // Reopen: the switch remembers the page.
        app.buttons["editor.more"].firstMatch.tap()
        let again = app.buttons["editor.liveMath"].firstMatch
        XCTAssertTrue(again.waitForExistence(timeout: 5))
        XCTAssertTrue(again.label.hasSuffix("This page"), again.label)
    }

    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }
}
