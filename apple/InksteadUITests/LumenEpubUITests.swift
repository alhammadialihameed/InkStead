// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The ePub reader in the Lumen design (`-lumen.all`, Debug builds): the same reader with the Lumen bars, progress line
/// and reading settings, and pages that turn the book's way: a right-to-left book goes forward from the left edge.
final class LumenEpubUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ demo: String, language: String = "en", theme: String? = nil) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.fresh"]
        app.launchArguments += [demo, "-lumen.all"] + UITestLaunch.fresh(language: language)
        if let theme {
            // The font and colour are saved per book, outside the reset demo library.
            let book = "epub.book.Letters from the sea.epub"
            app.launchArguments += ["-ui.theme", theme, "-\(book).themeChoice", "auto", "-epub.themeChoice", "auto",
                                    "-\(book).font", "1.0", "-documents.bookText", "100"]
        }
        UITestLaunch.silenceLogs(app)
        app.launch()
        return app
    }

    @MainActor
    private func open(_ app: XCUIApplication, book: String) throws {
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: book), "\(book) is not in the library")
        let title = app.descendants(matching: .any)["epub.title"].firstMatch
        let opened = title.waitForExistence(timeout: 20)
        if app.descendants(matching: .any)["epub.unavailable"].exists {
            throw XCTSkip("this build has no ePub reader (the Readium packages)")
        }
        XCTAssertTrue(opened, "\(book) did not open")
        XCTAssertGreaterThan(title.frame.width, 0, "The title collapsed between the toolbar buttons")
    }

    /// The page the progress line names ("Page 3 of 9 · …"), in any of the app's digits.
    @MainActor
    private func page(_ app: XCUIApplication) -> Int? {
        let progress = app.descendants(matching: .any)["epub.progress"].firstMatch
        guard progress.waitForExistence(timeout: 10), let value = progress.value as? String else { return nil }
        // The first run of digits, Western or Arabic-Indic, as a number.
        let scalars = value.unicodeScalars.drop { $0.properties.numericType != .decimal }
        let digits = scalars.prefix { $0.properties.numericType == .decimal }
        guard !digits.isEmpty else { return nil }
        return digits.reduce(0) { $0 * 10 + Int($1.properties.numericValue ?? 0) }
    }

    @MainActor
    func testTheReaderHasTheLumenBarsAndSettings() throws {
        let app = launch("-demo.epubReader")
        try open(app, book: "Timekeeping")
        for id in ["epub.back", "epub.contents", "epub.search", "epub.typography", "epub.bookmark", "epub.highlights",
                   "epub.more", "epub.progress"] {
            XCTAssertTrue(app.descendants(matching: .any)[id].firstMatch.waitForExistence(timeout: 5), "no \(id)")
        }
        // Highlights and notes from the bar opens the same panel as from More.
        app.buttons["epub.highlights"].firstMatch.tap()
        let tab = app.descendants(matching: .any)["epub.tab.highlights"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 5), "Highlights and notes did not open")
        XCTAssertTrue(tab.isSelected, "the panel did not open on Highlights and notes")
        let close = app.descendants(matching: .any)["epub.contents.close"].firstMatch
        if close.exists { close.tap() } else { app.swipeDown() }

        // Text and display: the fonts as chips, the page colours as swatches, the same settings.
        let typography = app.buttons["epub.typography"].firstMatch
        if !typography.isHittable { app.swipeDown() }
        typography.tap()
        let serif = app.descendants(matching: .any)["epub.font.serif"].firstMatch
        XCTAssertTrue(serif.waitForExistence(timeout: 5), "no font chips")
        let sepia = app.descendants(matching: .any)["epub.theme.sepia"].firstMatch
        XCTAssertTrue(sepia.exists, "no Sepia page colour")
        sepia.tap()
        XCTAssertTrue(sepia.isSelected, "Sepia is not chosen after a tap")
        XCTAssertTrue(app.descendants(matching: .any)["epub.spacing"].firstMatch.exists, "no line spacing")
        XCTAssertTrue(app.descendants(matching: .any)["epub.margins"].firstMatch.exists, "no margins")
    }

    @MainActor
    func testARightToLeftBookTurnsFromTheLeftEdge() throws {
        let app = launch("-demo.epubArabic", language: "ar")
        try open(app, book: "Letters from the sea")
        let book = app.descendants(matching: .any)["epub.book"].firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 10), "no book")
        // Let the book lay out its pages.
        let first = page(app)
        XCTAssertNotNil(first, "no page on the progress line")

        // Forward in a right-to-left book is the left edge.
        book.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
        let next = expectation(for: NSPredicate { _, _ in (self.page(app) ?? 0) > (first ?? 0) }, evaluatedWith: nil)
        wait(for: [next], timeout: 10)

        // And back from the right edge.
        let after = page(app)
        book.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let back = expectation(for: NSPredicate { _, _ in (self.page(app) ?? 0) < (after ?? 0) }, evaluatedWith: nil)
        wait(for: [back], timeout: 10)
    }
}

extension LumenEpubUITests {
    @MainActor
    func testCaptureReaderAndDisplaySettings() throws {
        let env = ProcessInfo.processInfo.environment
        guard let directory = env["SCREENSHOT_DIR"], !directory.isEmpty else {
            throw XCTSkip("Set SCREENSHOT_DIR for review pictures")
        }
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        let theme = env["SCREENSHOT_THEME"] ?? "light"
        let language = env["SCREENSHOT_LANGUAGE"] ?? "en"
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = launch("-demo.epubArabic", language: language, theme: theme)
        try open(app, book: "Letters from the sea")
        XCTAssertNotNil(page(app))
        func capture(_ name: String) throws {
            let file = "\(pad ? "ipad" : "iphone")-\(language)-\(theme)-\(name).png"
            // The app snapshot crops the landscape spread to its portrait bounds.
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent(file))
        }
        let display = app.buttons["epub.typography"].firstMatch
        if pad {
            // The longer lighthouse chapter at large print flows across the spread.
            display.tap()
            let larger = app.buttons["epub.size.larger"].firstMatch
            XCTAssertTrue(larger.waitForExistence(timeout: 5))
            // Start from the default size each time so repeated captures never reach 300%.
            for _ in 0..<4 { larger.tap() }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
            XCTAssertTrue(larger.waitForNonExistence(timeout: 5))
            // The ink panel can take the viewport below Readium's 60 em spread breakpoint.
            try capture("2-spread")
            app.buttons["epub.more"].firstMatch.tap()
            app.buttons["epub.more.inkNotes"].firstMatch.tap()
            let canvas = app.descendants(matching: .any)["epub.inkMargin.canvas"].firstMatch
            XCTAssertTrue(canvas.waitForExistence(timeout: 8))
            let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.25))
            let middle = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.29))
            let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.18))
            start.press(forDuration: 0.1, thenDragTo: middle)
            middle.press(forDuration: 0.1, thenDragTo: end)
            XCTAssertTrue(app.buttons["epub.inkMargin.undo"].firstMatch.isEnabled)
        }
        try capture("2-reader")
        display.tap()
        XCTAssertTrue(app.buttons["epub.font.serif"].firstMatch.waitForExistence(timeout: 5))
        try capture("3-settings")
    }
}
