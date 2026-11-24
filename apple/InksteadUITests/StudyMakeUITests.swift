// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 6 on iPad: "Lasso picks cards" makes a card from a lasso through
/// the side panel (Make A1), tape on a page becomes occlusion cards from
/// the tape card (Tape A2), and a session shows a handwriting card's page
/// beside it (Review A3), the tape card's review (Tape A3) and the summary
/// with the missed cards (Stats A2). With SCREENSHOT_DIR it saves the
/// screens, in the language from STUDY_LANGUAGE.
final class StudyMakeUITests: XCTestCase {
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
    func testLassoCardsTapeAndReview() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the card makers are checked on iPad")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"]
        app.launchArguments += UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()

        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")

        func drag(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) {
            canvas.coordinate(withNormalizedOffset: CGVector(dx: x0, dy: y0))
                .press(forDuration: 0.1, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: x1, dy: y1)))
        }
        // A word of "handwriting" to make a card from.
        drag(0.3, 0.2, 0.55, 0.22)
        sleep(1)

        // Make A1: the lasso picks cards; a tap on the ink opens the panel.
        let lassoCards = app.buttons["editor.lassoCards"].firstMatch
        XCTAssertTrue(lassoCards.waitForExistence(timeout: 5), "Lasso picks cards not in the title bar")
        lassoCards.tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.42, dy: 0.21)).tap()
        var answer = app.textFields["card.answerText"].firstMatch
        if !answer.waitForExistence(timeout: 5) { answer = app.textViews["card.answerText"].firstMatch }
        XCTAssertTrue(answer.waitForExistence(timeout: 5), "the lasso did not open the card panel")
        answer.tap()
        answer.typeText("The pendulum")
        shot("make-panel", app)
        app.buttons["card.save"].firstMatch.tap()
        sleep(2)

        // Tape A2: two strips of tape, then the tape card.
        app.buttons["tool.more"].firstMatch.tap()
        let tape = app.buttons["tool.tape"].firstMatch
        XCTAssertTrue(tape.waitForExistence(timeout: 5), "tape not in More tools")
        tape.tap()
        drag(0.3, 0.45, 0.55, 0.45)
        drag(0.3, 0.6, 0.5, 0.6)
        sleep(1)
        let tapeButton = app.buttons["editor.tape"].firstMatch
        XCTAssertTrue(tapeButton.waitForExistence(timeout: 5), "Tape not in the title bar")
        tapeButton.tap()
        let peel = app.buttons["tape.peelAll"].firstMatch
        XCTAssertTrue(peel.waitForExistence(timeout: 5), "tape card not shown")
        shot("tape-card", app)
        peel.tap()
        sleep(1)
        shot("tape-peeled", app)
        peel.tap()
        app.buttons["tape.make"].firstMatch.tap()
        sleep(2)
        shot("tape-made", app)

        // Study: the cards just made.
        app.buttons["editor.back"].firstMatch.tap()
        let study = app.buttons["sidebar.study"].firstMatch
        for _ in 0..<4 where !(study.exists && study.isHittable) { app.swipeUp() }
        XCTAssertTrue(study.waitForExistence(timeout: 5), "Study not in the sidebar")
        study.tap()
        let start = app.buttons["study.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10), "study overview not shown")
        XCTAssertTrue(app.buttons["study.makeCards"].firstMatch.exists, "Make cards not in the plan")
        start.tap()

        let flip = app.buttons["study.flip"].firstMatch
        let done = app.buttons["study.done"].firstMatch
        var sawSource = false
        var sawTape = false
        var missed = false
        for _ in 0..<40 where !done.exists {
            guard flip.waitForExistence(timeout: 5) else { continue }
            let isTape = app.staticTexts["study.occlusionQuestion"].exists
            if !sawSource, !isTape, app.buttons["study.fromHandwriting"].exists {
                app.buttons["study.sourceButton"].firstMatch.tap()
                if app.otherElements["study.source"].firstMatch.waitForExistence(timeout: 5) {
                    sleep(2)
                    shot("review-source", app)
                    sawSource = true
                    app.buttons["study.source.close"].firstMatch.tap()
                }
            }
            flip.tap()
            if isTape && !sawTape {
                sleep(1)
                shot("tape-review", app)
                sawTape = true
            }
            // One Again, for "Review the cards you missed"; Easy after that.
            let rating = missed ? app.buttons["study.rate.4"].firstMatch : app.buttons["study.rate.1"].firstMatch
            if rating.waitForExistence(timeout: 3) {
                rating.tap()
                missed = true
            }
        }
        XCTAssertTrue(done.waitForExistence(timeout: 10), "summary not shown")
        XCTAssertTrue(sawSource, "no handwriting card showed its page")
        XCTAssertTrue(app.buttons["study.reviewMissed"].firstMatch.exists, "Review the cards you missed not shown")
        sleep(1)
        shot("session-summary", app)
        done.tap()

        // Stats A1, over 7 days.
        let statistics = app.buttons["study.tab.statistics"].firstMatch
        XCTAssertTrue(statistics.waitForExistence(timeout: 5))
        statistics.tap()
        let week = app.buttons["stats.range.7"].firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 5), "range not in the header")
        week.tap()
        sleep(2)
        shot("stats-7-days", app)
    }

    @MainActor
    private func shot(_ name: String, _ app: XCUIApplication) {
        guard let outputDir else { return }
        let appearance = ProcessInfo.processInfo.environment["SCREENSHOT_APPEARANCE"] ?? "light"
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        try? shot.pngRepresentation.write(to: outputDir.appendingPathComponent("ipad-\(language)-\(appearance)-\(name).png"))
    }
}
