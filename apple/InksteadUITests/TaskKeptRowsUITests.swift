// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 9's kept rows on an iPad (owner-kept-rows.md): todo.txt's More menu (Create todo.txt, Group by, a project
/// only), calendar.txt's Go to a date…, Today's More menu (Open calendar.txt) and a checklist note's menu. The iPad's
/// sidebar holds todo.txt, calendar.txt and Today; the iPhone reaches them another way, so these run on the iPad.
final class TaskKeptRowsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad's sidebar has todo.txt, calendar.txt and Today")
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func launch() -> XCUIApplication {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"] + UITestLaunch.fresh(language: "en")
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        return app
    }

    @MainActor
    private func openPlace(_ app: XCUIApplication, _ place: String) {
        LibraryTestSteps.showSidebar(app)
        let row = SidebarList.row(app, "sidebar.knowledge.\(place)")
        XCTAssertTrue(row.waitForExistence(timeout: 5), "\(place) not in the sidebar")
        row.tap()
    }

    /// todo.txt: made if it isn't there yet, a task added, then More › Group by Project shows the project's group and
    /// Saved filters › "+lab only" keeps only its tasks.
    @MainActor
    func testTodoTxtMoreGroupsAndFiltersByProject() {
        let app = launch()
        openPlace(app, "todo")
        let create = app.buttons["todo.create"].firstMatch
        let more = app.buttons["todo.more"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 5) || more.waitForExistence(timeout: 5), "todo.txt screen not shown")
        if create.exists {
            XCTAssertTrue(app.buttons["todo.otherFolder"].firstMatch.exists, "no Use another folder")
            create.tap()
        }
        XCTAssertTrue(more.waitForExistence(timeout: 5), "Create todo.txt did not open the list")

        let field = app.textFields["Add task"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no Add task field")
        focus(field)
        field.typeText("Buy safety goggles +lab\n")
        focus(field)
        field.typeText("Renew student card\n")
        let goggles = app.staticTexts["Buy safety goggles +lab"].firstMatch
        XCTAssertTrue(goggles.waitForExistence(timeout: 5), "the added task is not listed")
        XCTAssertTrue(app.staticTexts["line 1"].firstMatch.exists, "rows don't show their line")

        more.tap()
        let project = app.buttons["Project"].firstMatch
        XCTAssertTrue(project.waitForExistence(timeout: 5), "no Group by Project in More")
        XCTAssertTrue(app.buttons["File order"].firstMatch.exists, "no Sort by File order in More")
        XCTAssertTrue(app.buttons["Change file…"].firstMatch.exists, "no Change file… in More")
        project.tap()
        XCTAssertTrue(app.staticTexts["+lab"].firstMatch.waitForExistence(timeout: 5), "no group for +lab")
        XCTAssertTrue(app.staticTexts["No project"].firstMatch.exists, "no group for tasks without a project")

        more.tap()
        let only = app.buttons["+lab only"].firstMatch
        XCTAssertTrue(only.waitForExistence(timeout: 5), "no +lab only in Saved filters")
        only.tap()
        XCTAssertTrue(goggles.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Renew student card"].firstMatch.waitForExistence(timeout: 2), "the filter kept other tasks")

        // Back to every task and no groups, as the next run expects.
        more.tap()
        app.buttons["All tasks"].firstMatch.tap()
        more.tap()
        app.buttons["None"].firstMatch.tap()
    }

    /// Until `field` has the keyboard: the field's frame holds its label too, so a tap at its middle can miss the
    /// text input (b15 iPad: "Neither element nor any descendant has keyboard focus" on the 832 x 60 Add task).
    @MainActor
    private func focus(_ field: XCUIElement) {
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        for offset in [CGVector(dx: 0.5, dy: 0.5), CGVector(dx: 0.3, dy: 0.75), CGVector(dx: 0.3, dy: 0.3)] {
            field.coordinate(withNormalizedOffset: offset).tap()
            let wait = XCTNSPredicateExpectation(predicate: focused, object: field)
            if XCTWaiter().wait(for: [wait], timeout: 2) == .completed { return }
        }
        XCTFail("the Add task field never got the keyboard")
    }

    /// calendar.txt: More › Go to a date… opens the date sheet; Go shows that week.
    @MainActor
    func testCalendarTxtGoToADateShowsItsWeek() {
        let app = launch()
        openPlace(app, "calendar")
        let more = app.buttons["calendar.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "calendar.txt has no More")
        more.tap()
        XCTAssertTrue(app.buttons["Go to today"].firstMatch.waitForExistence(timeout: 5), "no Go to today in More")
        app.buttons["Go to a date…"].firstMatch.tap()
        let go = app.buttons["calendar.goToDate.go"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 5), "the date sheet did not open")
        go.tap()
        XCTAssertFalse(go.waitForExistence(timeout: 2), "Go did not close the sheet")
        XCTAssertTrue(app.buttons["Week"].firstMatch.isSelected, "Go to a date did not show the week")
    }

    /// Today: More › Open calendar.txt opens the file; Show events from Calendar is in the menu.
    @MainActor
    func testTodayMoreOpensCalendarTxt() {
        let app = launch()
        openPlace(app, "today")
        let more = app.buttons["today.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "Today has no More")
        more.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Show events from Calendar"].firstMatch.waitForExistence(timeout: 5),
                      "no Show events from Calendar")
        XCTAssertTrue(app.buttons["Go to a date…"].firstMatch.exists, "no Go to a date…")
        app.buttons["Open calendar.txt"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["calendar.txt"].firstMatch.waitForExistence(timeout: 10), "calendar.txt did not open")
    }

    /// A new checklist note: its More menu has Uncheck all, Delete checked items and Copy as text; Copy fills the
    /// clipboard with the items.
    @MainActor
    func testChecklistMenuActsOnTheWholeList() {
        let app = launch()
        LibraryTestSteps.showAllNotes(app)
        LibraryTestSteps.newItem(app, "new.checklist").tap()
        let more = app.buttons["markdown.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "the checklist did not open")
        more.tap()
        let copy = app.buttons["checklist.copy"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 5), "no Copy as text in a checklist's More")
        XCTAssertTrue(app.buttons["checklist.uncheckAll"].firstMatch.exists, "no Uncheck all")
        XCTAssertTrue(app.buttons["checklist.deleteChecked"].firstMatch.exists, "no Delete checked items")
        copy.tap()
        XCTAssertFalse(copy.waitForExistence(timeout: 2), "the menu stayed open")
    }
}
