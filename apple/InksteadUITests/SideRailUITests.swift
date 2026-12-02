// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The tools as a side rail (tool-tray, Side rail): a 56 pt column 12 pt from the canvas edges, its tools from the
/// top, and the chosen tool's options in a bar at the top of the canvas. Left and right are the screen's, in Arabic
/// too (UI-06). Ali's iPad test, 2 Dec: the rail didn't follow the design.
final class SideRailUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openRail(_ side: String, language: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(language: language)
        // Quoted as a plist string: unquoted, the launch argument's JSON never reached the setting.
        app.launchArguments += ["-ui.toolbar", "\"{\\\"position\\\":\\\"\(side)\\\"}\""]
        UITestLaunch.silenceLogs(app)
        app.launch()
        EditorPage.openNewNotebook(app)
        return app
    }

    @MainActor
    private func checkRail(_ side: String, language: String) {
        let app = openRail(side, language: language)
        let tray = app.descendants(matching: .any)["toolTray"].firstMatch
        XCTAssertTrue(tray.waitForExistence(timeout: 15), "no rail, \(side) \(language)")
        let window = app.windows.firstMatch.frame
        let rail = tray.frame
        XCTAssertEqual(rail.width, 56, accuracy: 1, "the rail is not 56 pt wide, \(side) \(language)")
        // 12 pt from the canvas's edge: the window's, or the page strip's when it is open on that side.
        let strip = app.descendants(matching: .any)["pageStrip"].firstMatch
        let stripFrame = strip.exists ? strip.frame : .null
        let leftEdge = !stripFrame.isNull && stripFrame.midX < window.midX ? stripFrame.maxX : window.minX
        let rightEdge = !stripFrame.isNull && stripFrame.midX > window.midX ? stripFrame.minX : window.maxX
        if side == "right" {
            XCTAssertEqual(rightEdge - rail.maxX, 12, accuracy: 2, "the rail is not 12 pt from the right, \(language)")
        } else {
            XCTAssertEqual(rail.minX - leftEdge, 12, accuracy: 2, "the rail is not 12 pt from the left, \(language)")
        }
        // It runs the canvas's height, not just its tools'.
        XCTAssertGreaterThan(rail.height, window.height * 0.6, "the rail hugs its tools, \(side) \(language)")

        let eraser = app.buttons["tool.eraser"].firstMatch
        XCTAssertTrue(eraser.waitForExistence(timeout: 5), "no eraser on the rail")
        XCTAssertEqual(eraser.frame.width, 44, accuracy: 1, "the rail's tool button is not 44 pt")
        eraser.tap()
        let options = app.descendants(matching: .any)["toolOptions"].firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 5), "no options bar for the eraser")
        XCTAssertLessThan(options.frame.midY, window.midY, "the options bar is not at the top, \(side) \(language)")
        XCTAssertFalse(options.frame.intersects(rail), "the options bar runs under the rail, \(side) \(language)")

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "rail-\(side)-\(language)"
        shot.lifetime = .keepAlways
        add(shot)
        app.terminate()
    }

    @MainActor
    func testTheRailFollowsTheDesignOnBothSidesAndInArabic() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the side rail is the iPad's")
        checkRail("right", language: "en")
        checkRail("left", language: "en")
        checkRail("right", language: "ar")
        checkRail("left", language: "ar")
    }
}
