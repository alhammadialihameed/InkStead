// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The places around the editor at the largest text size and in Arabic (Phase 5, UI-08 and
/// UI-21): the library's home and a folder, Settings with its groups and one page, the sync
/// status, the import sheet, the tasks list and search results. At AX5 the key controls stay
/// inside the window and keep 44 pt; in Arabic the same controls come in the mirrored order.
/// The editor's own parts are in LargeTextRTLUITests.
final class LargeTextRTLPlacesUITests: XCTestCase {
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUp() {
        continueAfterFailure = true
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    // MARK: Helpers

    @MainActor
    private func launch(_ arguments: [String] = [], language: String = "en") -> XCUIApplication {
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(language: language) + arguments
        UITestLaunch.silenceLogs(app)
        app.launch()
        // Settings is on the iPad sidebar's foot, scrolled out of its list at the largest sizes (batch 11: "app did
        // not start"); New is in the library's bar on both shells.
        let started = app.buttons.matching(NSPredicate(format: "identifier IN %@", ["settings.open", "library.new"])).firstMatch
        XCTAssertTrue(started.waitForExistence(timeout: 30), "app did not start")
        return app
    }

    /// The iPad sidebar's row `id`, the sidebar shown and its own list scrolled to the row.
    @MainActor
    private func sidebarRow(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        LibraryTestSteps.showSidebar(app)
        return SidebarList.row(app, id)
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func window(_ app: XCUIApplication) -> CGRect { app.windows.firstMatch.frame }

    /// `id` is there, has a size, and lies inside the window. A control (`minimum`) is at least that
    /// many points each way.
    @MainActor
    @discardableResult
    private func assertInside(_ app: XCUIApplication, _ id: String, _ name: String, minimum: CGFloat = 0, scrolls: Bool = false,
                              timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) -> CGRect {
        let item = element(app, id)
        guard item.waitForExistence(timeout: timeout) else {
            XCTFail("\(name): \(id) not shown", file: file, line: line)
            return .zero
        }
        let frame = item.frame
        let bounds = window(app).insetBy(dx: -0.5, dy: -0.5)
        XCTAssertTrue(frame.width > 0 && frame.height > 0, "\(name): \(id) has no size: \(frame)", file: file, line: line)
        // In a list that scrolls (`scrolls`) a tall item may run on below the screen: its top and its sides are inside.
        let inside = scrolls
            ? frame.minX >= bounds.minX && frame.maxX <= bounds.maxX && frame.minY >= bounds.minY && frame.minY < bounds.maxY
            : bounds.contains(frame)
        XCTAssertTrue(inside, "\(name): \(id) is cut off: \(frame) in \(bounds)", file: file, line: line)
        if minimum > 0 {
            XCTAssertGreaterThanOrEqual(min(frame.width, frame.height), minimum - 0.5,
                                        "\(name): \(id) is \(frame.size) pt", file: file, line: line)
        }
        return frame
    }

    /// `first` comes before `second` in the reading direction: left of it in English, right of it
    /// in Arabic.
    private func assertOrder(_ first: CGRect, _ second: CGRect, rightToLeft: Bool, _ name: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        guard first != .zero, second != .zero else { return }
        if rightToLeft {
            XCTAssertGreaterThan(first.midX, second.midX, "\(name): not mirrored: \(first) and \(second)", file: file, line: line)
        } else {
            XCTAssertLessThan(first.midX, second.midX, "\(name): out of order: \(first) and \(second)", file: file, line: line)
        }
    }

    /// The side the iPad sidebar is on: the start side (left in English, right in Arabic).
    @MainActor
    private func assertSidebarSide(_ app: XCUIApplication, rightToLeft: Bool, _ name: String,
                                   file: StaticString = #filePath, line: UInt = #line) {
        let sidebar = element(app, "sidebar.allNotes")
        guard sidebar.waitForExistence(timeout: 10) else { return }
        let middle = window(app).midX
        if rightToLeft {
            XCTAssertGreaterThan(sidebar.frame.midX, middle, "\(name): the sidebar is not on the right", file: file, line: line)
        } else {
            XCTAssertLessThan(sidebar.frame.midX, middle, "\(name): the sidebar is not on the left", file: file, line: line)
        }
    }

    @MainActor
    private func openSettingsGeneral(_ app: XCUIApplication) {
        let settings = app.buttons["settings.open"].firstMatch
        if PhoneLibrary.usesTabletShell(app), !(settings.waitForExistence(timeout: 3) && settings.isHittable) {
            _ = sidebarRow(app, "settings.open")
        }
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "no Settings")
        settings.tap()
        // On a phone Settings opens on its groups; on an iPad General shows beside them.
        let general = app.buttons["settings.group.general"].firstMatch
        XCTAssertTrue(general.waitForExistence(timeout: 10), "no General group")
        general.tap()
    }

    @MainActor
    private func openSearch(_ app: XCUIApplication, query: String) {
        if PhoneLibrary.usesTabletShell(app) {
            sidebarRow(app, "sidebar.search").tap()
        } else {
            PhoneLibrary.showNotes(app)
            let search = app.buttons["notes.search"].firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10), "Search row not found")
            search.tap()
        }
        let field = app.searchFields["search.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "search field not found")
        field.tap()
        field.typeText(query)
    }

    @MainActor
    private func openTasks(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            // The sidebar's own list scrolls; app.swipeUp() moved the page beside it (batch 11).
            let tasks = sidebarRow(app, "sidebar.tasks")
            XCTAssertTrue(tasks.waitForExistence(timeout: 10), "Tasks not in the sidebar")
            tasks.tap()
        } else {
            PhoneTabs.tab(app, "Tasks").tap()
        }
    }

    // MARK: The library

    @MainActor
    private func checkLibrary(_ app: XCUIApplication, _ name: String, rightToLeft: Bool) {
        let tablet = PhoneLibrary.usesTabletShell(app)
        if tablet {
            let allNotes = sidebarRow(app, "sidebar.allNotes")
            assertSidebarSide(app, rightToLeft: rightToLeft, name)
            assertInside(app, "sidebar.allNotes", name, minimum: 44)
            allNotes.tap()
        } else {
            LibraryTestSteps.showAllNotes(app)
        }
        // A tile of the grid: at the largest size one is taller than the screen, and the grid scrolls.
        let tiles = ["library.notebook", "library.note", "library.file"]
        let tile = app.buttons.matching(NSPredicate(format: "identifier IN %@", tiles)).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 30), "\(name): All notes is empty")
        let shelf = assertInside(app, tile.identifier, name, scrolls: true)
        let sidebar = element(app, "sidebar.allNotes")
        if tablet, sidebar.exists {
            assertOrder(sidebar.frame, shelf, rightToLeft: rightToLeft, "\(name) sidebar and shelf")
        }
        // All notes lists notes only (flow 1, 26 Nov): School is in the iPad's sidebar or on the iPhone's Notes home.
        LibraryTestSteps.openFolder(app, startingWith: "School")
        // The folder's own screen: its sort menu and its first item. At the largest size the heading row is below
        // the fold (batch 11d: library.sort at y 1496 of 875): drag the page, without a fling, until it shows.
        // Its first item on screen while the page is at its top: the drag to Sort below takes a subfolder above the
        // window (b11f iPhone: "the first item is off screen" when checked after it).
        let item = app.buttons.matching(NSPredicate(format: "identifier IN %@", ["library.notebook", "library.note", "library.folder"])).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "\(name) folder: no items")
        XCTAssertTrue(window(app).insetBy(dx: -0.5, dy: -0.5).intersects(item.frame), "\(name) folder: the first item is off screen")
        let sort = element(app, "library.sort")
        XCTAssertTrue(sort.waitForExistence(timeout: 10), "\(name) folder: no Sort")
        // The grid's scroll view (its folders come first), or the list's in the list layout.
        let holds = NSPredicate(format: "identifier == %@", "library.sort")
        let grid = app.scrollViews.containing(holds).firstMatch
        let page = grid.exists ? grid : app.collectionViews.containing(holds).firstMatch
        for _ in 0..<6 where page.exists && sort.frame.maxY > window(app).maxY {
            page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.1, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
        }
        assertInside(app, "library.sort", "\(name) folder", minimum: 44)
    }

    /// The library with folders (`-demo.seed`): a new one has none (batch 11: "No folders yet").
    @MainActor
    func testLibraryHomeAndAFolderAtTheLargestTextSize() {
        checkLibrary(launch(["-demo.seed"] + Self.largest), "AX5 library", rightToLeft: false)
    }

    @MainActor
    func testLibraryHomeAndAFolderInArabicAreMirrored() {
        checkLibrary(launch(["-demo.seed"], language: "ar"), "Arabic library", rightToLeft: true)
    }

    // MARK: Settings

    @MainActor
    private func checkSettings(_ app: XCUIApplication, _ name: String, rightToLeft: Bool) {
        openSettingsGeneral(app)
        let language = assertInside(app, "settings.language", "\(name) General")
        let groups = app.buttons["settings.group.general"].firstMatch
        if isPad, groups.exists {
            // The list of groups is on the start side, the page beside it.
            assertOrder(groups.frame, language, rightToLeft: rightToLeft, "\(name) groups and page")
        }
        // Opened in the language it shows: no note to reopen.
        XCTAssertFalse(element(app, "settings.language.reopen").exists, "\(name): the reopen note shows without a change")
        // One page of a group: Appearance's theme row.
        // On a phone, and on an iPad at the largest size, Settings is a stack opened on General (batch 11d: bar
        // "General", Back "Settings"): the groups are one level up.
        let appearance = app.buttons["settings.group.appearance"].firstMatch
        if !isPad || !appearance.waitForExistence(timeout: 3) { PhoneLibrary.back(app) }
        XCTAssertTrue(appearance.waitForExistence(timeout: 10), "\(name): no Appearance group")
        appearance.tap()
        // At the largest size the theme's choices run on down the page, which scrolls.
        assertInside(app, "settings.theme", "\(name) Appearance", scrolls: true)
    }

    @MainActor
    func testSettingsAtTheLargestTextSize() {
        checkSettings(launch(Self.largest), "AX5 settings", rightToLeft: false)
    }

    @MainActor
    func testSettingsInArabicAreMirrored() {
        checkSettings(launch(language: "ar"), "Arabic settings", rightToLeft: true)
    }

    // MARK: Sync status

    @MainActor
    private func checkSync(_ app: XCUIApplication, _ name: String, rightToLeft: Bool) {
        if PhoneLibrary.usesTabletShell(app) {
            // The card is at the sidebar's foot, with Settings: scrolled to (batch 11, largest size: not shown).
            _ = sidebarRow(app, "settings.open")
            let card = assertInside(app, "sidebar.sync", name)
            let middle = window(app).midX
            if card != .zero {
                XCTAssertTrue(rightToLeft ? card.midX > middle : card.midX < middle, "\(name): the status is not in the sidebar's side")
            }
            element(app, "sidebar.sync").tap()
            // With sync on the card shows its details; with it off, as in a test's new library, it opens Settings ›
            // Sync and devices (SyncStatusViews; batch 11: "sync.details.state not shown", waited for in vain).
            // The Sync page by its first row, "Sync is off": Join is below the fold of a lazy list at the largest size,
            // so not in the tree (b11f iPad: "opened neither its details nor Sync settings").
            let state = element(app, "sync.details.state"), off = element(app, "sync.off")
            let opened = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN %@", ["sync.details.state", "sync.off"])).firstMatch
            // Once more when the first tap fell while the list still glided after its scroll.
            if !opened.waitForExistence(timeout: 5), element(app, "sidebar.sync").isHittable { element(app, "sidebar.sync").tap() }
            XCTAssertTrue(opened.waitForExistence(timeout: 10), "\(name): the card opened neither its details nor Sync settings")
            if state.exists {
                assertInside(app, "sync.details.state", "\(name) details")
                assertInside(app, "sync.details.addDevice", "\(name) details", minimum: 44)
            } else if off.exists {
                // The page scrolls: its first row starts inside the window, its sides too.
                assertInside(app, "sync.off", "\(name) Sync settings", scrolls: true)
            }
        } else {
            PhoneLibrary.showNotes(app)
            let row = element(app, "notes.sync")
            for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeUp() }
            assertInside(app, "notes.sync", name)
        }
    }

    @MainActor
    func testSyncStatusAtTheLargestTextSize() {
        checkSync(launch(Self.largest), "AX5 sync", rightToLeft: false)
    }

    @MainActor
    func testSyncStatusInArabicIsMirrored() {
        checkSync(launch(language: "ar"), "Arabic sync", rightToLeft: true)
    }

    // MARK: Import

    @MainActor
    private func checkImport(_ app: XCUIApplication, _ name: String, rightToLeft: Bool) throws {
        let open = app.buttons["library.import"].firstMatch
        guard open.waitForExistence(timeout: 10) else { throw XCTSkip("\(name): no Import button in this layout") }
        open.tap()
        let title = assertInside(app, "import.title", name)
        // Close is the sheet's cancellation item, at the start of its bar: left of the title in English, right of it
        // in Arabic (batch 11 had it that way in both). A bar item of the system's, sized by the bar, which can't grow
        // (design/accessibility.md), so no 44 pt check here.
        let close = assertInside(app, "import.close", name)
        assertOrder(close, title, rightToLeft: rightToLeft, "\(name) bar")
        // At the largest size the apps run on below the sheet's fold: scrolled to.
        let onenote = element(app, "import.app.onenote")
        for _ in 0..<6 where !(onenote.exists && onenote.isHittable && window(app).contains(onenote.frame)) {
            let list = app.scrollViews.containing(.any, identifier: "import.app.onenote").firstMatch
            (list.exists ? list : app).swipeUp(velocity: .slow)
        }
        assertInside(app, "import.app.onenote", name, minimum: 44)
    }

    @MainActor
    func testImportSheetAtTheLargestTextSize() throws {
        try checkImport(launch(Self.largest), "AX5 import", rightToLeft: false)
    }

    @MainActor
    func testImportSheetInArabicIsMirrored() throws {
        try checkImport(launch(language: "ar"), "Arabic import", rightToLeft: true)
    }

    // MARK: Tasks

    @MainActor
    private func checkTasks(_ app: XCUIApplication, _ name: String, rightToLeft: Bool) {
        openTasks(app)
        let search = assertInside(app, "tasks.search", name, minimum: 44, timeout: 15)
        let new = assertInside(app, "tasks.new", name, minimum: 44)
        // Search comes before New task in the header.
        assertOrder(search, new, rightToLeft: rightToLeft, "\(name) header")
    }

    @MainActor
    func testTasksListAtTheLargestTextSize() {
        checkTasks(launch(Self.largest), "AX5 tasks", rightToLeft: false)
    }

    @MainActor
    func testTasksListInArabicIsMirrored() {
        checkTasks(launch(language: "ar"), "Arabic tasks", rightToLeft: true)
    }

    // MARK: Search

    @MainActor
    private func checkSearch(_ app: XCUIApplication, _ name: String, rightToLeft: Bool) {
        // A word of the demo library's Pendulum note, the same in every language.
        openSearch(app, query: "pendulum")
        let result = assertInside(app, "search.result", name, timeout: 15)
        assertInside(app, "search.kind", name)
        let sidebar = element(app, "sidebar.search")
        if PhoneLibrary.usesTabletShell(app), sidebar.exists {
            assertOrder(sidebar.frame, result, rightToLeft: rightToLeft, "\(name) sidebar and results")
        }
    }

    /// The Pendulum note of `-demo.seed`: a new library has only the sample, without the word (batch 11: no results).
    @MainActor
    func testSearchResultsAtTheLargestTextSize() {
        checkSearch(launch(["-demo.seed"] + Self.largest), "AX5 search", rightToLeft: false)
    }

    @MainActor
    func testSearchResultsInArabicAreMirrored() {
        checkSearch(launch(["-demo.seed"], language: "ar"), "Arabic search", rightToLeft: true)
    }
}
