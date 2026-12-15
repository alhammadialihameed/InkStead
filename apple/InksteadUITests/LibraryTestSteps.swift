// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Steps through the library that follow flow 1's decisions (2026-11-26): All notes lists notes only, so a top-level
/// folder is found in the iPad sidebar or on the iPhone's Notes home; New has Notebook, Note, Whiteboard, Recording and
/// Folder, and the other kinds under More.
@MainActor
enum LibraryTestSteps {
    /// The New menu's items under More.
    static let underMore: Set<String> = ["new.scan", "new.import", "new.planner", "new.checklist", "new.fromTemplate",
                                         "new.database", "new.webPage"]

    /// A top-level folder whose name starts with `name`: the sidebar's row in the tablet shell (an iPad, the open Duo),
    /// the Notes home's row in the phone shell.
    static func folder(_ app: XCUIApplication, startingWith name: String) -> XCUIElement {
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneLibrary.showNotes(app)
            let row = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "notes.folder", name)).firstMatch
            for _ in 0..<3 {
                if row.waitForExistence(timeout: 3) { break }
                app.swipeUp()
            }
            return row
        }
        // On an iPad the sidebar shows beside the content in landscape; in portrait it is hidden until shown. (The
        // open Duo shows it beside the content either way.)
        if UIDevice.current.userInterfaceIdiom == .pad, XCUIDevice.shared.orientation != .landscapeLeft {
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        showSidebar(app)
        let row = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "sidebar.folder", name)).firstMatch
        // The system sidebar list makes only the rows on screen: scroll the list itself until the row is there.
        let list = app.collectionViews.containing(NSPredicate(format: "identifier BEGINSWITH 'sidebar.'")).firstMatch
        for _ in 0..<6 {
            if row.waitForExistence(timeout: 2), row.isHittable { break }
            guard list.exists else { break }
            let frame = list.frame
            let visibleMinX = max(frame.minX, 0)
            let dx = (visibleMinX + min(frame.maxX - visibleMinX, 200) / 2 - frame.minX) / max(frame.width, 1)
            list.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.75))
                .press(forDuration: 0.1, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.3)))
        }
        return row
    }

    /// The tablet shell's sidebar, shown with the bar's Show Sidebar button when it is hidden: a split view can keep it
    /// hidden even in landscape (batch 3b, iPad: "Show Sidebar" in the bar, no sidebar rows).
    /// On iOS 26 the bar's button has no `ToggleSidebar` identifier, only its label (iPad portrait: the first run's
    /// test found no way to Settings), so it is found by either; and a sidebar row counts only when it can be tapped.
    static func showSidebar(_ app: XCUIApplication) {
        let place = app.buttons["sidebar.allNotes"].firstMatch
        let toggle = sidebarToggle(app)
        for _ in 0..<2 {
            if place.waitForExistence(timeout: 2), place.isHittable { break }
            guard toggle.exists, toggle.isHittable else { return }
            toggle.tap()
        }
    }

    /// The bar's Show Sidebar button, by its identifier or by its label in the test languages (Arabic runs too).
    static func sidebarToggle(_ app: XCUIApplication) -> XCUIElement {
        let labels = ["Show Sidebar", "إظهار الشريط الجانبي", "Toon navigatiekolom"]
        return app.buttons.matching(NSPredicate(format: "identifier == 'ToggleSidebar' OR label IN %@", labels)).firstMatch
    }

    /// Settings › Audio and AI › AI: waits for the Audio and AI list, scrolls that list itself until the AI row can be
    /// tapped, and taps it. A swipe that starts on the Speech row opens Speech instead on a slow drag (the flaky
    /// "Failed to tap settings.ai" in MarkdownViewsUITests), so the drag starts on the list's own lower part.
    @MainActor
    static func openAISettings(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let ai = app.buttons["settings.ai"].firstMatch
        let list = app.collectionViews.containing(NSPredicate(
            format: "identifier BEGINSWITH 'audio.settings.' OR identifier == 'settings.speech' OR identifier == 'settings.ai'"
        )).firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 10), "the Audio and AI page did not open", file: file, line: line)
        for _ in 0..<8 {
            if ai.waitForExistence(timeout: 1), ai.isHittable { break }
            let from = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            from.press(forDuration: 0.1, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        }
        XCTAssertTrue(ai.waitForExistence(timeout: 5) && ai.isHittable, "no AI row in Audio and AI", file: file, line: line)
        ai.tap()
    }

    /// Back one screen in the library: the navigation bar's own back button. The bar's first button is the sidebar's
    /// on an iPad, not Back (batch 3: a folder made "inside" the one just left).
    static func goBack(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let back = app.navigationBars.buttons.matching(identifier: "BackButton").firstMatch
        if back.waitForExistence(timeout: 5) {
            back.tap()
        } else {
            // A crumb of the path above the folder (iPad), its last one before the current folder.
            let crumbs = app.buttons.matching(identifier: "breadcrumb.segment").allElementsBoundByIndex.filter(\.isEnabled)
            XCTAssertFalse(crumbs.isEmpty, "no way back", file: file, line: line)
            crumbs.last?.tap()
        }
    }

    /// Opens the top-level folder whose name starts with `name`.
    static func openFolder(_ app: XCUIApplication, startingWith name: String, file: StaticString = #filePath, line: UInt = #line) {
        let row = folder(app, startingWith: name)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "\(name) not shown", file: file, line: line)
        row.tap()
    }

    /// All notes: the iPad's first screen; on an iPhone, Notes › All notes.
    static func showAllNotes(_ app: XCUIApplication) {
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneLibrary.showNotes(app)
            app.buttons["notes.allNotes"].firstMatch.tap()
        } else {
            // A book or notebook the app reopened at launch covers the library: back to it first (r25 open Duo: the
            // sidebar search scrolled the reader's own list instead).
            let library = app.buttons["workspace.library"].firstMatch
            if library.waitForExistence(timeout: 2), library.isHittable { library.tap() }
            // Chosen again, the place goes back to its top (TabletRootView), so this also leaves a folder.
            showSidebar(app)
            let row = SidebarList.row(app, "sidebar.allNotes")
            if row.waitForExistence(timeout: 5) { row.tap() }
        }
    }

    /// Opens the import sheet: Import in the iPad's bar; on an iPhone, where Import is in the bar's More menu (a
    /// submenu there, without its primary action), New › More › Import… from All notes.
    static func openImport(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        if !PhoneLibrary.usesTabletShell(app) {
            showAllNotes(app)
            newItem(app, "new.import", file: file, line: line).tap()
        } else {
            let button = app.buttons["library.import"].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10), "no Import in the bar", file: file, line: line)
            button.tap()
        }
    }

    /// Opens New and returns the item `id` (`new.scan`), opening More first for the items under it.
    static func newItem(_ app: XCUIApplication, _ id: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        // New's first rows, by id or by words (at the largest sizes in Arabic More loses its id, M12e); by words only
        // without an id, so the bar's own More (OverflowBarButtonItem) and a tile's More don't count.
        let firstRows = app.buttons.matching(NSPredicate(
            format: "identifier IN %@ OR (label IN %@ AND identifier == '')",
            ["new.notebook", "new.note", "new.more"], [englishLabels["new.more"], arabicLabels["new.more"]].compactMap { $0 }))
        let new = app.buttons["library.new"].firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 10), "no New in the bar", file: file, line: line)
        // The first tap after a launch can land while the bar is still settling and open nothing (M12e iPad): once more.
        for _ in 0..<2 where !firstRows.firstMatch.exists {
            new.tap()
            _ = firstRows.firstMatch.waitForExistence(timeout: 3)
        }
        // Lumen places these actions directly below a divider. An existing
        // developer profile can have that menu even in another area's test.
        if underMore.contains(id), !app.buttons[id].firstMatch.exists {
            let more = app.buttons.matching(NSPredicate(
                format: "identifier == 'new.more' OR (label IN %@ AND identifier == '')",
                [englishLabels["new.more"], arabicLabels["new.more"]].compactMap { $0 })).firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 5), "no More in New", file: file, line: line)
            more.tap()
        }
        // By its id, or by its words: in a nested menu on an iPhone-sized system (the open Duo) the item shows but
        // its id is not exposed (as Flow3's filter value, run 1c); in Arabic too (M12d: "no Web page in New").
        let words = [englishLabels[id], arabicLabels[id]].compactMap { $0 }
        let item = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label IN %@", id, words)).firstMatch
        // At the largest text sizes More is taller than the screen and its last rows aren't made until it scrolls
        // (M12e iPhone: Web page below Template). A quick flick scrolls the menu; it lifts too fast to choose a row.
        for _ in 0..<4 where !(item.exists && item.isHittable) {
            if item.waitForExistence(timeout: 1) && item.isHittable { break }
            let menu = app.collectionViews.containing(NSPredicate(format: "identifier IN %@", ["new.scan", "new.import"])).firstMatch
            guard menu.exists else { break }
            menu.swipeUp(velocity: .fast)
        }
        XCTAssertTrue(item.waitForExistence(timeout: 5), "\(id) not in New", file: file, line: line)
        return item
    }

    /// The words of New's items under More, for systems that don't expose their ids.
    static let englishLabels: [String: String] = [
        "new.scan": "Scan document", "new.import": "Import…", "new.planner": "Planner", "new.checklist": "New checklist",
        "new.fromTemplate": "New note from template", "new.database": "New database view", "new.webPage": "Web page",
        "new.more": "More", "new.whiteboard": "Whiteboard",
    ]

    /// The same in Arabic, for the tests that walk the Arabic screens (Localizable.xcstrings).
    static let arabicLabels: [String: String] = [
        "new.webPage": "صفحة ويب", "new.more": "المزيد", "new.whiteboard": "سبورة",
    ]

    /// Opens a file of the library (a PDF, an ePub) whose name contains `name`, from All notes; false when it isn't
    /// listed. Only file tiles: a note can carry the same word ("Excerpts - Mechanics", r16 iPad). On an iPhone the
    /// app starts on the Notes home, which lists places, not items (r16 iPhone: "the PDF is not in the library").
    @discardableResult
    static func openFile(_ app: XCUIApplication, named name: String, timeout: TimeInterval = 20) -> Bool {
        showAllNotes(app)
        let kinds = ["library.notebook", "library.note", "library.file"]
        _ = app.buttons.matching(NSPredicate(format: "identifier IN %@", kinds)).firstMatch.waitForExistence(timeout: timeout)
        let tile = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "library.file", name)).firstMatch
        // All notes is a lazy grid, newest first: the file can be below the screen, and not in the tree until then.
        let grid = app.scrollViews.containing(NSPredicate(format: "identifier IN %@", kinds)).firstMatch
        let allNotes = app.buttons["notes.allNotes"].firstMatch
        for _ in 0..<8 {
            if tile.waitForExistence(timeout: 2), tile.isHittable { break }
            // Back on the iPhone's Notes home (r18b: All notes opened, then the Notes home showed again after a
            // freshly seeded launch): All notes again, not a swipe of the home.
            if allNotes.exists, allNotes.isHittable {
                allNotes.tap()
            } else if grid.exists {
                grid.swipeUp()
            } else {
                app.swipeUp()
            }
        }
        guard tile.exists, tile.isHittable else { return false }
        tile.tap()
        return true
    }

}
