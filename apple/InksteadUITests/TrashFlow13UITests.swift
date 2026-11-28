// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 13, the trash: a note moved to the trash is listed there, Restore says where it went and names it, and the
/// toast's Undo puts it back in the trash (trash-row, toast, 10 s). With something in it the trash offers Empty trash.
final class TrashFlow13UITests: XCTestCase {
    private let noteKinds = ["library.notebook", "library.note", "library.file"]

    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testRestoreNamesTheNoteAndUndoPutsItBack() {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"] + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()

        // A note to the trash, from its item menu.
        LibraryTestSteps.showAllNotes(app)
        // A Markdown note when there is one: with -demo.seed the first tile can be a file whose label starts with
        // its type badge ("BASE, Lab notes.base, 323 bytes", E3).
        let markdown = app.buttons["library.note"].firstMatch
        let note = markdown.waitForExistence(timeout: 15)
            ? markdown : app.buttons.matching(NSPredicate(format: "identifier IN %@", noteKinds)).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 15), "no note in All notes")
        let name = Self.name(fromLabel: note.label)
        note.press(forDuration: 1.2)
        // By its identifier, or by its name where the menu's rows carry none (the closed Duo's cover, E6).
        let moveToTrash = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@",
                                                           "item.trash", "Move to trash")).firstMatch
        // On a short screen the menu can be taller than the room above its preview: Move to trash is below the
        // fold until the menu scrolls (E5). A swipe scrolls it; a press and drag would pick the row it ends on.
        let menuRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'item.' OR label IN %@",
                                                        ["Open", "Pin", "Move to…", "Rename", "Share…"]))
        XCTAssertTrue(moveToTrash.waitForExistence(timeout: 5) || menuRows.firstMatch.exists, "the item menu did not open")
        var tries = 0
        while !(moveToTrash.exists && moveToTrash.isHittable), tries < 6 {
            guard let visible = menuRows.allElementsBoundByIndex.last(where: { $0.exists && $0.isHittable }) else { break }
            visible.swipeUp(velocity: .slow)
            tries += 1
        }
        XCTAssertTrue(moveToTrash.exists && moveToTrash.isHittable, "no Move to trash in the item menu")
        moveToTrash.tap()

        // The trash lists it, and offers Empty trash.
        openTrash(app)
        let row = app.descendants(matching: .any).matching(identifier: "trash.item")
            .matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "\(name) is not in the trash")
        XCTAssertTrue(app.buttons["trash.empty"].firstMatch.exists, "no Empty trash with something in the trash")

        // Restore, from the row's menu: the toast names the note, and Undo puts it back.
        row.press(forDuration: 1.2)
        let restore = app.buttons["Restore"].firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 5), "no Restore in the row's menu")
        restore.tap()
        let toast = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Restored “\(name)”")).firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "the toast doesn't name the restored note")
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "\(name) stayed in the trash")
        let undo = app.buttons["toast.action"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 3), "no Undo in the toast")
        undo.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Undo didn't put \(name) back in the trash")
    }

    /// The item's name from its tile's label: the first part that isn't a type badge (BASE, PDF, TXT).
    static func name(fromLabel label: String) -> String {
        let parts = label.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        let isBadge = { (part: String) in part.count <= 5 && part.allSatisfy { $0.isUppercase && $0.isLetter } }
        return parts.first { !$0.isEmpty && !isBadge($0) } ?? parts.first ?? label
    }

    /// The Trash: the sidebar's row in the iPad layout, the Notes tab's row on an iPhone.
    @MainActor
    private func openTrash(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        if PhoneLibrary.usesTabletShell(app) {
            SidebarList.row(app, "sidebar.trash").tap()
            return
        }
        let search = app.buttons["notes.search"].firstMatch
        for _ in 0..<3 where !search.waitForExistence(timeout: 2) {
            PhoneLibrary.back(app, file: file, line: line)
        }
        let trash = app.buttons["notes.trash"].firstMatch
        let list = app.collectionViews.containing(NSPredicate(format: "identifier BEGINSWITH 'notes.'")).firstMatch
        for _ in 0..<6 where !(trash.exists && trash.isHittable) {
            guard list.exists else { break }
            list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
                .press(forDuration: 0.1, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
            _ = trash.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(trash.exists, "no Trash on the Notes tab", file: file, line: line)
        trash.tap()
    }
}
