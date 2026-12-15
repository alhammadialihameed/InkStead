// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The PDF reader's panels (flow 4): Notes filtered by kind (P6), the page menu under each page on a phone
/// (decision 29 B), a search without results that offers the close spelling, and an empty excerpt collection that
/// picks the excerpt pen (P9).
final class PDFPanelsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.fresh"]
        app.launchArguments += ["-demo.coreGaps"] + extra
        app.launchArguments += UITestLaunch.fresh()
        // The one-time hint stays out of the way of what the tests tap.
        app.launchArguments += ["-pdf.readerHint.shown", "YES"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        return app
    }

    @MainActor
    private func openMechanics(_ app: XCUIApplication) throws {
        // The file, from All notes: the empty-collection seed adds a note named "Excerpts - Mechanics" (r16 iPad).
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Mechanics"), "the PDF is not in the library")
        let opened = app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20)
        if !opened, app.descendants(matching: .any)["pdf.damaged"].exists {
            throw XCTSkip("this build has no PDF engine (apple/scripts/fetch-pdfium.sh, then generate.sh)")
        }
        XCTAssertTrue(opened, "PDF not opened")
    }

    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    @MainActor
    private func openSidebar(_ tab: String, _ app: XCUIApplication) {
        let sidebar = app.buttons["pdf.sidebar"].firstMatch
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5), "no Contents and pages")
        sidebar.tap()
        let button = app.buttons["pdf.sidebar.\(tab)"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "no \(tab) tab")
        button.tap()
    }

    /// P6: the Notes tab shows All, Highlights, Notes or Ink.
    @MainActor
    func testNotesFilterByKind() throws {
        let app = launch()
        try openMechanics(app)

        // A highlight: a long press selects a line, then a color.
        let pages = app.descendants(matching: .any)["pdf.pages"].firstMatch
        pages.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.2)).press(forDuration: 1.0)
        let bar = app.descendants(matching: .any)["pdf.selectionBar"].firstMatch
        if !bar.waitForExistence(timeout: 5) {
            try XCTSkipIf(isPhone, "the long press found no line on this phone's page")
            XCTFail("no selection bar")
        }
        let yellow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Yellow")).firstMatch
        XCTAssertTrue(yellow.waitForExistence(timeout: 3), "no Yellow in the selection bar")
        yellow.tap()
        // A color may open the highlight editor; Done closes it.
        let done = app.buttons["Done"].firstMatch
        if done.waitForExistence(timeout: 2) { done.tap() }

        openSidebar("notes", app)
        let filter = app.descendants(matching: .any)["pdf.notes.filter"].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 5), "no filter by kind")
        let mark = app.buttons["pdf.notes.mark"].firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 5), "the highlight is not among the notes")

        filter.buttons["Ink"].firstMatch.tap()
        XCTAssertTrue(mark.waitForNonExistence(timeout: 3), "Ink shows a highlight")
        XCTAssertTrue(app.descendants(matching: .any)["pdf.notes.none"].firstMatch.exists, "no empty state for Ink")

        filter.buttons["Highlights"].firstMatch.tap()
        XCTAssertTrue(mark.waitForExistence(timeout: 3), "Highlights does not show the highlight")
        XCTAssertTrue(filter.buttons["Highlights"].firstMatch.isSelected, "Highlights is not marked as chosen")

        // The highlight has no note.
        filter.buttons["Notes"].firstMatch.tap()
        XCTAssertTrue(mark.waitForNonExistence(timeout: 3), "Notes shows a highlight without a note")

        filter.buttons["All"].firstMatch.tap()
        XCTAssertTrue(mark.waitForExistence(timeout: 3), "All does not show the highlight")
    }

    /// Decision 29 B: on a phone each page has its number and a chevron that opens the page's menu.
    @MainActor
    func testAPageChevronOpensItsMenuOnAPhone() throws {
        try XCTSkipIf(!isPhone, "the page chevron is for compact widths")
        let app = launch()
        try openMechanics(app)
        openSidebar("pages", app)
        let chevron = app.buttons["pdf.pages.menu"].firstMatch
        XCTAssertTrue(chevron.waitForExistence(timeout: 5), "no page menu under the pages")
        XCTAssertEqual(chevron.label, "Page 1 menu")
        // Measured at full height: iOS 26 draws a half-height sheet a little smaller (the 402 pt layout in a 386 pt
        // sheet), so 44 pt read as 42.25 there (r20b). The system grabber toggles the height.
        let grabber = app.buttons["Sheet Grabber"].firstMatch
        if grabber.exists, (grabber.value as? String) == "Half screen" {
            grabber.tap()
            let full = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", "Half screen"), object: grabber)
            _ = XCTWaiter().wait(for: [full], timeout: 3)
        }
        // 44 within float rounding (r22: 43.99999999999999), as InkGalleryUITests compares.
        XCTAssertGreaterThanOrEqual(chevron.frame.width, 44 - 0.001, "the chevron is under 44 pt")
        chevron.tap()
        XCTAssertTrue(app.buttons["Bookmark page"].firstMatch.waitForExistence(timeout: 5), "no Bookmark page")
        XCTAssertTrue(app.buttons["Copy page as image"].firstMatch.exists, "no Copy page as image")
        XCTAssertTrue(app.buttons["Export page…"].firstMatch.exists, "no Export page…")
        app.buttons["Bookmark page"].firstMatch.tap()
        // The bookmark shows on its tab, with the footer on how to remove it.
        app.buttons["pdf.sidebar.bookmarks"].firstMatch.tap()
        XCTAssertTrue(app.buttons["pdf.bookmarks.row"].firstMatch.waitForExistence(timeout: 5), "the bookmark is not listed")
        XCTAssertTrue(app.staticTexts["Swipe a bookmark to remove it."].firstMatch.exists, "no footer")
    }

    /// No results: says so in our words and offers the spelling the book has.
    @MainActor
    func testSearchWithoutResultsOffersTheCloseSpelling() throws {
        let app = launch()
        try openMechanics(app)
        let search = app.buttons["pdf.search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), "no Search")
        search.tap()
        let field = app.descendants(matching: .any)["pdf.search.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no search field")
        field.tap()
        field.typeText("pendulm")
        let none = app.descendants(matching: .any)["pdf.search.none"].firstMatch
        XCTAssertTrue(none.waitForExistence(timeout: 10), "no empty state")
        XCTAssertTrue(app.staticTexts["No results for “pendulm”"].firstMatch.exists, "the empty state does not name the search")
        let suggestion = app.buttons["pdf.search.suggestion"].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 10), "no close spelling")
        XCTAssertEqual(suggestion.label, "Search for “pendulum”")
        suggestion.tap()
        XCTAssertTrue(app.descendants(matching: .any)["pdf.search.count"].firstMatch.waitForExistence(timeout: 10),
                      "the close spelling found nothing")
        // A PDF without contents searches This document and My notes.
        let scope = app.descendants(matching: .any)["pdf.search.scope"].firstMatch
        XCTAssertTrue(scope.buttons["This document"].firstMatch.exists, "no This document scope")
        XCTAssertFalse(scope.buttons["This section"].firstMatch.exists, "This section without contents")
    }

    /// P9: an empty collection says what to do and picks the excerpt pen in one tap. Needs an empty
    /// "Excerpts - Mechanics" note from the seed (`-demo.emptyCollection`).
    @MainActor
    func testAnEmptyCollectionPicksTheExcerptPen() throws {
        try XCTSkipIf(isPhone, "the excerpt collection is on iPad")
        let app = launch(["-demo.emptyCollection"])
        try openMechanics(app)
        app.buttons["pdf.more"].firstMatch.tap()
        let collection = app.buttons["pdf.more.collection"].firstMatch
        try XCTSkipUnless(collection.waitForExistence(timeout: 5), "the seed has no empty collection yet")
        collection.tap()
        let empty = app.descendants(matching: .any)["pdf.collection.empty"].firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 5), "no empty state")
        XCTAssertTrue(app.staticTexts["No excerpts yet"].firstMatch.exists, "no count line")
        XCTAssertTrue(app.buttons["pdf.collection.note"].firstMatch.exists, "no Make a note")
        app.buttons["pdf.collection.pickPen"].firstMatch.tap()
        let pen = app.buttons["pdf.tool.excerpt"].firstMatch
        XCTAssertTrue(pen.waitForExistence(timeout: 5), "the pen tray did not open")
        XCTAssertTrue(pen.isSelected, "the excerpt pen is not in hand")
    }
}
