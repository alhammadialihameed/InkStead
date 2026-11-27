// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Flow 9 on the iPad with the sample: the Tasks list, a chip's menu with
/// its counts and Save view, and the date and reminder picker writing the
/// line it shows into the note.
final class TasksUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFilterAndDateATask() throws {
        // The iPad in landscape, its sidebar beside the content; the iPhone has the Tasks tab.
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 10), "app did not start")

        // The iPhone has no sidebar: Tasks is a tab there (b5c: "Tasks not in the sidebar" on the iPhone).
        let tasks = PhoneLibrary.usesTabletShell(app) ? SidebarList.row(app, "sidebar.tasks") : PhoneTabs.tab(app, "Tasks")
        XCTAssertTrue(tasks.waitForExistence(timeout: 5), "Tasks not in the sidebar or the tab bar")
        tasks.tap()

        // The sample's tasks have no date: No date starts folded.
        let noDate = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "No date")).firstMatch
        XCTAssertTrue(noDate.waitForExistence(timeout: 10), "No date group not shown")
        // The heading's name, not the middle of its full-width row.
        noDate.staticTexts["No date"].firstMatch.tap()
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Measure each length three times")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "sample task not listed")

        // A chip's menu: the sources with their counts; Save view comes with a filter.
        XCTAssertFalse(app.buttons["tasks.saveView"].exists)
        app.buttons["tasks.filter.sources"].firstMatch.tap()
        let markdown = app.buttons["tasks.filter.option.markdown"].firstMatch
        XCTAssertTrue(markdown.waitForExistence(timeout: 5), "sources menu not shown")
        markdown.tap()
        XCTAssertTrue(app.buttons["tasks.saveView"].waitForExistence(timeout: 5), "Save view not shown while filtering")
        XCTAssertTrue(app.staticTexts["tasks.filterCount"].exists, "count of the filter not shown")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        app.buttons["tasks.clear"].firstMatch.tap()
        XCTAssertFalse(app.buttons["tasks.saveView"].waitForExistence(timeout: 2))

        // The picker at the task: the line it will write, then Today.
        // The task's panel, and its Date.
        row.tap()
        let date = app.buttons["tasks.panel.date"].firstMatch
        XCTAssertTrue(date.waitForExistence(timeout: 5), "panel not shown")
        date.tap()
        let line = app.staticTexts["tasks.picker.line"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 5), "picker not shown")
        XCTAssertTrue(line.label.hasPrefix("- [ ] Measure each length three times"), line.label)
        // The picker's own Today, by its id: a label search can find another "Today, …" first (r7 iPhone: the line
        // kept no date). The line is waited for, not read right after the tap.
        app.buttons["tasks.picker.today"].firstMatch.tap()
        let dated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "📅"), object: line)
        XCTAssertEqual(XCTWaiter().wait(for: [dated], timeout: 5), .completed, line.label)
        app.buttons["tasks.picker.done"].firstMatch.tap()

        // Now due today, in its file.
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Today")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 5), "Today group not shown")
    }
}
