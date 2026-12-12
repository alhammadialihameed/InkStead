// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Slides in Lumen (`-lumen.slides`, Debug builds): Present on a note without slide dividers shows the split chooser
/// with what each way does; a choice shows the slide with the solid control bar at its foot, which moves between
/// slides and ends the presentation. `LumenSlidesShotsUITests` takes the review pictures with SCREENSHOT_DIR.
final class LumenSlidesUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTheChooserAndTheBarOverTheSlide() throws {
        let app = LumenSlidesSteps.launch()
        LumenSlidesSteps.present(app, note: "The pendulum")
        let chooser = app.descendants(matching: .any)["slides.splitChooser"].firstMatch
        XCTAssertTrue(chooser.waitForExistence(timeout: 10), "no split chooser")
        XCTAssertTrue(app.staticTexts["Each ## heading starts a new slide"].firstMatch.exists, "no line under a way to split")
        app.buttons["slides.split.heading2"].firstMatch.tap()
        let counter = app.staticTexts["slides.bar.counter"].firstMatch
        XCTAssertTrue(counter.waitForExistence(timeout: 15), "no bar over the slide")
        XCTAssertTrue(counter.label.hasPrefix("1 / "), counter.label)
        app.buttons["slides.bar.next"].firstMatch.tap()
        XCTAssertTrue(counter.label.hasPrefix("2 / "), "Next did not move on: \(counter.label)")
        app.buttons["slides.bar.end"].firstMatch.tap()
        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 10), "End did not return to the note")
    }
}

/// The review pictures of Slides in Lumen: the split chooser and the slide with its bar. Runs only with SCREENSHOT_DIR;
/// SCREENSHOT_THEME and SCREENSHOT_LANGUAGE choose the look and name the files.
final class LumenSlidesShotsUITests: XCTestCase {
    private var outputDir: URL!
    private var theme = "light"
    private var language = "en"

    override func setUpWithError() throws {
        continueAfterFailure = false
        let environment = ProcessInfo.processInfo.environment
        guard let dir = environment["SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("SCREENSHOT_DIR is not set: review pictures only")
        }
        outputDir = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        theme = environment["SCREENSHOT_THEME"] ?? "light"
        language = environment["SCREENSHOT_LANGUAGE"] ?? "en"
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
    }

    override func tearDown() {
        // The Arabic start leaves its language in the library's synced settings: an English start on a fresh library
        // after it, so the next test's app comes up in English.
        if language == "ar" {
            MainActor.assumeIsolated {
                let app = XCUIApplication()
                app.launchArguments += UITestLaunch.fresh(language: "en")
                UITestLaunch.silenceLogs(app)
                app.launch()
                _ = app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 20)
                app.terminate()
            }
        }
        super.tearDown()
    }

    @MainActor
    func testCaptureSlides() throws {
        let app = LumenSlidesSteps.launch(language: language, extra: ["-ui.theme", theme])
        let note = language == "ar" ? "ملاحظات المحاضرة" : "The pendulum"
        LumenSlidesSteps.present(app, note: note)
        XCTAssertTrue(app.descendants(matching: .any)["slides.splitChooser"].firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        try capture("1-split", app)
        app.buttons[language == "ar" ? "slides.split.heading1" : "slides.split.heading2"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["slides.bar.counter"].firstMatch.waitForExistence(timeout: 15))
        sleep(2)
        try capture("2-slide", app)
        app.buttons["slides.laser"].firstMatch.tap()
        sleep(1)
        try capture("3-laser", app)
        app.buttons["slides.bar.end"].firstMatch.tap()
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}

/// Steps to a note's slides with the Lumen look.
enum LumenSlidesSteps {
    @MainActor
    static func launch(language: String = "en", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"] + UITestLaunch.fresh(language: language)
            + ["-markdown.editorMode", "advanced", "-lumen.slides"] + extra
        UITestLaunch.silenceLogs(app)
        app.launch()
        return app
    }

    /// Opens the note whose tile's name starts with `note` from All notes, then More › Present.
    @MainActor
    static func present(_ app: XCUIApplication, note: String) {
        LibraryTestSteps.showAllNotes(app)
        let tile = app.buttons.matching(NSPredicate(format: "identifier == 'library.note' AND label BEGINSWITH %@", note)).firstMatch
        let grid = app.scrollViews.containing(NSPredicate(format: "identifier BEGINSWITH 'library.'")).firstMatch
        for _ in 0..<10 where !(tile.waitForExistence(timeout: 2) && tile.isHittable) {
            if grid.exists { grid.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
        }
        XCTAssertTrue(tile.exists, "\(note) is not in All notes")
        tile.tap()
        let more = app.buttons["markdown.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "editor not shown")
        more.tap()
        let present = app.buttons["markdown.more.present"].firstMatch
        XCTAssertTrue(present.waitForExistence(timeout: 5), "no Present in More")
        present.tap()
    }
}
