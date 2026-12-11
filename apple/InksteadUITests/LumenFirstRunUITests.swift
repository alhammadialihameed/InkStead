// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The Lumen first run (`-lumen.all`, Debug builds): the welcome shows the mark and the promises, the steps count
/// with dots, and Start, Continue, Skip, then Not now and its button open the library and finish the first run.
final class LumenFirstRunUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTheLumenFirstRunTakesFiveTapsToTheLibrary() throws {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(firstRunDone: false)
            + ["-ui.onboarding.completed", "NO", "-pen.writingHand", "", "-lumen.all"]
        UITestLaunch.silenceLogs(app)
        app.launch()

        let start = app.buttons["onboarding.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15), "the welcome did not show")
        XCTAssertTrue(app.descendants(matching: .any)["onboarding.promises"].exists, "the promises")
        XCTAssertTrue(app.descendants(matching: .any)["onboarding.headline"].exists, "the Lumen welcome's headline")
        XCTAssertFalse(app.descendants(matching: .any)["onboarding.dots"].exists, "the welcome has no count")
        start.tap()

        let device = app.buttons["onboarding.device"].firstMatch
        XCTAssertTrue(device.waitForExistence(timeout: 5))
        XCTAssertTrue(device.isSelected, "On this device is the recommended answer")
        XCTAssertTrue(app.staticTexts["Step 1 of 3"].exists)
        app.buttons["onboarding.next"].firstMatch.tap()

        let skip = app.buttons["onboarding.skip"].firstMatch
        XCTAssertTrue(skip.waitForExistence(timeout: 5), "the hand step did not show")
        XCTAssertTrue(app.staticTexts["Step 2 of 3"].exists)
        skip.tap()

        let notNow = app.buttons["onboarding.notNow"].firstMatch
        XCTAssertTrue(notNow.waitForExistence(timeout: 5), "the sync step did not show")
        let lan = app.buttons["onboarding.way.lan"].firstMatch
        XCTAssertTrue(lan.isSelected, "Same Wi-Fi is the first way and chosen")
        XCTAssertFalse(app.buttons["onboarding.way.inkstead"].firstMatch.exists, "a way the app cannot offer is left out")
        let finish = app.buttons["onboarding.continue"].firstMatch
        XCTAssertTrue(finish.exists)
        // Not now is the last row; the button then says Not now and finishes with sync off.
        notNow.tap()
        XCTAssertTrue(notNow.isSelected)
        XCTAssertEqual(finish.label, "Not now")
        finish.tap()

        // The first run leaves for the library, and does not come back on the next launch.
        let onboarding = app.descendants(matching: .any)["onboarding"]
        XCTAssertTrue(onboarding.waitForNonExistence(timeout: 10), "the first run did not end")
        app.terminate()
        if let i = app.launchArguments.lastIndex(of: "-ui.onboarding.completed") {
            app.launchArguments.removeSubrange(i...i + 1)
        }
        app.launch()
        XCTAssertFalse(app.buttons["onboarding.start"].waitForExistence(timeout: 5), "the first run showed again")
    }
}
