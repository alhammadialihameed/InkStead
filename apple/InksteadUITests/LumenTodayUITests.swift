// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Lumen Today (`-lumen.today` with the Lumen shell, Debug builds), on an iPad (landscape) and an iPhone: the date as
/// over-line once, the hero card, and a task ticked off with the count rolling down and Undo bringing it back. The
/// sample tasks dated today come from `-demo.today`.
final class LumenTodayUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testTodayShowsTheDateOnceAndTheHeroCard() {
        let app = launchToday()
        // The over-line: on iPad in the page (its identifier), on iPhone in the bar's large title, where the bar keeps
        // only the text; found there by the weekday it starts with.
        let weekday = Date.now.formatted(.dateTime.weekday(.wide))
        let overline = app.descendants(matching: .any)["lumen.overline"].firstMatch
        let inBar = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", weekday)).firstMatch
        XCTAssertTrue(overline.waitForExistence(timeout: 5) || inBar.waitForExistence(timeout: 5), "no over-line with the date")
        // The old Today's own date line ("Friday, December 11") is gone: the over-line replaces it.
        let classicDate = Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day())
        XCTAssertFalse(app.staticTexts[classicDate].exists, "the date shows twice")
        XCTAssertTrue(app.descendants(matching: .any)["lumen.today.hero"].firstMatch.waitForExistence(timeout: 5),
                      "no hero card")
    }

    @MainActor
    func testWeekdaysKeepTheirOwnSpaceAtLargestTextSize() {
        let app = launchToday(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let days = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'today.day.'"))
        XCTAssertTrue(days.firstMatch.waitForExistence(timeout: 10))
        let frames = days.allElementsBoundByIndex.map(\.frame).filter { !$0.isEmpty }.sorted { $0.minX < $1.minX }
        XCTAssertGreaterThanOrEqual(frames.count, 2)
        for (day, next) in zip(frames, frames.dropFirst()) {
            XCTAssertLessThanOrEqual(day.maxX, next.minX, "weekday targets overlap")
            XCTAssertGreaterThanOrEqual(day.width, 44)
        }
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = (UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone") + "-light-en-Today-large"
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testWeekAndAgendaShots() {
        let app = launchToday()
        let calendar = app.buttons["today.calendar"].firstMatch
        XCTAssertTrue(calendar.waitForExistence(timeout: 10))
        let count = app.descendants(matching: .any)["lumen.today.taskCount"].firstMatch
        XCTAssertTrue(count.wait(for: \.label, toEqual: "2", timeout: 20))
        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        capture("Today week")
        calendar.tap()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        capture("Today calendar")
        done.tap()
        let addEntry = app.buttons["today.calendar.add"].firstMatch
        scrollTo(addEntry, in: app)
        XCTAssertTrue(addEntry.isHittable)
        capture("Today agenda")
        addEntry.tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5))
        capture("Today new entry")
    }

    @MainActor
    func testAgendaOpensSourceShots() {
        let app = launchToday()
        let count = app.descendants(matching: .any)["lumen.today.taskCount"].firstMatch
        XCTAssertTrue(count.wait(for: \.label, toEqual: "2", timeout: 20))
        let source = app.buttons.matching(identifier: "today.agenda.source")
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "pendulum")).firstMatch
        scrollTo(source, in: app)
        XCTAssertTrue(source.isHittable)
        let agenda = XCTAttachment(screenshot: app.screenshot())
        agenda.name = "Today agenda source"
        agenda.lifetime = .keepAlways
        add(agenda)
        source.tap()
        XCTAssertTrue(app.buttons["markdown.back"].firstMatch.waitForExistence(timeout: 10))
        let note = XCTAttachment(screenshot: app.screenshot())
        note.name = "Today agenda opened note"
        note.lifetime = .keepAlways
        add(note)
    }

    @MainActor
    func testTickingATaskOffCountsDownAndUndoBringsItBack() {
        let app = launchToday()
        let count = app.descendants(matching: .any)["lumen.today.taskCount"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 10), "no task count")
        // The sample note is indexed after launch; Today reloads when the library changes.
        XCTAssertTrue(count.wait(for: \.label, toEqual: "2", timeout: 20), "the two sample tasks for today: \(count.label)")
        let check = app.descendants(matching: .any)["lumen.today.check"].firstMatch
        scrollTo(check, in: app)
        check.tap()
        XCTAssertTrue(count.wait(for: \.label, toEqual: "1", timeout: 5), "the count did not roll down: \(count.label)")
        let undo = app.buttons["Undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "no Undo in the toast")
        undo.tap()
        XCTAssertTrue(count.wait(for: \.label, toEqual: "2", timeout: 10), "Undo did not bring the task back: \(count.label)")
    }

    @MainActor
    private func launchToday(extra: [String] = []) -> XCUIApplication {
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        if pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh() + ["-demo.seed", "-demo.today", "-lumen.shell", "-lumen.today"] + extra
        UITestLaunch.silenceLogs(app)
        app.launch()
        if pad {
            let row = app.buttons["sidebar.today"].firstMatch
            if !row.waitForExistence(timeout: 10) { LibraryTestSteps.showSidebar(app) }
            XCTAssertTrue(row.waitForExistence(timeout: 5), "no Today in the sidebar")
            row.tap()
        } else {
            // The system can expose the visible tab label instead of the SwiftUI identifier after a relaunch.
            let tab = app.tabBars.buttons.matching(NSPredicate(
                format: "identifier == %@ OR label == %@", "lumen.tab.today", "Today"
            )).firstMatch
            XCTAssertTrue(tab.waitForExistence(timeout: 15), "no Today tab")
            tab.tap()
        }
        // The hero card is the Lumen Today's own (a container's identifier would hide those of the rows inside it).
        XCTAssertTrue(app.descendants(matching: .any)["lumen.today.hero"].firstMatch.waitForExistence(timeout: 10),
                      "the Lumen Today did not show")
        return app
    }

    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            app.swipeUp(velocity: .slow)
            _ = element.waitForExistence(timeout: 1)
        }
    }
}
