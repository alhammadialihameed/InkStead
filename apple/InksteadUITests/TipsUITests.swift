// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Flow 11: a contextual tip shows at its tool the first time, Got it puts
/// it away, and it does not come back on the next app open.
final class TipsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTheLassoTipShowsOnce() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(tips: true) + ["-ui.tips.seen", "()"]
        app.launch()

        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()
        let lasso = app.buttons["tool.lasso"].firstMatch
        XCTAssertTrue(lasso.waitForExistence(timeout: 10), "no lasso in the tray")
        lasso.tap()

        let gotIt = app.buttons["tip.gotIt"].firstMatch
        XCTAssertTrue(gotIt.waitForExistence(timeout: 5), "the lasso tip did not show")
        XCTAssertTrue(app.staticTexts["Circle ink with the lasso, then drag it"].exists)
        gotIt.tap()
        XCTAssertFalse(gotIt.waitForExistence(timeout: 1), "Got it did not put the tip away")

        // Not again, also after the app opens again.
        app.buttons["tool.ballpoint"].firstMatch.tap()
        lasso.tap()
        XCTAssertFalse(gotIt.waitForExistence(timeout: 2))
        app.terminate()
        app.launchArguments.removeAll { $0 == "-ui.tips.seen" || $0 == "()" || $0 == "-library.reset" }
        app.launch()
        // The notebook may open by itself (Open at startup: last notebook).
        if !lasso.waitForExistence(timeout: 8) {
            XCTAssertTrue(notebook.waitForExistence(timeout: 10))
            notebook.tap()
            XCTAssertTrue(lasso.waitForExistence(timeout: 10))
        }
        lasso.tap()
        XCTAssertFalse(gotIt.waitForExistence(timeout: 2), "a seen tip came back")
    }
}
