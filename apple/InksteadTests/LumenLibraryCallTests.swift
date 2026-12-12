// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

#if canImport(InksteadCore)
final class LumenLibraryCallTests: XCTestCase {
    private func library() throws -> CoreLibraryBackend {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return try CoreLibraryBackend(path: root.appending(path: "notes").path(percentEncoded: false),
                                      appDataDir: root.appending(path: "private").path(percentEncoded: false),
                                      deviceID: "library-tests")
    }

    func testTagPreviewAndApply() throws {
        let backend = try library()
        let entry = try backend.createNote(in: "", title: "Optics")
        let note = try backend.openNote(entry.path)
        try note.setText("#lab/light #labels")
        try note.save()
        let exact = try LumenTagReport.scan(backend, tag: "lab", nested: false, preview: true)
        XCTAssertFalse(exact.canRemove)
        let nested = try LumenTagReport.scan(backend, tag: "lab", nested: true, preview: true)
        XCTAssertTrue(nested.canRemove)
        XCTAssertEqual(nested.matched, 1)
        XCTAssertEqual(nested.pending, [entry.path])
        XCTAssertEqual(note.text(), "#lab/light #labels")
        let applied = try LumenTagReport.scan(backend, tag: "lab", nested: true, preview: false)
        XCTAssertEqual(applied.changed, [entry.path])
        XCTAssertTrue(applied.locked.isEmpty && applied.failed.isEmpty)
        XCTAssertEqual(note.text(), "#labels")
    }
}
#endif
