// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The lasso in the iPad editor (docs/spec/tools/lasso.md): a selection shows its box and menu
/// (T1, T2), each group of the menu is there and does its job (T5), and the rectangle selects
/// (T9). The simulator has no Apple Pencil, so fingers draw (PEN-04 "always"). XCUITest drags in
/// straight lines only, so a freeform loop is checked by the unit tests and the core; here the
/// selection comes from a lasso tap or the rectangle.
final class LassoToolUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func openNotebook(rectangle: Bool = false) throws -> (XCUIApplication, XCUIElement) {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        // Portrait: the strokes below land on empty paper of the welcome page.
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always", "-canvas.lassoMode", rectangle ? "rectangle" : "freeform"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        return (app, canvas)
    }

    /// Draws a stroke low on the page, picks the lasso and taps the stroke.
    @MainActor
    private func selectAStroke(_ app: XCUIApplication, _ canvas: XCUIElement) -> Int {
        let before = strokes(canvas)
        drag(canvas, from: CGVector(dx: 0.3, dy: 0.75), to: CGVector(dx: 0.6, dy: 0.75))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "the stroke was not kept")
        app.buttons["tool.lasso"].firstMatch.tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.75)).tap()
        XCTAssertTrue(app.otherElements["selectionBar"].firstMatch.waitForExistence(timeout: 5), "no menu after the lasso tap")
        return before + 1
    }

    @MainActor
    func testALassoTapShowsTheBoxAndTheMenu() throws {
        let (app, canvas) = try openNotebook()
        _ = selectAStroke(app, canvas)
        for id in ["selection.cut", "selection.copy", "selection.duplicate", "selection.color", "selection.delete", "selection.more"] {
            XCTAssertTrue(app.buttons[id].firstMatch.exists, "\(id) is not in the menu")
        }
        XCTAssertTrue(app.otherElements["selectionBar"].firstMatch.label.contains("1"), "the menu does not count one stroke")
    }

    /// The bar's group: Duplicate adds a copy, Cut takes it away, Delete removes the stroke.
    @MainActor
    func testTheBarsActionsDoTheirJob() throws {
        let (app, canvas) = try openNotebook()
        let count = selectAStroke(app, canvas)
        app.buttons["selection.duplicate"].firstMatch.tap()
        XCTAssertTrue(wait { self.strokes(canvas) == count + 1 }, "Duplicate: \(strokes(canvas))")
        app.buttons["selection.cut"].firstMatch.tap()
        XCTAssertTrue(wait { self.strokes(canvas) == count }, "Cut: \(strokes(canvas))")
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.75)).tap()
        XCTAssertTrue(app.buttons["selection.delete"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["selection.delete"].firstMatch.tap()
        XCTAssertTrue(wait { self.strokes(canvas) == count - 1 }, "Delete: \(strokes(canvas))")
    }

    /// The More group: the strokes' rows are there, and Arrange opens its four orders.
    @MainActor
    func testTheMoreMenuHoldsTheStrokeActions() throws {
        let (app, canvas) = try openNotebook()
        _ = selectAStroke(app, canvas)
        app.buttons["selection.more"].firstMatch.tap()
        // The menu is a scroll view; XCUITest may list it as a scroll view or as a group.
        let menu = app.descendants(matching: .any)["selection.moreMenu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "More did not open")
        for id in ["selection.more.line.diagonal", "selection.toText", "selection.more.square.on.circle", "selection.more.face.smiling",
                   "selection.more.link", "selection.shareImage", "selection.more.arrow.right.doc.on.clipboard",
                   "selection.more.lock", "selection.more.function"] {
            let row = app.buttons[id].firstMatch
            if !row.exists { menu.swipeUp() }
            XCTAssertTrue(row.exists, "\(id) is not in More")
        }
        let arrange = app.buttons["Arrange"].firstMatch
        if !arrange.exists { menu.swipeUp() }
        arrange.tap()
        for order in ["Bring to front", "Bring forward", "Send backward", "Send to back"] {
            XCTAssertTrue(app.buttons[order].firstMatch.waitForExistence(timeout: 3), "\(order) is not in Arrange")
        }
    }

    @MainActor
    func testTheRectangleSelectsAndShowsTheMenu() throws {
        let (app, canvas) = try openNotebook(rectangle: true)
        let before = strokes(canvas)
        drag(canvas, from: CGVector(dx: 0.3, dy: 0.75), to: CGVector(dx: 0.6, dy: 0.75))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "the stroke was not kept")
        app.buttons["tool.lasso"].firstMatch.tap()
        // Corner to corner around the stroke.
        drag(canvas, from: CGVector(dx: 0.25, dy: 0.7), to: CGVector(dx: 0.65, dy: 0.8))
        let bar = app.otherElements["selectionBar"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "the rectangle selected nothing")
        XCTAssertTrue(app.buttons["Rectangle"].firstMatch.isSelected, "the bar does not show the rectangle mode")
    }

    private func drag(_ canvas: XCUIElement, from: CGVector, to: CGVector) {
        canvas.coordinate(withNormalizedOffset: from).press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: to))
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
