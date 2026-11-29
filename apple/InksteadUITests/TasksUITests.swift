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
        // Close the menu by a tap beside it, not at the window's middle: on the open Duo that is the hinge, the menu
        // stayed open and its dismiss region covered Clear (r20b: "Not hittable" at 737, 153).
        // Then, where the popover stays up (r22 open Duo: the tap beside it didn't close it), Escape, and last the
        // chip that opened it.
        let closed = NSPredicate(format: "exists == false")
        func menuCloses(_ seconds: TimeInterval) -> Bool {
            XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: closed, object: markdown)], timeout: seconds) == .completed
        }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.95)).tap()
        if !menuCloses(2) { app.typeKey(XCUIKeyboardKey.escape, modifierFlags: []) }
        if !menuCloses(2) { app.buttons["tasks.filter.sources"].firstMatch.tap() }
        XCTAssertTrue(menuCloses(3), "the sources menu did not close")
        // Clear ends the row of chips, which scrolls sideways: in a narrow column (the open Duo's half beside the
        // hinge) it starts out of view, and XCUITest can't scroll it there itself (r18 open Duo: hit point {-1, -1}).
        let clear = app.buttons["tasks.clear"].firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: 5), "no Clear while filtering")
        // Swiped on a chip, so the row itself scrolls (not the list around it).
        let chip = app.buttons["tasks.filter.sources"].firstMatch
        for _ in 0..<4 where !clear.isHittable && chip.exists && chip.isHittable {
            chip.swipeLeft(velocity: .slow)
        }
        clear.tap()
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
        // The sheet settles first: in r11 it was still moving when Today was tapped, and the tap chose nothing.
        let todayChip = app.buttons["tasks.picker.today"].firstMatch
        var last = CGRect.null
        for _ in 0..<10 where todayChip.frame != last {
            last = todayChip.frame
            _ = todayChip.waitForNonExistence(timeout: 0.3)
        }
        // Any picker line with the date: on the iPhone the first match kept the old text while the screen showed
        // "📅 2026-11-27" (r8 recording), so the line is found by what it says, not by being first.
        let dated = app.staticTexts.matching(identifier: "tasks.picker.line")
            .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "📅", "📅")).firstMatch
        todayChip.tap()
        if !dated.waitForExistence(timeout: 3) {
            // Kept for the run's report: what the screen and the tree showed, then one more tap.
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "after Today"
            shot.lifetime = .keepAlways
            add(shot)
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "tree after Today"
            tree.lifetime = .keepAlways
            add(tree)
            todayChip.tap()
        }
        XCTAssertTrue(dated.waitForExistence(timeout: 5), "no date in the line: \(line.label)")
        app.buttons["tasks.picker.done"].firstMatch.tap()

        // Now due today, in its file.
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Today")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 5), "Today group not shown")
    }
}
