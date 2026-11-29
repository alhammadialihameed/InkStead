// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 11's kept row (owner-kept-rows.md): the language on the welcome screen. Nederlands chosen there turns the
/// welcome Dutch at once ("Aan de slag"); English turns it back. A menu on an iPad, a short sheet on an iPhone.
final class OnboardingKeptRowsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testTheWelcomeSwitchesTheAppsLanguage() {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(language: "en", firstRunDone: false)
            + ["-ui.onboarding.completed", "NO"]
        UITestLaunch.silenceLogs(app)
        app.launch()

        let start = app.buttons["onboarding.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15), "the welcome did not show")
        XCTAssertEqual(start.label, "Get started")

        pick(app, "Nederlands")
        let dutch = NSPredicate(format: "label == %@", "Aan de slag")
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: dutch, object: start)], timeout: 5), .completed,
                       "the welcome is not Dutch after Nederlands: \(start.label)")

        // Back to English, as the next test expects.
        pick(app, "English")
        let english = NSPredicate(format: "label == %@", "Get started")
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: english, object: start)], timeout: 5), .completed,
                       "the welcome is not English again: \(start.label)")
    }

    /// The language button, then a language by its own name (the list shows each in its own language).
    @MainActor
    private func pick(_ app: XCUIApplication, _ name: String) {
        let language = app.buttons["onboarding.language"].firstMatch
        XCTAssertTrue(language.waitForExistence(timeout: 5), "no language on the welcome")
        language.tap()
        let item = app.buttons[name].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "\(name) not in the language choice")
        item.tap()
        // On an iPhone the sheet closes itself; a Done left over is tapped.
        let done = app.buttons["Done"].firstMatch
        if UIDevice.current.userInterfaceIdiom == .phone, done.waitForExistence(timeout: 1) { done.tap() }
    }
}
