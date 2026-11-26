// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// A quiz from the sample decks (LRN-08): set up, answered to the end,
/// the score shown. With SCREENSHOT_DIR it saves the screens, in the
/// language from STUDY_LANGUAGE.
final class QuizUITests: XCTestCase {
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
    func testTakeAQuiz() throws {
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
        // Quiz is in the Study header's More menu (flow 6: the plan's third
        // button is Make cards).
        let menu = app.buttons["study.menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "Study's More menu not shown")
        menu.tap()
        let quiz = app.buttons["study.quiz"].firstMatch
        XCTAssertTrue(quiz.waitForExistence(timeout: 5), "Quiz not in the More menu")
        quiz.tap()
        let start = app.buttons["quiz.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5), "quiz setup not shown")
        sleep(1)
        shot("quiz-setup", app)
        start.tap()

        let score = app.staticTexts["quiz.score"].firstMatch
        var shots: Set<String> = []
        for _ in 0..<30 where !score.exists {
            let next = app.buttons["quiz.next"].firstMatch
            if next.exists { next.tap(); continue }
            if app.buttons["quiz.option.0"].firstMatch.waitForExistence(timeout: 2) {
                if shots.insert("choice").inserted { shot("quiz-choice", app) }
                app.buttons["quiz.option.0"].firstMatch.tap()
            } else if app.textFields["quiz.answer"].firstMatch.exists {
                let field = app.textFields["quiz.answer"].firstMatch
                field.tap()
                field.typeText("Hertz")
                if shots.insert("type").inserted { shot("quiz-type", app) }
                app.buttons["quiz.check"].firstMatch.tap()
            } else if app.buttons["quiz.check"].firstMatch.exists {
                if shots.insert("match").inserted { shot("quiz-match", app) }
                app.buttons["quiz.check"].firstMatch.tap()
            }
            // "Almost right" or a self-graded drawing: count it wrong.
            let no = app.buttons.matching(NSPredicate(format: "label IN %@", ["No", "Nee", "لا", "Wrong", "Fout", "خطأ"])).firstMatch
            if no.exists && !app.buttons["quiz.next"].firstMatch.exists { no.tap() }
            _ = app.buttons["quiz.next"].firstMatch.waitForExistence(timeout: 3)
            if shots.insert("checked").inserted { shot("quiz-checked", app) }
        }
        XCTAssertTrue(score.waitForExistence(timeout: 5), "quiz did not end")
        sleep(1)
        shot("quiz-results", app)
        app.buttons["quiz.done"].firstMatch.tap()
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
