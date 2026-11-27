// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Settings › Pen and handwriting › Held finger (flow 12, settings A1): a row with its state that opens
/// the page; per tool a row with its value that opens the choices, each with a line on what it does;
/// and the switch for the chip above the finger.
final class HeldFingerSettingsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testHeldFingerIsAPageWithAChoiceListPerTool() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Settings from the iPad library")
        // Landscape: Settings is the gear on the sidebar's sync card, and in portrait the sidebar is hidden (run of
        // batch 2: "no Settings in the library"), as AppOnlyScreensUITests does.
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 20), "no Settings in the library")
        settings.tap()
        let pen = app.buttons["settings.group.pen"].firstMatch
        XCTAssertTrue(pen.waitForExistence(timeout: 5), "no Pen and handwriting")
        pen.tap()

        let row = app.buttons["settings.heldFinger"].firstMatch
        for _ in 0..<8 where !row.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(row.isHittable, "no Held finger row in Pen and handwriting")
        row.tap()

        XCTAssertTrue(app.descendants(matching: .any)["settings.fingerModifiers"].firstMatch.waitForExistence(timeout: 5),
                      "the Held finger page has no switch")
        XCTAssertTrue(app.descendants(matching: .any)["settings.fingerChip"].firstMatch.exists, "no Show what the pen does")

        let highlighter = app.buttons["settings.fingerHeld.highlighter"].firstMatch
        XCTAssertTrue(highlighter.exists, "no Highlighter row")
        highlighter.tap()
        XCTAssertTrue(app.staticTexts["Paint inside the lines you touch"].firstMatch.waitForExistence(timeout: 5),
                      "the choices have no line on what they do")
        let straight = app.buttons["settings.fingerHeld.highlighter.straightLine"].firstMatch
        XCTAssertTrue(straight.exists, "no Straight line choice")
        straight.tap()
        XCTAssertTrue(straight.isSelected, "Straight line is not chosen")
        // Back on the page, the row says what the highlighter does now; then put it back.
        // Back by the Highlighter page's own bar: the first button of any bar was another bar's on the iPad (batch 2),
        // and the iPad's back button has no "BackButton" id (batch 3). Done is in that bar too, so it is left out.
        let back = app.navigationBars["Highlighter"].buttons
            .matching(NSPredicate(format: "identifier != 'settings.done'")).firstMatch
        if back.waitForExistence(timeout: 3) { back.tap() } else { PhoneLibrary.back(app) }
        XCTAssertTrue(highlighter.waitForExistence(timeout: 5), "not back on the Held finger page")
        XCTAssertTrue(highlighter.label.contains("Straight line"), "the row doesn't show the choice: \(highlighter.label)")
        highlighter.tap()
        app.buttons["settings.fingerHeld.highlighter.fill"].firstMatch.tap()
    }
}
