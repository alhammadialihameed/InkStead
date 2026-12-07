// SPDX-License-Identifier: GPL-3.0-or-later

import UniformTypeIdentifiers
import XCTest
@testable import Inkstead

@MainActor
final class LibraryFlow18Tests: XCTestCase {
    func testClearingRecentHidesExistingHistoryUntilAnItemIsOpenedAgain() throws {
        let suite = "recent-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let library = StubLibraryBackend()
        let old = try library.createNote(in: "", title: "Older")
        let current = try library.createNote(in: "", title: "Current")
        try library.markOpened(old.path)
        try library.markOpened(current.path)
        RecentActivity.touch(current.path, at: Date(timeIntervalSince1970: 10), defaults: defaults)
        let entries = try library.recent(limit: 50)

        XCTAssertEqual(RecentActivity.visible(entries, defaults: defaults).map(\.path), [current.path, old.path])
        RecentActivity.clear(at: Date(timeIntervalSince1970: 20), defaults: defaults)
        let reloaded = try XCTUnwrap(UserDefaults(suiteName: suite))
        XCTAssertTrue(RecentActivity.visible(try library.recent(limit: 50), defaults: reloaded).isEmpty)
        XCTAssertEqual(Set(try library.listFolder("", sort: SortSpec()).map(\.path)), Set([old.path, current.path]))

        RecentActivity.touch(old.path, at: Date(timeIntervalSince1970: 21), defaults: reloaded)
        XCTAssertEqual(RecentActivity.visible(entries, defaults: reloaded).map(\.path), [old.path])
    }

    func testMovingItemsIntoAnEmptyFolderPreservesTheirContentsAndSupportsUndo() throws {
        let library = StubLibraryBackend()
        let source = try library.createFolder(in: "", name: "Source")
        let target = try library.createFolder(in: "", name: "Target")
        let note = try library.createNote(in: source.path, title: "Note")
        let book = try library.createNotebook(in: "", title: "Book")
        try library.openNote(note.path).setText("Original text")
        let store = LibraryStore(backend: library)

        store.move([note, book], to: target.path)

        let paths = try library.listFolder(target.path, sort: SortSpec()).map(\.path)
        XCTAssertEqual(Set(paths), ["Target/Note.md", "Target/Book.ink"])
        XCTAssertEqual(Set(store.lastMoves.map(\.to)), Set(paths))
        XCTAssertThrowsError(try library.item(note.path))
        XCTAssertEqual(try library.openNote("Target/Note.md").text(), "Original text")
        try XCTUnwrap(store.toast?.action)()
        XCTAssertTrue(try library.listFolder(target.path, sort: SortSpec()).isEmpty)
        XCTAssertEqual(try library.item(note.path).path, note.path)
        XCTAssertEqual(try library.item(book.path).path, book.path)
    }

    func testPDFShortcutAcceptsOnlyPDFsAndUsesPlainFileImport() throws {
        let picker = ImportFileChoice.pdfOnly
        for app in [ImportApp.notability, .noteful, .starnote, .onenote] {
            XCTAssertEqual(picker.contentTypes(for: app), [.pdf])
            XCTAssertTrue(picker.allowsMultiple(for: app))
        }
        let app = try XCTUnwrap(picker.directImporter)
        XCTAssertEqual(app.importer, .files)
        XCTAssertFalse(app.makesFolder)
        XCTAssertNil(ImportFileChoice.export.directImporter)
        XCTAssertEqual(ImportFileChoice.export.contentTypes(for: .notability), ImportApp.notability.contentTypes)
    }
}
