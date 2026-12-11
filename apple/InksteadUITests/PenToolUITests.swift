// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The pen in the iPad editor (docs/spec/tools/pen.md T9): one stroke is one undo step, and a
/// two-finger tap undoes it. The simulator has no Apple Pencil, so fingers draw (PEN-04
/// "always"); that the tap never undoes while the pen writes is the core's rule
/// (`two_fingers_undo_and_three_redo_but_not_while_the_pen_writes`).
final class PenToolUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// The floating tray as e2-write draws it: the tools, then the colors and the wheel, and More
    /// tools last.
    @MainActor
    func testMoreToolsComesAfterTheColors() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let more = app.buttons["tool.more"].firstMatch
        let wheel = app.buttons["tool.penBox"].firstMatch
        let lasso = app.buttons["tool.lasso"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 30), "no More tools in the tray")
        XCTAssertTrue(wheel.exists && lasso.exists, "no wheel or lasso in the tray")
        XCTAssertGreaterThan(wheel.frame.minX, lasso.frame.maxX, "the colors are not after the tools")
        XCTAssertGreaterThan(more.frame.minX, wheel.frame.maxX, "More tools is not after the colors")
    }

    @MainActor
    func testATwoFingerTapUndoesOneStroke() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        // Portrait: the strokes below land on empty paper of the welcome page.
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"]
        // The toolbar as a rail on the left. XCUITest puts a two-finger tap's fingers at the top and the bottom of the
        // element's visible frame, for the whole page some 930 pt apart on the iOS 26 simulator: with the tray at the
        // bottom the lower finger landed on it, so the page saw one finger and nothing was undone. A rail keeps both
        // fingers on the paper; the core's rule for the tap is the same wherever the toolbar is.
        app.launchArguments += ["-ui.toolbar", #""{\"position\":\"left\"}""#]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        let rail = app.descendants(matching: .any)["toolTray"].firstMatch
        XCTAssertTrue(rail.waitForExistence(timeout: 10), "no toolbar")
        XCTAssertGreaterThan(rail.frame.height, rail.frame.width, "the toolbar is not a side rail")

        // Two strokes on the empty paper under the welcome text, right of the rail, in the screen's points.
        let page = canvas.frame.intersection(app.windows.firstMatch.frame)
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let before = strokes(canvas)
        for y in [0.72, 0.8] {
            let from = CGVector(dx: max(page.minX + 0.3 * page.width, rail.frame.maxX + 40), dy: page.minY + y * page.height)
            origin.withOffset(from).press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: from.dx + 0.3 * page.width, dy: from.dy + 8)))
        }
        XCTAssertTrue(wait { self.strokes(canvas) == before + 2 }, "two strokes were not kept: \(strokes(canvas))")
        // Past the guard after a stroke, then two fingers tap once.
        Thread.sleep(forTimeInterval: 0.5)
        canvas.twoFingerTap()
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "the tap did not undo one stroke: \(strokes(canvas))")
        XCTAssertTrue(app.buttons["editor.redo"].firstMatch.isEnabled, "nothing to redo after the tap")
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
