// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Empty, error and offline states of flow 1 (library and import) and flow 2 (the editor), docs/release/states.md.
/// States a simulator can't reach on its own (an empty library without the sample, an import report, a notebook
/// that keeps loading, a shared library offline, calendar access off) are forced with `-test.state <name>`, which
/// only debug builds read (SLBTestState in the app).
///
/// English, every device: the tablet layout (iPad, the open Duo) and the iPhone; a state of one idiom skips the other.
final class StatesLibraryEditorUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    // MARK: Flow 1

    /// Flow 1 `library-phone-empty`: the Notes home of an empty library starts with the ways in.
    @MainActor
    func testEmptyLibraryOnIPhoneShowsTheWaysIn() throws {
        let app = launch(state: "emptyLibrary")
        try XCTSkipIf(PhoneLibrary.usesTabletShell(app), "the iPad's empty library is All notes (LibraryFolderUITests)")
        PhoneTabs.tab(app, "Notes").tap()
        XCTAssertTrue(element(app, "notes.start").waitForExistence(timeout: 10), "no ways in on the Notes home")
        assertShows(app, "Start your library")
        for id in ["start.newNotebook", "start.quickNote", "start.record", "start.import"] {
            XCTAssertTrue(app.buttons[id].firstMatch.exists, "\(id) is missing on the empty Notes home")
        }
    }

    /// Flow 1 `import-error`: nothing could be read, so the report says what happened and what to try, and Choose
    /// another file goes back to the start of the import.
    @MainActor
    func testAnImportThatReadsNothingSaysWhatToTry() throws {
        let app = launch(state: "importFailed")
        XCTAssertTrue(element(app, "import.failed.title").waitForExistence(timeout: 15), "no ‘can't be imported’ report")
        assertShows(app, "Biology backup.zip")
        assertShows(app, "What you can try")
        XCTAssertFalse(app.staticTexts["report.title"].exists, "the report still says how many items are here")
        XCTAssertTrue(app.buttons["import.failed.howTo"].firstMatch.exists, "no How to export")
        tap(app.buttons["import.failed.chooseAnother"], "no Choose another file")
        XCTAssertTrue(app.descendants(matching: .any)["import.search"].firstMatch.waitForExistence(timeout: 10),
                      "Choose another file did not go back to the apps")
    }

    /// Flow 1 `import-report`: what came over, and the file that could not be read, named.
    @MainActor
    func testAnImportThatPartlyFailsNamesWhatCouldNotBeRead() throws {
        let app = launch(state: "importPartly")
        XCTAssertTrue(element(app, "report.title").waitForExistence(timeout: 15), "no import report")
        XCTAssertTrue(element(app, "report.finding.failed").waitForExistence(timeout: 5), "no finding for the file that failed")
        assertShows(app, "Could not be read: 1")
        assertShows(app, "Old sketches.goodnotes")
        XCTAssertFalse(element(app, "import.failed").exists, "a partly failed import shows as failed")
    }

    // MARK: Flow 2

    /// Flow 2 `e2-loading`: a notebook that takes a moment says it is opening.
    @MainActor
    func testANotebookThatTakesAMomentSaysItIsOpening() throws {
        let app = launch(state: "editorLoading", seeded: true)
        tapNotebook(app, titled: "Sketchbook")
        XCTAssertTrue(element(app, "editor.loading").waitForExistence(timeout: 10), "no loading state")
        assertShows(app, "Opening “Sketchbook”")
    }

    /// Flow 2 `e2-panel-outline-empty`: the Outline tab of a notebook without headings says how they are made.
    @MainActor
    func testPagesPanelWithoutHeadingsSaysHowToMakeThem() throws {
        let app = launch(seeded: true)
        PhoneLibrary.openNotebook(app, titled: "Sketchbook")
        openPanelTab(app, "outline")
        assertShows(app, "No headings yet")
        assertShows(app, "Make heading")
    }

    /// Flow 2 `e2-panel-bookmarks-empty`: the Bookmarks tab says how to bookmark a page.
    @MainActor
    func testPagesPanelWithoutBookmarksSaysHowToAddOne() throws {
        let app = launch(seeded: true)
        PhoneLibrary.openNotebook(app, titled: "Sketchbook")
        openPanelTab(app, "bookmarks")
        assertShows(app, "No bookmarks yet")
        assertShows(app, "Tap the ribbon")
    }

    /// Deleted pages with nothing left in it (the last one restored) says so.
    @MainActor
    func testDeletedPagesWithNothingLeftSaysSo() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the Pages panel beside the page is on iPad")
        let app = launch()
        PhoneLibrary.openNotebook(app)
        let pageNumber = app.staticTexts["editor.pageNumber"].firstMatch
        XCTAssertTrue(pageNumber.waitForExistence(timeout: 10), "no page number")
        let count = pageCount(pageNumber.label)
        XCTAssertGreaterThan(count, 1, "the sample needs two pages")
        tap(app.descendants(matching: .any).matching(identifier: "editor.more"), "no More")
        tap(app.buttons["editor.deletePage"], "no Delete page")
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in self.pageCount(pageNumber.label) == count - 1 }, object: nil)], timeout: 5),
            .completed, "the page was not deleted")
        if !app.buttons["pages.deleted"].firstMatch.exists { app.buttons["editor.pages"].firstMatch.tap() }
        tap(app.buttons["pages.deleted"], "no Deleted pages in the Pages panel")
        tap(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pages.deleted.restore.'")), "no Restore")
        assertShows(app, "No deleted pages")
        XCTAssertTrue(app.buttons["pages.deleted.done"].firstMatch.exists, "no Done on Deleted pages")
    }

    /// Flow 2 `e2-sticker-mine-empty`: Mine before any sticker is saved says how stickers are made.
    @MainActor
    func testStickersMineBeforeAnyIsSavedSaysHowToMakeOne() throws {
        let app = launch(seeded: true)
        PhoneLibrary.openNotebook(app, titled: "Sketchbook")
        openMoreTool(app, "insert.sticker")
        tap(app.buttons["stickers.mine"], "no Mine among the sticker packs")
        assertShows(app, "No stickers of your own yet")
        XCTAssertTrue(app.buttons["stickers.mine.lasso"].firstMatch.waitForExistence(timeout: 5), "no Use the lasso")
        XCTAssertTrue(app.buttons["stickers.mine.import"].firstMatch.exists, "no Import a pack")
        app.buttons["stickers.mine.lasso"].firstMatch.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 5), "Use the lasso did not go back to the page")
    }

    /// Flow 2 `e2-image-denied`: Insert image uses the system's photo picker, which needs no Photos access, so the
    /// state where access is off can't come up: the picker opens with no access question.
    @MainActor
    func testInsertImageNeedsNoPhotosAccess() throws {
        let app = launch(seeded: true)
        PhoneLibrary.openNotebook(app, titled: "Sketchbook")
        openMoreTool(app, "insert.photo")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 10), "Photo opened no picker")
        XCTAssertFalse(springboard.alerts.firstMatch.exists, "the picker asked for Photos access")
        XCTAssertFalse(app.alerts.firstMatch.exists, "the picker asked for Photos access")
    }

    /// Flow 2 `e2-presence-offline`: a shared notebook without a connection says Offline, that changes send later,
    /// and has Try again.
    @MainActor
    func testASharedNotebookOfflineSaysChangesWillSend() throws {
        let app = launch(state: "sharedOffline", seeded: true)
        PhoneLibrary.openNotebook(app, titled: "Sketchbook")
        let offline = element(app, "presence.offline")
        XCTAssertTrue(offline.waitForExistence(timeout: 10), "no Offline in the presence bar")
        XCTAssertTrue(offline.label.contains("Your changes will send"), "Offline doesn't say the changes will send")
        let retry = app.buttons["presence.offline.retry"].firstMatch
        XCTAssertTrue(retry.exists, "no Try again")
        XCTAssertGreaterThanOrEqual(retry.frame.height, 44 - 0.01, "Try again is under 44 pt")
        retry.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.exists, "Try again left the page")
    }

    /// Flow 2 `e2-planner-nocal`: Show appointments without calendar access says so, and the Calendar menu has the
    /// way to turn access on. The menu is in More beside the page (iPad, the open Duo).
    @MainActor
    func testMakeAPlannerWithCalendarAccessOff() throws {
        let app = launch(state: "calendarOff")
        try XCTSkipUnless(PhoneLibrary.usesTabletShell(app), "the planner's Calendar menu is in More beside the page")
        LibraryTestSteps.newItem(app, "new.planner").tap()
        tap(app.buttons["planner.create"], "no Create in New planner")
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 30), "the planner did not open")
        openCalendarMenu(app)
        let showButton = app.buttons["Show appointments"].firstMatch
        tap(showButton.waitForExistence(timeout: 5) ? showButton : app.switches["Show appointments"].firstMatch,
            "no Show appointments")
        assertShows(app, "Inkstead can't read your calendar", timeout: 10)
        openCalendarMenu(app)
        XCTAssertTrue(app.buttons["planner.calendar.openSettings"].firstMatch.waitForExistence(timeout: 5)
                      || app.buttons["Open Settings"].firstMatch.exists, "no Open Settings in the Calendar menu")
        assertShows(app, "Calendar access is off")
    }

    // MARK: Steps

    @MainActor
    private func launch(state: String? = nil, seeded: Bool = false) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        if seeded { app.launchArguments += ["-demo.seed"] }
        app.launchArguments += UITestLaunch.fresh(language: "en")
        if let state { app.launchArguments += ["-test.state", state] }
        UITestLaunch.silenceLogs(app)
        app.launch()
        // An import report covers the library at once; the library is under it.
        if state == "importFailed" || state == "importPartly" { return app }
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "the library did not show")
        return app
    }

    /// Taps the notebook titled `title` in All notes without waiting for its page (it may not come).
    @MainActor
    private func tapNotebook(_ app: XCUIApplication, titled title: String) {
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneLibrary.showNotes(app)
            tap(app.buttons["notes.allNotes"], "no All notes")
        }
        let notebook = app.buttons.matching(identifier: "library.notebook")
            .matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        for _ in 0..<8 where !(notebook.waitForExistence(timeout: 2) && notebook.isHittable) { app.swipeUp() }
        tap(notebook, "no \(title) in All notes")
    }

    /// The Pages panel on the tab `tab` (outline, bookmarks).
    @MainActor
    private func openPanelTab(_ app: XCUIApplication, _ tab: String) {
        let tabButton = app.buttons["pages.tab.\(tab)"].firstMatch
        if !tabButton.waitForExistence(timeout: 3) {
            tap(app.buttons["editor.pages"], "no Pages in the title bar")
        }
        tap(tabButton, "no \(tab) tab in the Pages panel")
    }

    /// A tile of More tools (`insert.sticker`), from the tray.
    @MainActor
    private func openMoreTool(_ app: XCUIApplication, _ id: String) {
        tap(app.buttons["tool.more"], "no More tools on the tray")
        let tile = MoreToolsPanel.tile(app, id)
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "no \(id) in More tools")
        tile.tap()
    }

    /// More, then its Calendar menu (a planner on iPad).
    @MainActor
    private func openCalendarMenu(_ app: XCUIApplication) {
        tap(app.descendants(matching: .any).matching(identifier: "editor.more"), "no More")
        tap(app.buttons["Calendar"], "no Calendar menu in More")
    }

    private func pageCount(_ label: String) -> Int {
        Int(label.split(separator: " ").last ?? "") ?? 0
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor
    private func tap(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element.firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 10), message, file: file, line: line)
        target.tap()
    }

    @MainActor
    private func tap(_ query: XCUIElementQuery, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        tap(query.firstMatch, message, file: file, line: line)
    }

    /// Some element on screen reads `words` (in any element type).
    @MainActor
    private func assertShows(_ app: XCUIApplication, _ words: String, timeout: TimeInterval = 10,
                             file: StaticString = #filePath, line: UInt = #line) {
        let element = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "‘\(words)’ is not shown", file: file, line: line)
    }
}
