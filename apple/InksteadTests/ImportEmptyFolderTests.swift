// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 1, import-error: an import that brings nothing over leaves no empty "Imported from X" folder behind
/// (`ImportRun.discardIfEmpty`), and a folder something came into stays.
@MainActor
final class ImportEmptyFolderTests: XCTestCase {
    func testAnEmptyImportFolderGoesAndLeavesNothingInTheTrash() throws {
        let library = StubLibraryBackend()
        let folder = try library.createFolder(in: "", name: "Imported from Goodnotes")
        let trashBefore = try library.listTrash().count

        XCTAssertTrue(ImportRun.discardIfEmpty(folder.path, backend: library))
        XCTAssertFalse(try library.listFolder("", sort: SortSpec()).contains { $0.path == folder.path },
                       "the empty import folder is still in the library")
        XCTAssertEqual(try library.listTrash().count, trashBefore, "the empty folder was left in the trash")
    }

    func testAnImportFolderWithSomethingInItStays() throws {
        let library = StubLibraryBackend()
        let folder = try library.createFolder(in: "", name: "Imported from Goodnotes")
        _ = try library.createNote(in: folder.path, title: "Physics lab")

        XCTAssertFalse(ImportRun.discardIfEmpty(folder.path, backend: library))
        XCTAssertTrue(try library.listFolder("", sort: SortSpec()).contains { $0.path == folder.path })
    }

    func testTheLibraryRootIsNeverDiscarded() {
        XCTAssertFalse(ImportRun.discardIfEmpty("", backend: StubLibraryBackend()))
    }
}
