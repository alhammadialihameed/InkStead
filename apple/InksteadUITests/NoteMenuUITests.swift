// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The note's menus (docs/spec/tools/note-menu.md): each item of More and of the page menu does
/// what it says (T3), every More row stays inside the window at the largest text size (T4),
/// Delete page is dimmed on the only page (T5), and on an iPhone the page menu is a sheet that a
/// swipe down closes (T7).
final class NoteMenuUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// Opens the sample notebook, or a new one-page notebook with `fresh`.
    @MainActor
    private func open(fresh: Bool = false, arguments: [String] = []) -> XCUIApplication {
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh() + arguments
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !PhoneLibrary.usesTabletShell(app) {
            // At the largest text sizes on a short screen (the Duo's cover) All notes is below the fold.
            PhoneLibrary.showNotes(app)
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        if fresh {
            let new = app.descendants(matching: .any).matching(identifier: "library.new").firstMatch
            XCTAssertTrue(new.waitForExistence(timeout: 10), "no New")
            new.tap()
            let notebook = app.buttons["new.notebook"].firstMatch
            XCTAssertTrue(notebook.waitForExistence(timeout: 5), "no Notebook in New")
            notebook.tap()
        } else {
            let notebook = app.buttons["library.notebook"].firstMatch
            XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
            notebook.tap()
        }
        XCTAssertTrue(app.staticTexts["editor.pageNumber"].firstMatch.waitForExistence(timeout: 10), "the editor did not open")
        return app
    }

    private func more(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
    }

    /// Opens More and returns the row `id`.
    @MainActor
    private func moreRow(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        more(app).tap()
        let row = app.buttons[id].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "\(id) is not in More")
        return row
    }

    /// Closes More without picking anything.
    @MainActor
    private func closeMore(_ app: XCUIApplication) {
        let done = app.buttons["editor.more.done"].firstMatch
        if done.exists { done.tap() } else { app.staticTexts["editor.pageNumber"].firstMatch.tap() }
        XCTAssertTrue(app.buttons["editor.deletePage"].firstMatch.waitForNonExistence(timeout: 5), "More stayed open")
    }

    private func pageCount(_ app: XCUIApplication) -> Int {
        Int(app.staticTexts["editor.pageNumber"].firstMatch.label.split(separator: " ").last ?? "") ?? 0
    }

    /// Taps `element` once it is on screen and has stopped moving. A sheet that opens after another
    /// has closed (Add page in More, then the paper sheet) is still sliding in when it first shows;
    /// a tap then lands where the button was, not where it ends up.
    @MainActor
    private func tapWhenSettled(_ element: XCUIElement, _ what: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "no \(what)")
        var last = CGRect.null
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            let now = element.frame
            if now == last, element.isHittable { break }
            last = now
            Thread.sleep(forTimeInterval: 0.25)
        }
        element.tap()
    }

    /// Holds page `number` in the Pages panel (iPad) for its menu.
    @MainActor
    private func holdPage(_ app: XCUIApplication, _ number: Int = 1) {
        let page = app.buttons["pages.page.\(number)"].firstMatch
        if !page.exists { app.buttons["editor.pages"].firstMatch.tap() }
        XCTAssertTrue(page.waitForExistence(timeout: 5), "no page \(number) in the Pages panel")
        page.press(forDuration: 1.0)
    }

    /// T3: Bookmark, Read mode and Add page in More each do what they say.
    @MainActor
    func testEachMoreItemDoesWhatItSays() {
        let app = open()
        let bookmark = moreRow(app, "editor.bookmark")
        let wasMarked = bookmark.label.contains("Remove")
        bookmark.tap()
        XCTAssertEqual(moreRow(app, "editor.bookmark").label.contains("Remove"), !wasMarked, "Bookmark didn't change the page")
        app.buttons["editor.bookmark"].firstMatch.tap()

        moreRow(app, "editor.readMode").tap()
        XCTAssertTrue(moreRow(app, "editor.readMode").label.contains("Leave"), "Read mode didn't start")
        // While reading, what would change the pages is dimmed (T5), not offered and then ignored.
        XCTAssertFalse(app.buttons["editor.addPage"].firstMatch.isEnabled, "Add page is on in read mode")
        XCTAssertFalse(app.buttons["editor.changePaper"].firstMatch.isEnabled, "Change paper is on in read mode")
        app.buttons["editor.readMode"].firstMatch.tap()

        let count = pageCount(app)
        moreRow(app, "editor.addPage").tap()
        let grid = app.buttons["template.grid"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 5), "paper picker not shown")
        grid.tap()
        app.buttons["template.confirm"].firstMatch.tap()
        let added = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in self.pageCount(app) == count + 1 }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [added], timeout: 5), .completed, "Add page added none")
    }

    /// T3: Duplicate, Bookmark, Lock page and Read mode in the page menu each do what they say.
    @MainActor
    func testEachPageMenuItemDoesWhatItSays() throws {
        try XCTSkipUnless(isPad, "the Pages panel's menu; the iPhone's sheet is testThePageMenuIsASheetOnAnIPhone")
        let app = open()
        let count = pageCount(app)
        holdPage(app)
        let duplicate = app.buttons["pageMenu.duplicate"].firstMatch
        XCTAssertTrue(duplicate.waitForExistence(timeout: 5), "no Duplicate in the page menu")
        duplicate.tap()
        let copied = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in self.pageCount(app) == count + 1 }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [copied], timeout: 5), .completed, "Duplicate made no copy")

        holdPage(app)
        let bookmark = app.buttons["pageMenu.bookmark"].firstMatch
        XCTAssertTrue(bookmark.waitForExistence(timeout: 5))
        let wasMarked = bookmark.label.contains("Remove")
        bookmark.tap()
        holdPage(app)
        XCTAssertEqual(app.buttons["pageMenu.bookmark"].firstMatch.label.contains("Remove"), !wasMarked, "Bookmark didn't change the page")

        let lock = app.buttons["editor.lockPage"].firstMatch
        XCTAssertTrue(lock.waitForExistence(timeout: 5), "no Lock page")
        XCTAssertEqual(lock.label, "Lock page")
        lock.tap()
        holdPage(app)
        let unlock = app.buttons["editor.lockPage"].firstMatch
        XCTAssertTrue(unlock.waitForExistence(timeout: 5))
        XCTAssertEqual(unlock.label, "Unlock page", "Lock page didn't lock it")
        unlock.tap()

        holdPage(app)
        let read = app.buttons["editor.pageReadMode"].firstMatch
        XCTAssertTrue(read.waitForExistence(timeout: 5), "no Read mode in the page menu")
        read.tap()
        XCTAssertTrue(moreRow(app, "editor.readMode").label.contains("Leave"), "Read mode didn't start")
    }

    /// T5: on the only page Delete page is dimmed in More (and in the page menu on an iPad); with
    /// a second page it isn't.
    @MainActor
    func testDeletePageIsDimmedOnTheOnlyPage() {
        let app = open(fresh: true)
        XCTAssertEqual(pageCount(app), 1)
        let delete = moreRow(app, "editor.deletePage")
        XCTAssertFalse(delete.isEnabled, "Delete page is not dimmed on the only page")
        closeMore(app)
        if isPad {
            holdPage(app)
            let inMenu = app.buttons["pageMenu.delete"].firstMatch
            XCTAssertTrue(inMenu.waitForExistence(timeout: 5), "no Delete page in the page menu")
            XCTAssertFalse(inMenu.isEnabled, "the page menu's Delete page is not dimmed")
            app.buttons["pageMenu.duplicate"].firstMatch.tap()
        } else {
            moreRow(app, "editor.addPage").tap()
            let confirm = app.buttons["template.confirm"].firstMatch
            tapWhenSettled(confirm, "Add in the paper sheet")
            XCTAssertTrue(confirm.waitForNonExistence(timeout: 5), "the paper sheet stayed open")
        }
        let two = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in self.pageCount(app) == 2 }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [two], timeout: 10), .completed, "no second page")
        XCTAssertTrue(moreRow(app, "editor.deletePage").isEnabled, "Delete page stays dimmed with two pages")
    }

    /// T4: at the largest text size every More row is inside the window and reachable.
    @MainActor
    func testAtTheLargestTextSizeEveryRowIsInsideTheWindow() {
        let app = open(arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        more(app).tap()
        let ids = ["editor.find", "editor.bookmark", "editor.addPage", "editor.overview", "editor.changePaper",
                   "editor.readMode", "editor.more.info", "editor.exportPDF", "editor.deletePage"]
        XCTAssertTrue(app.buttons[ids[0]].firstMatch.waitForExistence(timeout: 5), "More did not open")
        let window = app.windows.firstMatch.frame
        let menu = app.descendants(matching: .any).matching(identifier: "editor.moreMenu").firstMatch
        for id in ids {
            let row = app.buttons[id].firstMatch
            XCTAssertTrue(row.exists, "\(id) is not in More")
            // Scroll to it where the menu scrolls at this size, until all of it is inside the window: a
            // row is hittable as soon as its middle shows, with its bottom still under the edge.
            var tries = 0
            while !(row.isHittable && window.contains(row.frame)), tries < 8, menu.exists {
                menu.swipeUp(velocity: .slow)
                tries += 1
            }
            XCTAssertTrue(row.isHittable, "\(id) can't be reached")
            XCTAssertGreaterThanOrEqual(row.frame.minX, window.minX - 0.5, "\(id) is cut off on the left: \(row.frame)")
            XCTAssertLessThanOrEqual(row.frame.maxX, window.maxX + 0.5, "\(id) is cut off on the right: \(row.frame)")
            XCTAssertTrue(window.contains(row.frame), "\(id) is outside the window: \(row.frame)")
            XCTAssertGreaterThanOrEqual(row.frame.height, 44 - 0.01, "\(id) is \(row.frame.height) pt high")
        }
    }

    /// T7: on an iPhone, holding a page in the overview opens the page menu as a sheet; a swipe
    /// down closes it.
    @MainActor
    func testThePageMenuIsASheetOnAnIPhone() throws {
        try XCTSkipIf(isPad, "the iPhone's page menu")
        let app = open()
        // The open Duo has the iPad layout, where the page menu is a menu, not a sheet.
        try XCTSkipIf(PhoneLibrary.isWideWindow(app), "the open Duo has the iPad layout")
        moreRow(app, "editor.overview").tap()
        let page = app.descendants(matching: .any).matching(identifier: "overview.page.1").firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 5), "the overview did not open")
        page.press(forDuration: 1.0)
        let sheet = app.descendants(matching: .any).matching(identifier: "pageMenu.sheet").firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "the page menu is not a sheet")
        for id in ["pageMenu.duplicate", "pageMenu.bookmark", "pageMenu.delete"] {
            let row = app.buttons[id].firstMatch
            // On a short screen (the Duo's cover, 678 pt) the lower rows are under the sheet's first height, and a
            // List row off screen is not in the tree: the sheet is dragged up until it shows.
            for _ in 0..<3 where !row.exists { sheet.swipeUp(velocity: .slow) }
            XCTAssertTrue(row.exists, "\(id) is not in the sheet")
            XCTAssertGreaterThanOrEqual(row.frame.height, 44 - 0.01, "\(id) is \(row.frame.height) pt high")
        }
        // From the sheet's title bar: the sheet is full height only (.large), and on the Duo's cover its top is 8 pt
        // from the screen's edge, where a drag from the grabber is the system's own top-edge gesture and never reaches
        // the sheet (batch 2: three drags, the sheet stayed). The title bar sits clear of that edge and drags the sheet,
        // not its list. Up to three tries.
        let bar = sheet.navigationBars.firstMatch
        for _ in 0..<3 where sheet.exists {
            let start = bar.exists
                ? bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                : sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 44))
            start.press(forDuration: 0.05, thenDragTo: app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
            _ = sheet.waitForNonExistence(timeout: 2)
        }
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 3), "a swipe down did not close the sheet")
        XCTAssertTrue(page.exists, "the overview closed with the sheet")
    }
}
