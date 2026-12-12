// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 1's library home after Ali's decisions of 2026-11-26, on an iPad and an iPhone: All notes lists every note
/// across the folders and no folder (4), New has Notebook, Note, Whiteboard, Recording, Folder and More with Scan
/// document and Import… (3), and an item's menu ends with Move to trash.
final class LibraryAllNotesUITests: XCTestCase {
    private let noteKinds = ["library.notebook", "library.note", "library.file"]

    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func launch() -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"] + UITestLaunch.fresh()
        app.launchArguments += ["-lumen.fresh"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        return app
    }

    @MainActor
    private func firstNote(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier IN %@", noteKinds)).firstMatch
    }

    /// A note inside a folder shows in All notes, and All notes has no folder tiles.
    @MainActor
    func testAllNotesListsTheNotesInsideFolders() {
        let app = launch()
        LibraryTestSteps.openFolder(app, startingWith: "School")
        // The first note in School, or in its first subfolder.
        var note = firstNote(in: app)
        if !note.waitForExistence(timeout: 5) {
            let sub = app.buttons["library.folder"].firstMatch
            XCTAssertTrue(sub.waitForExistence(timeout: 5), "School has neither notes nor folders")
            sub.tap()
            note = firstNote(in: app)
        }
        XCTAssertTrue(note.waitForExistence(timeout: 5), "no note in School")
        let name = String(note.label.prefix(while: { $0 != "," }))
        XCTAssertFalse(name.isEmpty, "the note has no name: \(note.label)")

        LibraryTestSteps.showAllNotes(app)
        let same = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label BEGINSWITH %@", noteKinds, name)).firstMatch
        for _ in 0..<6 where !same.waitForExistence(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(same.exists, "\(name), in a folder, is not in All notes")
        XCTAssertFalse(app.buttons["library.folder"].firstMatch.exists, "All notes shows a folder tile")
        XCTAssertFalse(app.buttons["pinned.item"].firstMatch.exists, "All notes has a separate Pinned section")
    }

    /// New: the five kinds in the design's order, then More with Scan document and Import… first.
    @MainActor
    func testNewHasTheFiveKindsAndMore() {
        let app = launch()
        LibraryTestSteps.showAllNotes(app)
        let new = app.buttons["library.new"].firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 15), "no New")
        new.tap()
        let ids = ["new.notebook", "new.note", "new.whiteboard", "new.recording", "new.folder", "new.more"]
        var last = -CGFloat.infinity
        for id in ids {
            let item = app.buttons[id].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "\(id) not in New")
            XCTAssertGreaterThan(item.frame.minY, last, "\(id) is out of order")
            last = item.frame.minY
        }
        XCTAssertFalse(app.buttons["new.scan"].firstMatch.exists, "Scan document is not under More")
        app.buttons["new.more"].firstMatch.tap()
        let scan = app.buttons["new.scan"].firstMatch
        XCTAssertTrue(scan.waitForExistence(timeout: 5), "no Scan document under More")
        let importItem = app.buttons["new.import"].firstMatch
        XCTAssertTrue(importItem.exists, "no Import… under More")
        XCTAssertLessThan(scan.frame.minY, importItem.frame.minY, "Scan document is not before Import…")
    }

    /// The item menu ends with Move to trash, which moves the item to the Trash.
    @MainActor
    func testTheItemMenuEndsWithMoveToTrash() {
        let app = launch()
        LibraryTestSteps.showAllNotes(app)
        let note = firstNote(in: app)
        XCTAssertTrue(note.waitForExistence(timeout: 15), "no note in All notes")
        let name = String(note.label.prefix(while: { $0 != "," }))
        note.press(forDuration: 1.2)
        let trash = app.buttons["item.trash"].firstMatch
        XCTAssertTrue(trash.waitForExistence(timeout: 5), "no Move to trash in the item menu")
        XCTAssertEqual(trash.label, "Move to trash")
        trash.tap()
        let gone = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label BEGINSWITH %@", noteKinds, name)).firstMatch
        XCTAssertTrue(gone.waitForNonExistence(timeout: 5), "\(name) stayed in All notes")
    }
}
