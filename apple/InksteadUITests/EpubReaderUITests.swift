// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The ePub reader (flow 4, ePub): the title bar (iPad) or the Reader tools bar (iPhone), More in the design's order,
/// selected words with the same selection bar as a PDF (the system edit menu off), a color that opens the editor, and
/// Text and display with its slider and page colors.
final class EpubReaderUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The reader in its iPhone layout: below 560 pt wide. Not the device: the open Duo's reader spans both halves in
    /// the iPad layout (as the PDF reader, r20b).
    @MainActor
    private func isPhone(_ app: XCUIApplication) -> Bool {
        app.windows.firstMatch.frame.width < 560
    }

    @MainActor
    private func launch() -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.fresh"]
        app.launchArguments += ["-demo.epubReader"]
        // A theme picked in an earlier test is kept as the reader's default for new books (EpubReaderScreen
        // .storedTheme) and survives -library.reset: every test here starts from Match app.
        app.launchArguments += ["-epub.themeChoice", "auto", "-epub.book.Timekeeping.epub.themeChoice", "auto"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        return app
    }

    /// Opens the demo book and waits for its text.
    @MainActor
    private func openBook(_ app: XCUIApplication) throws {
        // The book, from All notes on either shell (r16: the iPhone starts on the Notes home).
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Timekeeping"), "the book is not in the library")
        let title = app.descendants(matching: .any)["epub.title"].firstMatch
        let opened = title.waitForExistence(timeout: 20)
        if app.descendants(matching: .any)["epub.unavailable"].exists {
            throw XCTSkip("this build has no ePub reader (the Readium packages)")
        }
        XCTAssertTrue(opened, "the book did not open")
        XCTAssertFalse(app.descendants(matching: .any)["epub.damaged"].exists, "the demo book reads as damaged")
        let words = app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Middle Ages")).firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 20), "the book's text is not on screen")
    }

    /// A long press on a word selects it: the reader's own bar, and no system edit menu.
    @MainActor
    private func selectAWord(_ app: XCUIApplication) -> XCUIElement {
        let words = app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Middle Ages")).firstMatch
        words.press(forDuration: 1.2)
        let bar = app.descendants(matching: .any)["epub.selectionBar"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "no selection bar")
        return bar
    }

    @MainActor
    func testSelectingTextShowsTheSelectionBar() throws {
        let app = launch()
        try openBook(app)
        let bar = selectAWord(app)
        for id in ["epub.selection.copy", "epub.selection.note", "epub.selection.lookUp", "epub.selection.clip",
                   "epub.selection.flashcard", "epub.selection.more", "epub.highlight.yellow", "epub.highlight.orange"] {
            XCTAssertTrue(bar.buttons[id].exists || app.buttons[id].exists, "\(id) is not on the bar")
        }
        // The system edit menu stays off.
        XCTAssertFalse(app.menuItems["Copy"].exists, "the system edit menu shows")
        XCTAssertFalse(app.menuItems["Look Up"].exists, "the system edit menu shows")

        // A color highlights the words and opens the editor with that color chosen.
        app.buttons["epub.highlight.green"].firstMatch.tap()
        let green = app.buttons["epub.highlight.color.green"].firstMatch
        XCTAssertTrue(green.waitForExistence(timeout: 5), "the editor did not open after a color")
        XCTAssertTrue(green.isSelected, "Green is not the chosen color")
        XCTAssertTrue(app.buttons["epub.highlight.flashcard"].exists, "no Flashcard in the editor")
        app.buttons["epub.highlight.done"].firstMatch.tap()
        XCTAssertTrue(green.waitForNonExistence(timeout: 3), "Done did not close the editor")
        XCTAssertFalse(app.descendants(matching: .any)["epub.selectionBar"].exists, "the bar stays after highlighting")
    }

    @MainActor
    func testCopyNamesTheBookAndChapter() throws {
        let app = launch()
        try openBook(app)
        _ = selectAWord(app)
        app.buttons["epub.selection.copy"].firstMatch.tap()
        let toast = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Copied with a link to", "ch. 1")
        ).firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 3), "no copy toast with the book and chapter")
    }

    @MainActor
    func testTextAndDisplayUsesASliderAndPageColors() throws {
        let app = launch()
        try openBook(app)
        app.buttons["epub.typography"].firstMatch.tap()
        let panel = app.descendants(matching: .any)["epub.typographyPanel"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "no Text and display")
        XCTAssertTrue(app.sliders.firstMatch.waitForExistence(timeout: 3), "text size is not a slider")
        let sepia = app.buttons["epub.theme.sepia"].firstMatch
        let matchApp = app.buttons["epub.theme.auto"].firstMatch
        if !matchApp.exists { panel.swipeUp() }
        XCTAssertTrue(matchApp.waitForExistence(timeout: 3), "no Match app")
        XCTAssertEqual(matchApp.label, "Match app")
        XCTAssertTrue(matchApp.isSelected, "a new book does not match the app")
        XCTAssertTrue(matchApp.frame.minY > sepia.frame.minY + 1 || matchApp.frame.minX > sepia.frame.minX, "Match app is not last")
        sepia.tap()
        XCTAssertTrue(sepia.isSelected, "Sepia is not chosen")
        matchApp.tap()
        XCTAssertTrue(matchApp.isSelected, "Match app is not chosen again")
    }

    @MainActor
    func testMoreOpensHighlightsSearchAndTextAndDisplay() throws {
        let app = launch()
        try openBook(app)
        let more = app.buttons["epub.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "no More")
        more.tap()
        let highlights = app.buttons["epub.more.highlights"].firstMatch
        XCTAssertTrue(highlights.waitForExistence(timeout: 3), "no Highlights and notes in More")
        XCTAssertTrue(app.buttons["epub.more.search"].exists, "no Search in book in More")
        XCTAssertTrue(app.buttons["epub.more.display"].exists, "no Text and display in More")
        // The design's order, Highlights, Search, Display, whichever way the menu runs: from the top where it opens
        // down, from the button where the system turns an upward menu round (r21 iPhone: turned; r26 Duo cover: not).
        let search = app.buttons["epub.more.search"].firstMatch
        let display = app.buttons["epub.more.display"].firstMatch
        let ys = [highlights.frame.midY, search.frame.midY, display.frame.midY]
        XCTAssertTrue((ys[0] < ys[1] && ys[1] < ys[2]) || (ys[0] > ys[1] && ys[1] > ys[2]),
                      "More is not in the design's order: \(ys)")
        XCTAssertFalse(app.switches["Scroll instead of pages"].exists, "Scroll instead of pages is still in More")
        app.buttons["epub.more.search"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["epub.searchPanel"].firstMatch.waitForExistence(timeout: 5), "no search panel")
    }

    @MainActor
    func testTheIPhoneBookHasTheBottomBar() throws {
        let app = launch()
        guard isPhone(app) else { throw XCTSkip("the Reader tools bar is the iPhone layout") }
        try openBook(app)
        let window = app.windows.firstMatch.frame
        for id in ["epub.contents", "epub.search", "epub.typography", "epub.bookmark", "epub.more"] {
            let button = app.buttons[id].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 3), "\(id) is missing")
            XCTAssertGreaterThan(button.frame.midY, window.midY, "\(id) is not in the bottom bar")
        }
    }
}
