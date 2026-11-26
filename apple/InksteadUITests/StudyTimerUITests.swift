// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The study timer and focus mode (LRN-09, LRN-10): a focus block starts
/// from the Study place and shows as the floating timer, pauses and goes
/// on, and a review runs in focus mode. With SCREENSHOT_DIR it saves the
/// screens, in the language from STUDY_LANGUAGE.
final class StudyTimerUITests: XCTestCase {
    private var outputDir: URL?
    private var language = "en"

    override func setUpWithError() throws {
        continueAfterFailure = false
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            outputDir = URL(fileURLWithPath: dir, isDirectory: true)
            try FileManager.default.createDirectory(at: outputDir!, withIntermediateDirectories: true)
        }
        language = ProcessInfo.processInfo.environment["STUDY_LANGUAGE"] ?? "en"
    }

    @MainActor
    func testTimerAndFocus() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"]
        // UI-15: past the first run, in a new library.
        app.launchArguments += UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 10), "app did not start")
        if PhoneLibrary.usesTabletShell(app) {
            let study = app.buttons["sidebar.study"].firstMatch
            for _ in 0..<4 where !(study.exists && study.isHittable) { app.swipeUp() }
            study.tap()
        } else {
            PhoneTabs.tab(app, 2).tap()
        }
        let timerButton = app.buttons["study.timer"].firstMatch
        XCTAssertTrue(timerButton.waitForExistence(timeout: 10), "Study timer button not shown")
        timerButton.tap()
        allowNotifications()

        // Study timer starts a focus block and opens the timer's panel (flow 6, F2).
        let pause = app.buttons["timer.pause"].firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 10), "timer panel not shown")
        sleep(2)
        shot("timer-running", app)
        pause.tap()
        sleep(1)
        shot("timer-paused", app)
        pause.tap()
        app.buttons["timer.panel.done"].firstMatch.tap()
        // The timer stays in Study's title bar and opens the panel again (F1).
        let pill = app.buttons["study.timerPill"].firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 5), "timer not in Study's title bar")
        pill.tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 5), "the title bar's timer did not open the panel")
        app.buttons["timer.panel.done"].firstMatch.tap()

        // A review in focus mode; focus mode is for the iPad, the iPhone has the system's Focus (F3).
        app.buttons["study.start"].firstMatch.tap()
        XCTAssertTrue(app.buttons["study.flip"].firstMatch.waitForExistence(timeout: 10), "session not shown")
        let focus = app.buttons["study.focus"].firstMatch
        guard PhoneLibrary.usesTabletShell(app) else {
            XCTAssertFalse(focus.exists, "Focus offered on the iPhone")
            return
        }
        // Focus sits in the session's bar (flow 6).
        XCTAssertTrue(focus.waitForExistence(timeout: 5), "Focus not in the session bar")
        focus.tap()
        let leave = app.buttons["focus.leave"].firstMatch
        XCTAssertTrue(leave.waitForExistence(timeout: 5), "focus mode not shown")
        sleep(1)
        shot("focus-review", app)
        leave.tap()
        XCTAssertTrue(app.buttons["study.flip"].firstMatch.exists)
    }

    /// The system's question for notifications: allow.
    @MainActor
    private func allowNotifications() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        if alert.waitForExistence(timeout: 4) {
            alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
        }
    }

    @MainActor
    private func shot(_ name: String, _ app: XCUIApplication) {
        guard let outputDir else { return }
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let appearance = ProcessInfo.processInfo.environment["SCREENSHOT_APPEARANCE"] ?? "light"
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        try? shot.pngRepresentation.write(to: outputDir.appendingPathComponent("\(device)-\(language)-\(appearance)-\(name).png"))
    }
}
