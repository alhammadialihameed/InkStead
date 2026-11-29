// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The owner's kept rows built in Recording and search (flow 5): Search's Tag and Titles filters, Search voice notes,
/// and the quick switcher's Search everywhere and commands.
final class KeptSearchUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// Search filters: Tag #lab and Titles narrow the results and show as chosen.
    @MainActor
    func testTheTagAndTitlesFiltersApply() throws {
        let app = launch()
        openSearch(app)
        let field = app.searchFields["search.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no search field")
        field.tap()
        app.typeText("pendulum")
        let results = app.descendants(matching: .any).matching(identifier: "search.result")
        XCTAssertTrue(results.firstMatch.waitForExistence(timeout: 15), "nothing found for pendulum")
        let before = results.count
        tap(app.descendants(matching: .any)["search.tag"], "no Tag filter")
        tap(app.buttons.matching(NSPredicate(format: "label == %@", "#lab")).firstMatch, "no #lab in Tag")
        XCTAssertTrue(waitUntil { app.descendants(matching: .any)["search.tag"].firstMatch.label.contains("#lab") }, "Tag doesn't show #lab")
        tap(app.descendants(matching: .any)["search.titles"], "no Titles filter")
        XCTAssertTrue(waitUntil { app.descendants(matching: .any)["search.titles"].firstMatch.isSelected }, "Titles is not chosen")
        XCTAssertTrue(waitUntil(timeout: 10) { results.count <= before }, "the filters didn't narrow the results")
    }

    /// Search voice notes: a word in no voice note says so.
    @MainActor
    func testSearchingVoiceNotesSaysWhenNothingMatches() throws {
        let app = launch()
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            tap(SidebarList.row(app, "sidebar.voiceNotes"), "no Voice notes in the sidebar")
        } else {
            PhoneTabs.tab(app, "Voice").tap()
        }
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no Search voice notes")
        field.tap()
        app.typeText("zqxjv")
        XCTAssertTrue(app.descendants(matching: .any)["voice.search.none"].firstMatch.waitForExistence(timeout: 5),
                      "no line saying no voice note matched")
    }

    /// Quick switcher: Search everywhere opens Search with the words typed.
    @MainActor
    func testSearchEverywhereOpensSearchWithTheWords() throws {
        let app = launch()
        openSwitcher(app)
        app.typeText("pendulum")
        tap(app.descendants(matching: .any)["switcher.searchEverywhere"], "no Search everywhere")
        let field = app.searchFields["search.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Search did not open")
        XCTAssertTrue(waitUntil { (field.value as? String) == "pendulum" }, "Search did not get the words: \(field.value ?? "")")
    }

    /// Quick switcher commands: ">" lists them, and Dark theme runs and closes the switcher.
    @MainActor
    func testACommandRunsFromTheSwitcher() throws {
        let app = launch()
        openSwitcher(app)
        app.typeText(">dark")
        let dark = app.descendants(matching: .any)["switcher.command.darkTheme"].firstMatch
        XCTAssertTrue(dark.waitForExistence(timeout: 5), "no Dark theme command")
        XCTAssertFalse(app.descendants(matching: .any)["switcher.command.trash"].firstMatch.exists, "the commands are not filtered")
        dark.tap()
        XCTAssertTrue(waitUntil { !app.descendants(matching: .any)["switcher.field"].firstMatch.exists }, "the switcher stayed open")
    }

    // MARK: Steps

    @MainActor
    private func launch() -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed", "-ui.theme", "light"] + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "the library did not show")
        return app
    }

    @MainActor
    private func openSearch(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            tap(SidebarList.row(app, "sidebar.search"), "no Search in the sidebar")
        } else {
            PhoneLibrary.showNotes(app)
            tap(app.buttons["notes.search"], "no Search on the Notes tab")
        }
    }

    @MainActor
    private func openSwitcher(_ app: XCUIApplication) {
        LibraryTestSteps.showAllNotes(app)
        let button = app.buttons["library.quickSwitcher"].firstMatch
        if !button.waitForExistence(timeout: 3) {
            // On a phone the bar keeps it in More.
            tap(app.buttons["OverflowBarButtonItem"], "no More in the bar")
        }
        tap(app.buttons["library.quickSwitcher"], "no Quick switcher")
        let field = app.descendants(matching: .any)["switcher.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the switcher did not open")
        field.tap()
    }

    @MainActor
    private func tap(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element.firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 10), message, file: file, line: line)
        target.tap()
    }

    @MainActor
    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }
}
