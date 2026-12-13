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

        let notebook = app.buttons["library.notebook"].firstMatch
        // A phone starts on the Notes home, where no notebook tile is shown: All notes first.
        if !notebook.waitForExistence(timeout: 5), !PhoneLibrary.usesTabletShell(app) { LibraryTestSteps.showAllNotes(app) }
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()
        XCTAssertTrue(chooseLasso(app), "no lasso in the tray or in More tools")

        let gotIt = app.buttons["tip.gotIt"].firstMatch
        XCTAssertTrue(gotIt.waitForExistence(timeout: 5), "the lasso tip did not show")
        XCTAssertTrue(app.staticTexts["Circle ink with the lasso, then drag it"].exists)
        gotIt.tap()
        XCTAssertFalse(gotIt.waitForExistence(timeout: 1), "Got it did not put the tip away")

        // Not again, also after the app opens again.
        app.buttons["tool.ballpoint"].firstMatch.tap()
        XCTAssertTrue(chooseLasso(app), "no lasso the second time")
        XCTAssertFalse(gotIt.waitForExistence(timeout: 2))
        app.terminate()
        app.launchArguments.removeAll { $0 == "-ui.tips.seen" || $0 == "(pen)" || $0 == "-library.reset" }
        app.launch()
        // The notebook may open by itself (Open at startup: last notebook).
        if !app.buttons["tool.ballpoint"].firstMatch.waitForExistence(timeout: 8) {
            if !notebook.waitForExistence(timeout: 5), !PhoneLibrary.usesTabletShell(app) { LibraryTestSteps.showAllNotes(app) }
            XCTAssertTrue(notebook.waitForExistence(timeout: 10))
            notebook.tap()
        }
        XCTAssertTrue(chooseLasso(app), "no lasso after the app opened again")
        XCTAssertFalse(gotIt.waitForExistence(timeout: 2), "a seen tip came back")
    }

    /// Chooses the lasso: in the tray (the classic phone tray scrolls it into view), or in More tools where the
    /// Lumen phone tray, which keeps whole tools only, moved it (train 6, 0c49adb7d).
    @MainActor
    private func chooseLasso(_ app: XCUIApplication) -> Bool {
        let lasso = app.buttons["tool.lasso"].firstMatch
        if lasso.waitForExistence(timeout: 3) {
            lasso.tap()
            return true
        }
        let more = app.buttons["tool.moreTools"].firstMatch
        guard more.waitForExistence(timeout: 5) else { return false }
        more.tap()
        let tile = MoreToolsPanel.tile(app, "tool.lasso")
        guard tile.waitForExistence(timeout: 5) else { return false }
        tile.tap()
        return true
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
