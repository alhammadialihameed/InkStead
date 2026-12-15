// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Knowledge as one place (`-lumen.all`, Debug builds): on iPad from the sidebar with its tabs, on iPhone from the
/// Notes home as the board's list. The Today's note hero and the dot calendar are there, and the hero opens today's
/// note.
final class LumenKnowledgePlaceUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testKnowledgeIsOnePlaceWithTheTodaysNoteAndTheCalendar() {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh() + ["-lumen.all", "-demo.seed"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        let any = app.descendants(matching: .any)
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            let row = any["sidebar.knowledge.hub"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 15), "no Knowledge in the sidebar")
            row.tap()
            XCTAssertTrue(any["knowledge.tabs"].firstMatch.waitForExistence(timeout: 10), "no tabs")
            XCTAssertTrue(any["knowledge.centre"].firstMatch.waitForExistence(timeout: 10)
                          || app.staticTexts["No notes opened yet"].exists, "the graph tab shows nothing")
            app.buttons["Daily notes"].firstMatch.tap()
        } else {
            PhoneLibrary.showNotes(app)
            // Knowledge is in More, below the folders: with the seeded folders it starts below the fold.
            let row = any["notes.knowledge"].firstMatch
            for _ in 0..<8 where !(row.waitForExistence(timeout: 1) && row.isHittable) { app.swipeUp() }
            XCTAssertTrue(row.waitForExistence(timeout: 15), "no Knowledge in Notes")
            row.tap()
            XCTAssertTrue(any["knowledge.go.graph"].firstMatch.waitForExistence(timeout: 10), "no Graph row")
            XCTAssertTrue(any["knowledge.hero"].firstMatch.exists, "no Today's note hero on the list")
            any["knowledge.go.daily"].firstMatch.tap()
        }
        let calendar = any["knowledge.calendar"].firstMatch
        XCTAssertTrue(calendar.waitForExistence(timeout: 10), "no calendar")
        XCTAssertGreaterThanOrEqual(any.matching(NSPredicate(format: "identifier BEGINSWITH 'knowledge.day'")).count, 28,
                                    "the month's days are missing")
        if PhoneLibrary.usesTabletShell(app) {
            let today = app.buttons["knowledge.today"].firstMatch
            XCTAssertTrue(today.waitForExistence(timeout: 5), "no Today's note button")
            today.tap()
            let editor = any["markdown.title"].firstMatch
            if !editor.waitForExistence(timeout: 10) {
                let shown = app.staticTexts.allElementsBoundByIndex.prefix(40).map(\.label).filter { !$0.isEmpty }
                XCTFail("today's note did not open; on screen: \(shown)")
            }
        }
    }
}
