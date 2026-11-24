// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Launches the app and opens Settings › About, where the core version is shown.
final class SmokeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchAndOpenAbout() {
        // On iPad the settings gear is in the sidebar, which is only on screen
        // in landscape.
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCUIDevice.shared.orientation = .landscapeLeft
        }

        let app = XCUIApplication()
        // UI-15: past the first run, in a new library.
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()

        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "settings button not found")
        settings.tap()

        let about = app.buttons["settings.about"].firstMatch
        // About is the last row; in the Settings sheet it is several swipes down.
        for _ in 0..<6 where !about.waitForExistence(timeout: 2) || !about.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(about.waitForExistence(timeout: 5), "About row not found")
        about.tap()

        let coreVersion = app.staticTexts["about.coreVersion"].firstMatch
        XCTAssertTrue(coreVersion.waitForExistence(timeout: 5), "core version not shown")
        XCTAssertFalse(coreVersion.label.isEmpty)
    }
}
