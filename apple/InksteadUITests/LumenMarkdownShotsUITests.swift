// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Review pictures of the Markdown editor with its Lumen chrome, as PNG files: a sample note live, with Note info, and
/// in Reading. Runs only when SCREENSHOT_DIR is set (TEST_RUNNER_SCREENSHOT_DIR); SCREENSHOT_THEME (light, dark) and
/// SCREENSHOT_LANGUAGE (en, ar) choose the look and name the files. English opens "The pendulum" (tasks, wiki-links,
/// tags), Arabic opens "ملاحظات المحاضرة" (a wiki-link to an English note in an Arabic line, an Arabic tag).
final class LumenMarkdownShotsUITests: XCTestCase {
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
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// Capture each reader at full display size since a landscape
    /// application snapshot can be cropped to its portrait bounds.
    @MainActor
    func testCaptureReaderParity() throws {
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        func captureReader(_ area: String, _ state: String) throws {
            let orientations: [UIDeviceOrientation] = pad ? [.landscapeLeft, .portrait] : [.portrait]
            for orientation in orientations {
                XCUIDevice.shared.orientation = orientation
                Thread.sleep(forTimeInterval: 1.5)
                let device = pad ? (orientation == .portrait ? "portrait" : "ipad") : "iphone"
                let name = "\(area)-\(device)-\(theme)-\(language)-\(state).png"
                try XCUIScreen.main.screenshot().pngRepresentation.write(to: outputDir.appendingPathComponent(name))
            }
        }

        let look = ["-lumen.fresh", "-lumen.shell", "-ui.theme", theme]
        let pdf = try LumenPDF.open(language: language, extra: look + ["-demo.annotatedPage"])
        XCTAssertEqual(pdf.buttons.matching(identifier: "pdf.pagePill").count, 1)
        try captureReader("PDF", "read")
        LumenPDF.annotate(pdf)
        XCTAssertTrue(pdf.otherElements["lumen.tray"].firstMatch.waitForExistence(timeout: 5))
        try captureReader("PDF", "annotate")
        LumenPDF.setMode(pdf, write: true)
        let done = pdf.buttons["pdf.writeNote.ok"].firstMatch
        if done.waitForExistence(timeout: 3) { done.tap() }
        try captureReader("PDF", "write")
        pdf.terminate()

        let note = XCUIApplication()
        note.launchArguments = UITestLaunch.fresh(language: language) + look
            + ["-demo.seed", "-lumen.markdown", "-markdown.editorMode", "advanced"]
        UITestLaunch.silenceLogs(note)
        note.launch()
        XCTAssertTrue(openNote(note, language == "ar" ? "ملاحظات المحاضرة" : "The pendulum"))
        XCTAssertTrue(note.buttons["markdown.undo"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(note.buttons.matching(identifier: "markdown.undo").count, 1)
        for (mode, label) in [("live", language == "ar" ? "مباشر" : "Live"),
                              ("source", language == "ar" ? "المصدر" : "Source"),
                              ("reading", language == "ar" ? "القراءة" : "Reading")] {
            let picker = note.buttons["markdown.mode"].firstMatch
            XCTAssertTrue(picker.waitForExistence(timeout: 5))
            picker.tap()
            let choice = note.buttons[label].firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 5))
            choice.tap()
            try captureReader("Markdown", mode)
        }
        note.terminate()

        let book = XCUIApplication()
        let arabic = language == "ar"
        let name = arabic ? "Letters from the sea" : "Timekeeping"
        book.launchArguments = UITestLaunch.fresh(language: language) + look
            + [arabic ? "-demo.epubArabic" : "-demo.epubReader", "-lumen.epub",
               "-epub.book.\(name).epub.themeChoice", "auto", "-epub.themeChoice", "auto",
               "-epub.book.\(name).epub.font", "1.0", "-documents.bookText", "100"]
        UITestLaunch.silenceLogs(book)
        book.launch()
        XCTAssertTrue(LibraryTestSteps.openFile(book, named: name))
        XCTAssertTrue(book.descendants(matching: .any)["epub.progress"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(book.webViews.staticTexts.firstMatch.waitForExistence(timeout: 20))
        try captureReader("ePub", "read")
    }

    @MainActor
    func testCaptureLumenMarkdown() throws {
        // Portrait: a landscape iPad's screenshot comes out turned and cut (AccessibilityUITests.padOrientation).
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"] + UITestLaunch.fresh(language: language)
            + ["-lumen.fresh", "-markdown.editorMode", "advanced", "-lumen.markdown", "-lumen.shell", "-ui.theme", theme]
        UITestLaunch.silenceLogs(app)
        app.launch()

        let title = language == "ar" ? "ملاحظات المحاضرة" : "The pendulum"
        XCTAssertTrue(openNote(app, title), "\(title) is not in All notes")
        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 10), "editor not shown")
        sleep(2)
        XCTAssertFalse(app.buttons["workspace.tab"].firstMatch.exists)
        if language != "ar" {
            XCTAssertTrue(app.buttons["note.addProperty"].firstMatch.waitForExistence(timeout: 5))
        }
        try capture("1-live", app)
        // Right to left, Undo comes first from the right edge and Redo after it (design review of #1116), as the
        // bar's order mirrors; the arrows mirror with it (`arrow.uturn.backward` points to the right).
        let undo = app.buttons["markdown.undo"].firstMatch, redo = app.buttons["markdown.redo"].firstMatch
        if language == "ar", undo.exists, redo.exists {
            XCTAssertGreaterThan(undo.frame.minX, redo.frame.minX, "Undo is not on Redo's right in Arabic")
        }

        let info = app.buttons["markdown.info"].firstMatch
        info.tap()
        XCTAssertTrue(app.descendants(matching: .any)["markdown.infoPanel"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        try capture("2-info", app)
        // Closed again: Done on a phone's sheet, the same button beside the text on an iPad.
        let done = app.buttons.matching(NSPredicate(format: "identifier == 'info.done' OR identifier == 'markdown.info.done' OR identifier == 'sheet.done'")).firstMatch
        if done.exists { done.tap() } else if info.isHittable { info.tap() } else { app.swipeDown(velocity: .fast) }
        sleep(1)

        let reading = language == "ar" ? "القراءة" : "Reading"
        // The views: a track with Reading in it, or a menu (the Lumen bar, a phone's More) that lists it once open.
        let views = app.descendants(matching: .any).matching(identifier: "markdown.mode").firstMatch
        let item = app.buttons[reading].firstMatch
        if views.waitForExistence(timeout: 3), views.buttons[reading].firstMatch.exists {
            views.buttons[reading].firstMatch.tap()
        } else {
            if views.exists, views.isHittable { views.tap() } else { app.buttons["markdown.more"].firstMatch.tap() }
            XCTAssertTrue(item.waitForExistence(timeout: 5), "no Reading")
            item.tap()
        }
        XCTAssertTrue(app.descendants(matching: .any)["markdown.reading"].firstMatch.waitForExistence(timeout: 10))
        sleep(2)
        try capture("3-reading", app)
    }

    @MainActor
    func testCaptureWelcomeAndPlace() throws {
        let app = XCUIApplication()
        app.launchArguments = UITestLaunch.fresh(language: language, firstRunDone: false)
            + ["-ui.onboarding.completed", "NO", "-lumen.firstRun", "-ui.theme", theme]
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["onboarding.returning"].firstMatch.waitForExistence(timeout: 15))
        sleep(2)
        try capture("welcome", app)
        app.buttons["onboarding.start"].firstMatch.tap()
        XCTAssertTrue(app.buttons["onboarding.folder"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        try capture("place", app)
    }

    @MainActor
    func testCaptureReadyAndRecentInPopulatedLibrary() throws {
        let app = XCUIApplication()
        var arguments = UITestLaunch.fresh(language: language)
        let ready = try XCTUnwrap(arguments.firstIndex(of: "-library.readyCard"))
        arguments[ready + 1] = "YES"
        app.launchArguments = arguments + ["-demo.seed", "-lumen.shell", "-lumen.library", "-ui.theme", theme]
        UITestLaunch.silenceLogs(app)
        app.launch()
        LibraryTestSteps.showAllNotes(app)
        let hide = app.buttons["library.ready.gotIt"].firstMatch
        XCTAssertTrue(hide.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["library.ready.sync"].firstMatch.exists)
        XCTAssertTrue(app.buttons["library.ready.import"].firstMatch.exists)
        sleep(1)
        try capture("library-ready", app)
        hide.tap()
        XCTAssertTrue(hide.waitForNonExistence(timeout: 5))
        let note = app.buttons["library.note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        note.tap()
        let back = app.buttons["markdown.back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()
        XCTAssertTrue(app.buttons["library.clearRecent"].firstMatch.waitForExistence(timeout: 10))
        if PhoneLibrary.usesTabletShell(app) {
            XCTAssertTrue(app.descendants(matching: .any)["library.search"].firstMatch.exists)
        }
        sleep(1)
        try capture("library-recent", app)
    }

    /// Opens the note whose tile's name starts with `title` from All notes, scrolling the grid.
    @MainActor
    private func openNote(_ app: XCUIApplication, _ title: String) -> Bool {
        LibraryTestSteps.showAllNotes(app)
        let tile = app.buttons.matching(NSPredicate(format: "identifier == 'library.note' AND label BEGINSWITH %@", title)).firstMatch
        let grid = app.scrollViews.containing(NSPredicate(format: "identifier BEGINSWITH 'library.'")).firstMatch
        for _ in 0..<10 where !(tile.waitForExistence(timeout: 2) && tile.isHittable) {
            if grid.exists { grid.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
        }
        guard tile.exists, tile.isHittable else { return false }
        tile.tap()
        return true
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let look = language == "ar" ? "ar-\(theme)" : theme
        let file = outputDir.appendingPathComponent("\(device)-\(look)-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}
