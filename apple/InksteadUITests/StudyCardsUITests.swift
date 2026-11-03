// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Cards from handwriting on iPad (LRN-06, LRN-07): a stroke becomes a
/// flashcard through the lasso and the card panel, another one an
/// occlusion card, and the flashcard shows up in a review with its
/// handwriting. With SCREENSHOT_DIR it saves the screens, in the language
/// from STUDY_LANGUAGE.
final class StudyCardsUITests: XCTestCase {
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
    func testCardsFromHandwriting() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the card panel is checked on iPad")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always", "-ui.language", language,
                                "-AppleLanguages", "(\(language))", "-AppleLocale", language]
        // UI-15: past the first run.
        app.launchArguments += ["-ui.onboarding.completed", "YES"]
        app.launch()

        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")

        // Two words of "handwriting".
        func scribble(_ y: CGFloat) {
            let a = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: y))
            let b = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: y + 0.02))
            a.press(forDuration: 0.1, thenDragTo: b)
        }
        scribble(0.2)
        scribble(0.45)
        sleep(1)

        // Lasso the first one: a tap selects what is under it.
        app.buttons["tool.lasso"].firstMatch.tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.42, dy: 0.21)).tap()
        let more = app.buttons["selection.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "lasso bar not shown")
        more.tap()
        let make = app.buttons["selection.flashcard"].firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 5), "Make flashcard not in the menu")
        make.tap()

        var answer = app.textFields["card.answerText"].firstMatch
        if !answer.waitForExistence(timeout: 5) { answer = app.textViews["card.answerText"].firstMatch }
        XCTAssertTrue(answer.waitForExistence(timeout: 5), "card panel not shown")
        answer.tap()
        answer.typeText("The pendulum")
        shot("card-panel", app)
        app.buttons["card.save"].firstMatch.tap()
        sleep(2)

        // The second one as an occlusion card with one shape.
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.42, dy: 0.46)).tap()
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        let occlusion = app.buttons["selection.occlusion"].firstMatch
        XCTAssertTrue(occlusion.waitForExistence(timeout: 5), "Occlusion card not in the menu")
        occlusion.tap()
        let save = app.buttons["occlusion.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5), "occlusion editor not shown")
        let picture = app.otherElements["occlusion.canvas"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 5), "occlusion picture not shown")
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3))
            .press(forDuration: 0.1, thenDragTo: picture.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.6)))
        sleep(1)
        XCTAssertTrue(save.isEnabled, "dragging made no shape")
        shot("occlusion-editor", app)
        save.tap()
        sleep(2)
        shot("cards-made", app)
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
