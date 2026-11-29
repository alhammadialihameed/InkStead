// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Empty states a new library shows (docs/release/states.md; ready-for-1.0 section 5, "empty, error and offline states
/// seen for every screen that has them"): each place says what goes there and how it gets there. These are the
/// states a freshly reset library reaches without seeding; the list names the test of each state that has one.
///
/// English, every device: the tablet layout (iPad, the open Duo) through the sidebar, the iPhone through its tabs.
final class StatesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// Flow 9 `tasks-empty`: nothing left to do, and where tasks come from.
    @MainActor
    func testTasksWithNothingLeftSayWhereTasksComeFrom() throws {
        let app = launch()
        open(app, sidebar: "tasks", tab: "Tasks")
        assertShows(app, "Nothing left to do")
        assertShows(app, "New checkboxes in your notes show up here.")
    }

    /// Flow 5 `search-none`: a search that finds nothing says so and what to try.
    @MainActor
    func testASearchThatFindsNothingSaysSo() throws {
        let app = launch()
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            tap(SidebarList.row(app, "sidebar.search"), "no Search in the sidebar")
        } else {
            PhoneLibrary.showNotes(app)
            tap(app.buttons["notes.search"], "no Search on the Notes tab")
        }
        let field = app.searchFields["search.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no search field")
        field.tap()
        app.typeText("zqxjv")
        assertShows(app, "Nothing found for", timeout: 15)
        assertShows(app, "Check the spelling")
    }

    /// Flow 8 `set-search-none`: a settings search with no match says so.
    @MainActor
    func testASettingsSearchThatFindsNothingSaysSo() throws {
        let app = launch()
        tap(app.buttons["settings.open"], "no Settings")
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no settings search field")
        field.tap()
        app.typeText("zqxjv")
        XCTAssertTrue(app.descendants(matching: .any)["settings.search.none"].firstMatch.waitForExistence(timeout: 5),
                      "no line saying nothing matched")
    }

    /// Flow 6 `study-empty` (and `study-empty-phone`): no flashcards yet, and how to make them.
    @MainActor
    func testStudyWithoutCardsSaysHowToMakeThem() throws {
        let app = launch()
        open(app, sidebar: "study", tab: "Study")
        assertShows(app, "No flashcards yet")
        assertShows(app, "Question::Answer")
    }

    /// Tags before any note has a tag: how tags are made.
    @MainActor
    func testTagsWithoutTagsSayHowToAddThem() throws {
        let app = launch()
        try XCTSkipUnless(PhoneLibrary.usesTabletShell(app), "Tags is a sidebar place in the tablet layout")
        open(app, sidebar: "tags", tab: nil)
        assertShows(app, "Use #tags in your notes.")
    }

    /// Recent before anything was opened: what will show there.
    @MainActor
    func testRecentBeforeAnythingIsOpened() throws {
        let app = launch()
        try XCTSkipUnless(PhoneLibrary.usesTabletShell(app), "Recent is a sidebar place in the tablet layout")
        open(app, sidebar: "recent", tab: nil)
        assertShows(app, "Notes you open show up here.")
    }

    // MARK: Steps

    @MainActor
    private func launch() -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "the library did not show")
        return app
    }

    /// A place: its sidebar row in the tablet layout, its tab on an iPhone.
    @MainActor
    private func open(_ app: XCUIApplication, sidebar: String, tab: String?) {
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            tap(SidebarList.row(app, "sidebar.\(sidebar)"), "no \(sidebar) in the sidebar")
        } else if let tab {
            PhoneTabs.tab(app, tab).tap()
        }
    }

    @MainActor
    private func tap(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element.firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 10), message, file: file, line: line)
        target.tap()
    }

    /// Some element on screen reads `words` (an empty state's title or line, in any element type).
    @MainActor
    private func assertShows(_ app: XCUIApplication, _ words: String, timeout: TimeInterval = 10,
                             file: StaticString = #filePath, line: UInt = #line) {
        let element = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "‘\(words)’ is not shown", file: file, line: line)
    }
}
