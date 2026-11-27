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
            for _ in 0..<3 where !row.waitForExistence(timeout: 3) { app.swipeUp() }
            return row
        }
        // On an iPad the sidebar shows beside the content in landscape; in portrait it is hidden until shown. (The
        // open Duo shows it beside the content either way.)
        if UIDevice.current.userInterfaceIdiom == .pad, XCUIDevice.shared.orientation != .landscapeLeft {
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        let row = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "sidebar.folder", name)).firstMatch
        // The system sidebar list makes only the rows on screen: scroll the list itself until the row is there.
        let list = app.collectionViews.containing(NSPredicate(format: "identifier BEGINSWITH 'sidebar.'")).firstMatch
        for _ in 0..<6 where !(row.waitForExistence(timeout: 2) && row.isHittable) {
            guard list.exists else { break }
            let frame = list.frame
            let visibleMinX = max(frame.minX, 0)
            let dx = (visibleMinX + min(frame.maxX - visibleMinX, 200) / 2 - frame.minX) / max(frame.width, 1)
            list.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.75))
                .press(forDuration: 0.1, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.3)))
        }
        return row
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
            // Chosen again, the place goes back to its top (TabletRootView), so this also leaves a folder.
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
        app.buttons["library.new"].firstMatch.tap()
        if underMore.contains(id) {
            let more = app.buttons["new.more"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 5), "no More in New", file: file, line: line)
            more.tap()
        }
        let item = app.buttons[id].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "\(id) not in New", file: file, line: line)
        return item
    }
}
