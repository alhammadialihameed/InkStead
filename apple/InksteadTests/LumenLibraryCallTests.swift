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

    func testDatabaseBlocksKeepTheirQuerySourceAndTextPath() throws {
        let backend = try library()
        let entry = try backend.createNote(in: "", title: "Lab")
        let note = try backend.openNote(entry.path)
        try note.setText("```base\nviews: [{type: list, name: Books}]\n```\n\n```base\n[\n```")
        try note.save()
        let list = try LumenDatabaseList.read(backend)
        XCTAssertFalse(list.hasSkipped)
        XCTAssertEqual(list.sources.map(\.id), [entry.path + "#0", entry.path + "#1"])
        XCTAssertEqual(list.sources.map(\.views), [["Books"], []])
        XCTAssertEqual(list.sources.last?.path, entry.path)
    }

    func testDatabaseSkipSummary() {
        XCTAssertTrue(LumenDatabaseList(sources: [], locked: 1, unreadable: 0).hasSkipped)
        XCTAssertTrue(LumenDatabaseList(sources: [], locked: 0, unreadable: 1).hasSkipped)
        XCTAssertEqual(LumenDatabaseList.Source(id: "A#1.base", views: []).path, "A#1.base")
    }
}
#endif
