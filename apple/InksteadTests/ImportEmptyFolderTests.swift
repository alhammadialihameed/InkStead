// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 1, import-error: an import that brings nothing over leaves no empty "Imported from X" folder in the library
/// (`ImportRun.discardIfEmpty`). It goes to the Trash, never away for good, and a folder anything came into stays.
@MainActor
final class ImportEmptyFolderTests: XCTestCase {
    func testAnEmptyImportFolderGoesToTheTrash() throws {
        let library = StubLibraryBackend()
        let folder = try library.createFolder(in: "", name: "Imported from Goodnotes")
        let trashBefore = try library.listTrash().count

        XCTAssertTrue(ImportRun.discardIfEmpty(folder.path, backend: library))
        XCTAssertFalse(try library.listFolder("", sort: SortSpec()).contains { $0.path == folder.path },
                       "the empty import folder is still in the library")
        XCTAssertEqual(try library.listTrash().count, trashBefore + 1, "the folder was not kept in the Trash")
    }

    func testAnImportFolderWithSomethingInItStays() throws {
        let library = StubLibraryBackend()
        let folder = try library.createFolder(in: "", name: "Imported from Goodnotes")
        _ = try library.createNote(in: folder.path, title: "Physics lab")

        XCTAssertFalse(ImportRun.discardIfEmpty(folder.path, backend: library))
        XCTAssertTrue(try library.listFolder("", sort: SortSpec()).contains { $0.path == folder.path })
    }

    /// The run ended with the folder empty, then the person (or a sync) put something in before it was taken out:
    /// the folder is read again right then, and it stays with what is in it.
    func testSomethingThatArrivedAfterTheImportEndedKeepsTheFolder() throws {
        let library = StubLibraryBackend()
        let folder = try library.createFolder(in: "", name: "Imported from Goodnotes")
        XCTAssertTrue(try library.listFolder(folder.path, sort: SortSpec()).isEmpty, "the run ended with it empty")
        _ = try library.createNote(in: folder.path, title: "Written meanwhile")

        XCTAssertFalse(ImportRun.discardIfEmpty(folder.path, backend: library))
        XCTAssertEqual(try library.listFolder(folder.path, sort: SortSpec()).map(\.name).count, 1, "what came in meanwhile is gone")
    }

    func testTheLibraryRootIsNeverDiscarded() {
        XCTAssertFalse(ImportRun.discardIfEmpty("", backend: StubLibraryBackend()))
    }
}
