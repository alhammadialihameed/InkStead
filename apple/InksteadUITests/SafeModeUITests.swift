// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Safe mode after two early crashes in a row (PLT-14): the app crashes for
/// real a second after launch (`-crash.injectAtLaunch`, debug builds only),
/// twice; the third launch opens in safe mode and offers the reports.
/// Needs the core linked: without it there is no crash folder to count in.
final class SafeModeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTwoEarlyCrashesStartSafeMode() throws {
        let app = XCUIApplication()
        let base = ["-privacy.crashReports", "ask", "-ui.language", "en", "-AppleLanguages", "(en)"]

        for (n, extra) in [["-crash.reset"], []].enumerated() {
            app.launchArguments = base + extra + ["-crash.injectAtLaunch"]
            // UI-15: past the first run.
            app.launchArguments += ["-ui.onboarding.completed", "YES"]
            app.launch()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 30), "launch \(n + 1) didn't crash")
        }

        app.launchArguments = base
        // UI-15: past the first run.
        app.launchArguments += ["-ui.onboarding.completed", "YES"]
        app.launch()
        let safeMode = app.descendants(matching: .any)["crash.safeMode"].firstMatch
        if !safeMode.waitForExistence(timeout: 20) {
            try skipWithoutCore(app)
            XCTFail("no safe mode after two early crashes")
        }
        // Both crashes wait in the prompt, and Not now closes it.
        XCTAssertTrue(app.buttons["crash.send"].firstMatch.exists)
        app.buttons["crash.notNow"].firstMatch.tap()
        XCTAssertTrue(safeMode.waitForNonExistence(timeout: 5))
    }

    /// The stub build keeps no reports and no launch count: Settings › About
    /// then says the core is not linked.
    @MainActor
    private func skipWithoutCore(_ app: XCUIApplication) throws {
        let settings = app.buttons["settings.open"].firstMatch
        guard settings.waitForExistence(timeout: 5) else { return }
        settings.tap()
        let about = app.buttons["settings.about"].firstMatch
        for _ in 0..<6 where !about.waitForExistence(timeout: 2) || !about.isHittable {
            app.swipeUp()
        }
        guard about.exists else { return }
        about.tap()
        let version = app.staticTexts["about.coreVersion"].firstMatch
        if version.waitForExistence(timeout: 5), version.label.localizedCaseInsensitiveContains("not linked") {
            throw XCTSkip("the core is not linked (scripts/link-core.sh)")
        }
    }
}
