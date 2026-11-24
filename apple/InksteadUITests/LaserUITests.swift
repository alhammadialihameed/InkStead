// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The laser pointer in the iPad editor (docs/spec/tools/laser.md T1): a loop drawn with the
/// laser leaves no stroke on the page and nothing to undo. XCUITest drags in straight lines, so
/// the loop is three drags; the simulator has no Apple Pencil, so fingers draw.
final class LaserUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testALaserLoopLeavesNothingOnThePage() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        let undo = app.buttons["editor.undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "no Undo in the toolbar")
        XCTAssertFalse(undo.isEnabled, "something to undo before the laser")
        let before = strokes(canvas)

        app.buttons["tool.more"].firstMatch.tap()
        let laser = app.buttons["tool.laser"].firstMatch
        XCTAssertTrue(laser.waitForExistence(timeout: 5), "no Laser in More tools")
        laser.tap()
        // A loop around the middle of the page.
        drag(canvas, (0.4, 0.6), (0.6, 0.6))
        drag(canvas, (0.6, 0.6), (0.5, 0.75))
        drag(canvas, (0.5, 0.75), (0.4, 0.6))
        sleep(2)  // past the trail's fade (1.5 s by default)

        XCTAssertEqual(strokes(canvas), before, "the laser left a stroke")
        XCTAssertFalse(undo.isEnabled, "the laser made something to undo")
    }

    private func drag(_ canvas: XCUIElement, _ from: (CGFloat, CGFloat), _ to: (CGFloat, CGFloat)) {
        canvas.coordinate(withNormalizedOffset: CGVector(dx: from.0, dy: from.1))
            .press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: to.0, dy: to.1)))
    }

    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }
}
