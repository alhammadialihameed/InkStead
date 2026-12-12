// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The Lumen first run (`-lumen.all`, Debug builds): the welcome shows the mark and the promises, the steps count
/// with dots, and Start, Continue, Skip, then Not now and its button open the library and finish the first run.
final class LumenFirstRunUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func shot(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "first-run-" + name
        image.lifetime = .keepAlways
        add(image)
    }

    @MainActor
    func testWelcomeLanguageAndReturningRoute() throws {
        let app = XCUIApplication()
        let environment = ProcessInfo.processInfo.environment
        let language = environment["SCREENSHOT_LANGUAGE"] ?? "ar"
        let theme = environment["SCREENSHOT_THEME"] ?? "dark"
        app.launchArguments += UITestLaunch.fresh(language: language, firstRunDone: false)
            + ["-ui.onboarding.completed", "NO", "-pen.writingHand", "", "-lumen.all", "-ui.theme", theme]
        UITestLaunch.silenceLogs(app)
        app.launch()
        let chooser = app.descendants(matching: .any)["onboarding.language"].firstMatch
        XCTAssertTrue(chooser.waitForExistence(timeout: 15))
        let returning = app.buttons["onboarding.returning"].firstMatch
        XCTAssertTrue(returning.waitForExistence(timeout: 5))
        shot(app, "welcome-" + language + "-" + theme)
        chooser.tap()
        let target = language == "en" ? "Nederlands" : "English"
        let option = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", target)).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        shot(app, "language-" + language + "-" + theme)
        option.tap()
        XCTAssertTrue(app.buttons["onboarding.start"].firstMatch.waitForExistence(timeout: 5))
        returning.tap()
        XCTAssertTrue(app.buttons["onboarding.skip"].firstMatch.waitForExistence(timeout: 5))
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
        let language = app.descendants(matching: .any)["onboarding.language"].firstMatch
        let returning = app.buttons["onboarding.returning"].firstMatch
        XCTAssertTrue(language.waitForExistence(timeout: 5))
        XCTAssertTrue(returning.exists)
        XCTAssertLessThanOrEqual(language.frame.maxY, start.frame.minY + 1)
        XCTAssertGreaterThanOrEqual(language.frame.height, 44)
        XCTAssertGreaterThanOrEqual(returning.frame.height, 44)
        if app.frame.width >= 768 {
            XCTAssertEqual(start.frame.midY, returning.frame.midY, accuracy: 1)
        } else {
            XCTAssertGreaterThan(returning.frame.minY, start.frame.maxY)
        }
        shot(app, "welcome")
        start.tap()

        let device = app.buttons["onboarding.device"].firstMatch
        XCTAssertTrue(device.waitForExistence(timeout: 5))
        XCTAssertTrue(device.isSelected, "On this device is the recommended answer")
        XCTAssertTrue(app.staticTexts["Step 1 of 3"].exists)
        shot(app, "location")
        app.buttons["onboarding.next"].firstMatch.tap()

        let skip = app.buttons["onboarding.skip"].firstMatch
        XCTAssertTrue(skip.waitForExistence(timeout: 5), "the hand step did not show")
        XCTAssertTrue(app.staticTexts["Step 2 of 3"].exists)
        shot(app, "hand")
        skip.tap()

        let notNow = app.buttons["onboarding.notNow"].firstMatch
        XCTAssertTrue(notNow.waitForExistence(timeout: 5), "the sync step did not show")
        let lan = app.buttons["onboarding.way.lan"].firstMatch
        XCTAssertTrue(lan.isSelected, "Same Wi-Fi is the first way and chosen")
        XCTAssertFalse(app.buttons["onboarding.way.inkstead"].firstMatch.exists, "a way the app cannot offer is left out")
        let finish = app.buttons["onboarding.continue"].firstMatch
        XCTAssertTrue(finish.exists)
        // Not now is the last row; the button then says Not now and finishes with sync off.
        shot(app, "sync")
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
