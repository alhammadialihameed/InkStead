// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// UI-15 and flow 11: the first run takes four taps to the library (Get
/// started, Continue, Skip the hand, Later), shows only once, and Settings ›
/// General shows it again. The hand step keeps the picked hand.
final class FirstRunUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFirstRunOpensTheLibraryAndComesBackFromSettings() throws {
        let app = XCUIApplication()
        // No hand chosen before (a run before this one may have picked one).
        app.launchArguments += UITestLaunch.fresh(firstRunDone: false) + ["-ui.onboarding.completed", "NO", "-pen.writingHand", ""]
        app.launch()

        let start = app.buttons["onboarding.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15), "the welcome did not show")
        start.tap()
        XCTAssertTrue(app.buttons["onboarding.device"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["onboarding.device"].firstMatch.isSelected, "On this device is the recommended answer")
        XCTAssertTrue(app.staticTexts["Step 1 of 3"].exists)
        app.buttons["onboarding.next"].firstMatch.tap()
        // Flow 11: Step 2 of 3, the hand and pen; Skip leaves it not set.
        let skip = app.buttons["onboarding.skip"].firstMatch
        XCTAssertTrue(skip.waitForExistence(timeout: 5), "the hand step did not show")
        XCTAssertTrue(app.staticTexts["Step 2 of 3"].exists)
        XCTAssertFalse(app.buttons["onboarding.handNext"].firstMatch.isEnabled, "Continue waits for a hand")
        skip.tap()
        let later = app.buttons["onboarding.later"].firstMatch
        XCTAssertTrue(later.waitForExistence(timeout: 5), "the sync step did not show")
        XCTAssertTrue(app.buttons["onboarding.sync"].firstMatch.exists)
        later.tap()

        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "the library did not open")
        XCTAssertFalse(app.buttons["onboarding.start"].exists)

        // Not again on the next launch.
        app.terminate()
        if let i = app.launchArguments.lastIndex(of: "-ui.onboarding.completed") {
            app.launchArguments.removeSubrange(i...i + 1)
        }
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

    /// The hand step: a hand is picked, the practice strip draws and clears,
    /// No pen switches to the finger, and the hand is in Settings afterwards.
    @MainActor
    func testHandStepKeepsTheHandAndTheStripDraws() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(firstRunDone: false) + ["-ui.onboarding.completed", "NO", "-pen.writingHand", ""]
        app.launch()

        let start = app.buttons["onboarding.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15), "the welcome did not show")
        start.tap()
        app.buttons["onboarding.next"].firstMatch.tap()
        let left = app.buttons["onboarding.hand.left"].firstMatch
        XCTAssertTrue(left.waitForExistence(timeout: 5), "the hand cards did not show")

        // An earlier run may have left drawing with the finger on: back to the pen first.
        let usePen = app.buttons["onboarding.usePen"].firstMatch
        if usePen.exists { usePen.tap() }
        app.buttons["onboarding.noPen"].firstMatch.tap()
        XCTAssertTrue(app.buttons["onboarding.usePen"].firstMatch.waitForExistence(timeout: 3), "No pen did not switch to the finger")
        let strip = app.otherElements["onboarding.strip"].firstMatch
        let a = strip.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6))
        a.press(forDuration: 0.1, thenDragTo: strip.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)))
        let clear = app.buttons["onboarding.clearStrip"].firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: 3), "the strip did not draw")
        clear.tap()
        XCTAssertFalse(clear.waitForExistence(timeout: 1))

        left.tap()
        XCTAssertTrue(left.isSelected)
        let next = app.buttons["onboarding.handNext"].firstMatch
        XCTAssertTrue(next.isEnabled)
        next.tap()
        let later = app.buttons["onboarding.later"].firstMatch
        XCTAssertTrue(later.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Step 3 of 3"].exists)
        later.tap()

        // Settings › Pen and handwriting shows the left hand.
        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let pen = app.buttons["settings.group.pen"].firstMatch
        XCTAssertTrue(pen.waitForExistence(timeout: 5))
        pen.tap()
        let card = app.buttons["settings.hand.left"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "the Writing hand cards are missing")
        XCTAssertTrue(card.isSelected)
    }
}
