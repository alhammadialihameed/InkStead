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
        let dismiss = app.buttons["slides.deck.dismiss"].firstMatch
        XCTAssertTrue(app.buttons["slides.deck.present"].firstMatch.waitForExistence(timeout: 10))
        if dismiss.exists { dismiss.tap() }
        LumenSlidesSteps.openSplit(app)
        let chooser = app.descendants(matching: .any)["slides.splitChooser"].firstMatch
        XCTAssertTrue(chooser.waitForExistence(timeout: 10), "no split chooser")
        XCTAssertTrue(app.staticTexts["Each ## heading starts a new slide"].firstMatch.exists, "no line under a way to split")
        app.buttons["slides.split.heading2"].firstMatch.tap()
        XCTAssertTrue(chooser.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["slides.deck.present"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(dismiss.exists)
        LumenSlidesSteps.startDeck(app)
        let counter = app.staticTexts["slides.bar.counter"].firstMatch
        XCTAssertTrue(counter.waitForExistence(timeout: 15), "no bar over the slide")
        XCTAssertTrue(counter.label.hasPrefix("1 / "), counter.label)
        // The whole bar on the screen, End on one line (on an iPhone End wrapped one letter a line).
        let bar = app.descendants(matching: .any)["slides.bar"].firstMatch
        let end = app.buttons["slides.bar.end"].firstMatch
        let screen = app.windows.firstMatch.frame
        XCTAssertTrue(screen.contains(bar.frame), "the bar runs off the screen: \(bar.frame) in \(screen)")
        XCTAssertLessThan(end.frame.height, 60, "End wraps: \(end.frame)")
        app.buttons["slides.bar.next"].firstMatch.tap()
        XCTAssertTrue(counter.label.hasPrefix("2 / "), "Next did not move on: \(counter.label)")
        app.buttons["slides.bar.end"].firstMatch.tap()
        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 10), "End did not return to the note")
    }

    @MainActor
    func testSplitChoicePersistsAcrossReopeningSlides() throws {
        let app = LumenSlidesSteps.launch()
        LumenSlidesSteps.present(app, note: "The pendulum")
        LumenSlidesSteps.openSplit(app)
        let chooser = app.descendants(matching: .any)["slides.splitChooser"].firstMatch
        XCTAssertTrue(chooser.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["slides.split.strip"].firstMatch.exists, "no preview strip")
        app.buttons["slides.split.heading2"].firstMatch.tap()
        XCTAssertTrue(chooser.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["slides.deck.present"].firstMatch.waitForExistence(timeout: 10))

        // Return to the note and open Slides again: the stored split stays selected.
        app.buttons.matching(NSPredicate(format: "label == 'Edit the note'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["markdown.more"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["markdown.more"].firstMatch.tap()
        let present = app.buttons["markdown.more.present"].firstMatch
        XCTAssertTrue(present.waitForExistence(timeout: 5), "no Present in More")
        present.tap()
        LumenSlidesSteps.openSplit(app)
        let h2 = app.buttons["slides.split.heading2"].firstMatch
        XCTAssertTrue(h2.waitForExistence(timeout: 10))
        XCTAssertTrue(h2.isSelected, "stored slide split did not persist across reopening")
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
        let app = LumenSlidesSteps.launch(language: language, extra: ["-ui.theme", theme, "-lumen.slides.explanationDismissed", "NO"])
        let note = language == "ar" ? "ملاحظات المحاضرة" : "The pendulum"
        LumenSlidesSteps.present(app, note: note)
        LumenSlidesSteps.openSplit(app)
        XCTAssertTrue(app.descendants(matching: .any)["slides.splitChooser"].firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        try capture("1-split", app)
        app.buttons[language == "ar" ? "slides.split.heading1" : "slides.split.heading2"].firstMatch.tap()
        XCTAssertTrue(app.buttons["slides.deck.present"].firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        try capture("1-deck", app)
        let dismiss = app.buttons["slides.deck.dismiss"].firstMatch
        if dismiss.exists { dismiss.tap() }
        let second = app.buttons["slides.deck.1"].firstMatch
        if second.exists {
            second.press(forDuration: 0.8)
            let first = app.buttons["slides.deck.first"].firstMatch
            XCTAssertTrue(first.waitForExistence(timeout: 5))
            first.tap()
            try capture("1-deck-selected", app)
            app.buttons["slides.deck.0"].firstMatch.press(forDuration: 0.8)
            XCTAssertTrue(first.waitForExistence(timeout: 5))
            first.tap()
        }
        LumenSlidesSteps.startDeck(app)
        XCTAssertTrue(app.staticTexts["slides.bar.counter"].firstMatch.waitForExistence(timeout: 15))
        // The slide is a web view on the black stage: wait until its text is there, not a fixed time (the dark picture
        // of the first run was taken before WebKit had drawn).
        XCTAssertTrue(LumenSlidesSteps.slideText(app, note).waitForExistence(timeout: 15), "the slide did not draw")
        sleep(1)
        try capture("2-slide", app)
        app.buttons["slides.laser"].firstMatch.tap()
        sleep(1)
        try capture("3-laser", app)
        app.buttons["slides.pen"].firstMatch.tap()
        try capture("4-pen", app)
        app.buttons["slides.more"].firstMatch.tap()
        app.buttons["slides.view.presenter"].firstMatch.tap()
        XCTAssertTrue(app.buttons["slides.timer.pause"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["slides.timer.pause"].firstMatch.tap()
        app.buttons["slides.timer.reset"].firstMatch.tap()
        app.buttons["slides.notes.larger"].firstMatch.tap()
        try capture("5-presenter", app)
        app.buttons["slides.presenter.export"].firstMatch.tap()
        XCTAssertTrue(app.buttons["slides.pdf.handout"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["slides.pdf.handout"].firstMatch.tap()
        try capture("6-export", app)
        app.buttons["slides.pdf.cancel"].firstMatch.tap()
        app.buttons["slides.view.slide"].firstMatch.tap()
        app.buttons["slides.bar.end"].firstMatch.tap()
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}

/// How long the first slide takes to draw after the split is chosen, in the light and the dark theme, with the Lumen
/// chrome and without, three times each. The time includes loading the deck and the test's own polling, the same in
/// every look, so the test compares the looks: the dark slide may take no visibly longer than the light one, and the
/// Lumen chrome no longer than the classic slide show. The times are printed and attached for the review.
final class LumenSlidesTimingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        // A measurement for the design review, not a check for every run: twelve launches, and on a Mac shared by
        // several simulators one launch can take seconds longer (light 2.6 to 4.7 s, dark 2.9 to 6.1 s on 2026-12-12).
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SLIDES_TIMING"] == "1",
                          "SLIDES_TIMING is not set: a review measurement, run on purpose")
    }

    @MainActor
    func testTheFirstSlideDrawsAsSoonInEveryLook() throws {
        var medians: [String: Double] = [:]
        var lines: [String] = []
        for lumen in [true, false] {
            for theme in ["light", "dark"] {
                var times: [Double] = []
                for _ in 0..<3 {
                    let app = LumenSlidesSteps.launch(extra: ["-ui.theme", theme], lumen: lumen)
                    LumenSlidesSteps.present(app, note: "The pendulum")
                    if lumen { LumenSlidesSteps.openSplit(app) }
                    let level2 = app.buttons["slides.split.heading2"].firstMatch
                    XCTAssertTrue(level2.waitForExistence(timeout: 10), "no split chooser")
                    let text = LumenSlidesSteps.slideText(app, "The pendulum")
                    // Only Lumen returns to a deck preview after choosing the split. Compare
                    // the tap that starts presenting in both looks, and also bound the full path.
                    let pathStart = Date()
                    let trigger: XCUIElement
                    if lumen {
                        level2.tap()
                        trigger = app.buttons["slides.deck.present"].firstMatch
                        XCTAssertTrue(trigger.waitForExistence(timeout: 10), "no Present after choosing the split")
                    } else {
                        trigger = level2
                    }
                    let start = Date()
                    trigger.tap()
                    XCTAssertTrue(text.waitForExistence(timeout: 15), "the slide did not draw (\(theme), lumen \(lumen))")
                    let drawn = Date()
                    XCTAssertLessThan(drawn.timeIntervalSince(pathStart), 10, "split through first slide (\(theme), lumen \(lumen))")
                    times.append(drawn.timeIntervalSince(start))
                    app.terminate()
                }
                let key = "\(theme)-\(lumen ? "on" : "off")"
                medians[key] = times.sorted()[1]
                let line = String(format: "slides first draw, %@, lumen %@: %@ s (median %.2f)", theme, lumen ? "on" : "off",
                                  times.map { String(format: "%.2f", $0) }.joined(separator: " / "), times.sorted()[1])
                print(line)
                lines.append(line)
                XCTAssertLessThan(times.max() ?? 0, 10, line)
            }
        }
        let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
        attachment.name = "slides-first-draw"
        attachment.lifetime = .keepAlways
        add(attachment)
        // A second is the margin of a loaded Mac between launches; a slide black for a visible moment in one look only
        // would stand out above it.
        for lumen in ["on", "off"] {
            XCTAssertLessThan(medians["dark-\(lumen)"]!, medians["light-\(lumen)"]! + 1, "dark is slower, lumen \(lumen)")
        }
        for theme in ["light", "dark"] {
            XCTAssertLessThan(medians["\(theme)-on"]!, medians["\(theme)-off"]! + 1, "Lumen is slower, \(theme)")
        }
    }
}

/// Steps to a note's slides with the Lumen look.
enum LumenSlidesSteps {
    @MainActor
    static func openSplit(_ app: XCUIApplication) {
        let more = app.buttons["slides.deck.more"].firstMatch
        XCTAssertTrue(app.buttons["slides.deck.present"].firstMatch.waitForExistence(timeout: 10))
        if more.exists { more.tap() }
        let split = app.buttons["slides.deck.split"].firstMatch
        XCTAssertTrue(split.waitForExistence(timeout: 10))
        split.tap()
    }

    @MainActor
    static func startDeck(_ app: XCUIApplication) {
        let present = app.buttons["slides.deck.present"].firstMatch
        XCTAssertTrue(present.waitForExistence(timeout: 10))
        present.tap()
    }

    /// Text of the slide's own page, inside its web view.
    @MainActor
    static func slideText(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
    }

    @MainActor
    static func launch(language: String = "en", extra: [String] = [], lumen: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.fresh", "-demo.seed"] + UITestLaunch.fresh(language: language)
            + ["-markdown.editorMode", "advanced"] + (lumen ? ["-lumen.slides"] : []) + extra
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
            // The restored editor can cover All notes after the first sidebar tap.
            // A swipe on that canvas draws a stroke instead of scrolling the grid.
            let library = app.buttons["workspace.library"].firstMatch
            if library.exists, library.isHittable {
                library.tap()
            } else if grid.exists, grid.isHittable {
                grid.swipeUp(velocity: .slow)
            }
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
