// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// UI-15: the first run takes three taps to the library (Get started,
/// Continue, Later), shows only once, and Settings › General shows it again.
final class FirstRunUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFirstRunOpensTheLibraryAndComesBackFromSettings() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui.language", "en", "-AppleLanguages", "(en)", "-ui.onboarding.completed", "NO"]
        app.launch()

        let start = app.buttons["onboarding.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15), "the welcome did not show")
        start.tap()
        XCTAssertTrue(app.buttons["onboarding.device"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["onboarding.device"].firstMatch.isSelected, "On this device is the recommended answer")
        app.buttons["onboarding.next"].firstMatch.tap()
        let later = app.buttons["onboarding.later"].firstMatch
        XCTAssertTrue(later.waitForExistence(timeout: 5), "the sync step did not show")
        XCTAssertTrue(app.buttons["onboarding.sync"].firstMatch.exists)
        later.tap()

        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "the library did not open")
        XCTAssertFalse(app.buttons["onboarding.start"].exists)

        // Not again on the next launch.
        app.terminate()
        app.launchArguments.removeAll { $0 == "-ui.onboarding.completed" || $0 == "NO" }
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["onboarding.start"].waitForExistence(timeout: 2))

        // Settings › General › Show the welcome again.
        app.buttons["settings.open"].firstMatch.tap()
        let again = app.buttons["settings.welcome"].firstMatch
        XCTAssertTrue(again.waitForExistence(timeout: 5))
        again.tap()
        XCTAssertTrue(app.buttons["onboarding.start"].firstMatch.waitForExistence(timeout: 5), "the welcome did not come back")
    }
}
