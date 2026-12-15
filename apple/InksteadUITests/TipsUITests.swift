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
        // The pen line of flow 2 counts as seen, so the lasso tip is this open's one.
        app.launchArguments += UITestLaunch.fresh(tips: true) + ["-ui.tips.seen", "(pen)"]
        UITestLaunch.silenceLogs(app)
        app.launch()

        PhoneLibrary.openNotebook(app)
        chooseTool(app, "tool.lasso")

        let gotIt = app.buttons["tip.gotIt"].firstMatch
        XCTAssertTrue(gotIt.waitForExistence(timeout: 5), "the lasso tip did not show")
        XCTAssertTrue(app.staticTexts["Circle ink with the lasso, then drag it"].exists)
        gotIt.tap()
        XCTAssertFalse(gotIt.waitForExistence(timeout: 1), "Got it did not put the tip away")

        // Not again, also after the app opens again.
        chooseTool(app, "tool.ballpoint")
        chooseTool(app, "tool.lasso")
        XCTAssertFalse(gotIt.waitForExistence(timeout: 2))
        app.terminate()
        app.launchArguments.removeAll { $0 == "-ui.tips.seen" || $0 == "(pen)" || $0 == "-library.reset" }
        app.launch()
        // The notebook may open by itself (Open at startup: last notebook).
        if !app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 8) {
            PhoneLibrary.openNotebook(app)
        }
        chooseTool(app, "tool.lasso")
        XCTAssertFalse(gotIt.waitForExistence(timeout: 2), "a seen tip came back")
    }

    /// The compact tray puts both tools in the pen fan.
    @MainActor
    private func chooseTool(_ app: XCUIApplication, _ id: String) {
        let fan = app.buttons["tool.fan"].firstMatch
        if fan.exists { fan.tap() }
        let tool = app.buttons[id].firstMatch
        XCTAssertTrue(tool.waitForExistence(timeout: 5), "Missing tool: \(id)")
        tool.tap()
    }

    /// Flow 2: "Write on the page. Tap the active pen again for its settings."
    /// over the tray on the first open; tapping the active pen opens the pen
    /// box and puts the line away.
    @MainActor
    func testThePenLineShowsOverTheTray() throws {
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        XCUIDevice.shared.orientation = pad ? .landscapeLeft : .portrait
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(tips: true) + ["-ui.tips.seen", "()"]
        UITestLaunch.silenceLogs(app)
        app.launch()

        PhoneLibrary.openNotebook(app)
        let line = app.descendants(matching: .any).matching(identifier: "tip.pen").firstMatch
        if pad {
            XCTAssertTrue(line.waitForExistence(timeout: 5), "the pen line did not show")
            XCTAssertTrue(line.label.contains("Tap the active pen again"), line.label)
        } else {
            // The compact bar keeps the active pen in the fan and has no room for a tip above it.
            let fan = app.buttons["tool.fan"].firstMatch
            XCTAssertTrue(fan.waitForExistence(timeout: 5))
            XCTAssertFalse(line.waitForExistence(timeout: 1))
            fan.tap()
        }

        let ballpoint = app.buttons["tool.ballpoint"].firstMatch
        XCTAssertTrue(ballpoint.isSelected, "the ballpoint is the active pen")
        ballpoint.tap()
        XCTAssertTrue(app.buttons["penBox.save"].firstMatch.waitForExistence(timeout: 5), "the pen box did not open")
        XCTAssertFalse(line.waitForExistence(timeout: 1), "the line stayed with the pen box open")
    }
}
