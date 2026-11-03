// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The study screens of M7 with the sample decks: the overview, a review
/// session (question, answer, ratings), the session summary and the
/// statistics. Without SCREENSHOT_DIR it only checks that a whole session
/// can be studied; with it, it also saves the screens for review, in the
/// language from STUDY_LANGUAGE (en, nl or ar) and with the appearance name
/// in SCREENSHOT_APPEARANCE (set the simulator's appearance first).
final class StudyUITests: XCTestCase {
    private var outputDir: URL?
    private var language = "en"
    private var isPad = true

    override func setUpWithError() throws {
        continueAfterFailure = false
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            outputDir = URL(fileURLWithPath: dir, isDirectory: true)
            try FileManager.default.createDirectory(at: outputDir!, withIntermediateDirectories: true)
        }
        language = ProcessInfo.processInfo.environment["STUDY_LANGUAGE"] ?? "en"
    }

    @MainActor
    func testStudyASession() throws {
        let app = launch()
        openStudy(app)
        let start = app.buttons["study.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10), "study overview not shown")
        sleep(1)
        shot("study-overview", app)

        start.tap()
        let flip = app.buttons["study.flip"].firstMatch
        XCTAssertTrue(flip.waitForExistence(timeout: 10), "session not shown")
        sleep(1)
        shot("study-question", app)
        flip.tap()
        let good = app.buttons["study.rate.3"].firstMatch
        XCTAssertTrue(good.waitForExistence(timeout: 5), "rating buttons not shown")
        sleep(1)
        shot("study-answer", app)

        // Easy until the session ends: new cards graduate at once.
        let done = app.buttons["study.done"].firstMatch
        for _ in 0..<40 where !done.exists {
            if flip.exists { flip.tap() }
            let easy = app.buttons["study.rate.4"].firstMatch
            if easy.waitForExistence(timeout: 3) { easy.tap() }
        }
        XCTAssertTrue(done.waitForExistence(timeout: 10), "summary not shown")
        sleep(1)
        shot("study-summary", app)
        done.tap()

        // Statistics, the second tab.
        let tabs = app.segmentedControls["study.tabs"].firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 5))
        tabs.buttons.element(boundBy: 1).tap()
        sleep(2)
        shot("study-stats", app)
    }

    @MainActor
    private func launch() -> XCUIApplication {
        isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed", "-ui.language", language, "-AppleLanguages", "(\(language))", "-AppleLocale", language]
        // UI-15: past the first run.
        app.launchArguments += ["-ui.onboarding.completed", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 10), "app did not start")
        return app
    }

    @MainActor
    private func openStudy(_ app: XCUIApplication) {
        if isPad {
            let study = app.buttons["sidebar.study"].firstMatch
            for _ in 0..<4 where !(study.exists && study.isHittable) {
                app.swipeUp()
            }
            XCTAssertTrue(study.waitForExistence(timeout: 5), "Study not in the sidebar")
            study.tap()
        } else {
            // Tabs by position, so this works in every language.
            app.tabBars.buttons.element(boundBy: 2).tap()
        }
    }

    @MainActor
    private func shot(_ name: String, _ app: XCUIApplication) {
        guard let outputDir else { return }
        let device = isPad ? "ipad" : "iphone"
        let appearance = ProcessInfo.processInfo.environment["SCREENSHOT_APPEARANCE"] ?? "light"
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "\(device)-\(language)-\(appearance)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
        try? shot.pngRepresentation.write(to: outputDir.appendingPathComponent("\(device)-\(language)-\(appearance)-\(name).png"))
    }
}
