// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Version history (ORG-12) through the stub, and the timeline's grouping.
final class VersionHistoryTests: XCTestCase {
    private var library: StubLibraryBackend!

    override func setUpWithError() throws {
        library = StubLibraryBackend()
    }

    private func history() throws -> HistoryBackend {
        try XCTUnwrap(library.history)
    }

    func testFirstVersionCheckpointAndRestore() throws {
        let entry = try library.createNote(in: "", title: "Essay")
        let note = try library.openNote(entry.path)
        try note.setText("one two")
        let first = try history().noteVersions(entry.path)
        XCTAssertEqual(first.map(\.reason), [.first])

        try note.setText("one three four")
        XCTAssertTrue(try history().checkpointNote(entry.path))
        XCTAssertFalse(try history().checkpointNote(entry.path))
        let versions = try history().noteVersions(entry.path)
        XCTAssertEqual(versions.map(\.reason), [.edited, .first])

        let changes = try history().versionChanges(entry.path, version: versions[0].id)
        XCTAssertEqual(changes.filter { $0.kind == .removed }.map(\.text).joined(), "two")
        XCTAssertEqual(changes.filter { $0.kind == .added }.map(\.text).joined(), "three four")

        try history().restoreVersion(entry.path, version: versions[1].id)
        XCTAssertEqual(note.text(), "one two")
        let after = try history().noteVersions(entry.path)
        XCTAssertEqual(after.first?.reason, .restored)
        XCTAssertEqual(after.first?.restoredFromMs, versions[1].timeMs)
    }

    func testNames() throws {
        let entry = try library.createNote(in: "", title: "Essay")
        let version = try XCTUnwrap(history().noteVersions(entry.path).first)
        try history().nameVersion(entry.path, version: version.id, name: "  Before the exam ")
        XCTAssertEqual(try history().noteVersions(entry.path).first?.name, "Before the exam")
        try history().nameVersion(entry.path, version: version.id, name: "")
        XCTAssertNil(try history().noteVersions(entry.path).first?.name)
        XCTAssertThrowsError(try history().nameVersion(entry.path, version: "v-none", name: "x"))
    }

    func testGroupsByDayNewestFirst() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let day: Int64 = 86_400_000
        let noon: Int64 = 1_761_912_000_000 // 31 Oct 2025, 13:00 in Amsterdam
        func version(_ id: String, _ ms: Int64) -> NoteVersionInfo {
            NoteVersionInfo(id: id, timeMs: ms, deviceName: "", thisDevice: true, reason: .edited, name: nil, restoredFromMs: nil, length: 0)
        }
        let days = VersionDay.group(
            [version("a", noon - day), version("b", noon), version("c", noon + 60_000), version("d", noon - 3 * day)],
            calendar: calendar
        )
        XCTAssertEqual(days.map { $0.versions.map(\.id) }, [["c", "b"], ["a"], ["d"]])
    }

    func testStubWordDiffKeepsSpaces() {
        let spans = StubHistoryDiff.words(from: "a b c", to: "a x c")
        XCTAssertEqual(spans.map(\.text).joined(), "a bx c")
        XCTAssertEqual(spans.filter { $0.kind == .removed }.map(\.text), ["b"])
        XCTAssertEqual(spans.filter { $0.kind == .added }.map(\.text), ["x"])
    }

    func testCopyNoteVersionCreatesSeparateCopyAndPreservesOriginal() throws {
        let entry = try library.createNote(in: "", title: "Draft")
        let note = try library.openNote(entry.path)
        try note.setText("First draft")
        _ = try history().noteVersions(entry.path)
        try note.setText("Second draft")
        XCTAssertTrue(try history().checkpointNote(entry.path))

        let versions = try history().noteVersions(entry.path)
        let oldest = try XCTUnwrap(versions.last)
        let source = try XCTUnwrap(NoteVersionSource(library: library, path: entry.path))
        XCTAssertTrue(source.canCopy)

        let copy = try source.copy(oldest)
        XCTAssertNotEqual(copy.path, entry.path)
        XCTAssertEqual(copy.kind, .note)
        XCTAssertEqual(try library.openNote(copy.path).text(), "First draft")
        XCTAssertEqual(try library.openNote(entry.path).text(), "Second draft")
    }

    func testCopyNotebookVersionThroughStub() throws {
        let book = try library.createNotebook(in: "", title: "Sketches")
        let copy = try history().copyNotebookVersion(book.path, pageID: "p-1", version: "v-1")
        XCTAssertNotEqual(copy.path, book.path)
        XCTAssertEqual(copy.kind, .notebook)
    }

    #if canImport(InksteadCore)
    func testCoreCopyNoteAndNotebookVersion() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let core = try CoreBridge.openLibrary(path: dir.path(percentEncoded: false))
        let coreHistory = try XCTUnwrap(core.history)

        // Note copy
        let noteEntry = try core.createNote(in: "", title: "Plan")
        let note = try core.openNote(noteEntry.path)
        let originalText = note.text()
        try note.setText("# Plan\n\nUpdated text\n")
        XCTAssertTrue(try coreHistory.checkpointNote(noteEntry.path))
        let noteVersions = try coreHistory.noteVersions(noteEntry.path)
        let oldestNoteVersion = try XCTUnwrap(noteVersions.last)

        let noteSource = try XCTUnwrap(NoteVersionSource(library: core, path: noteEntry.path))
        XCTAssertTrue(noteSource.canCopy)
        let copiedNote = try noteSource.copy(oldestNoteVersion)
        XCTAssertEqual(copiedNote.path, "Plan (2).md")
        XCTAssertEqual(try core.openNote(copiedNote.path).text(), originalText)
        XCTAssertEqual(try core.openNote(noteEntry.path).text(), "# Plan\n\nUpdated text\n")

        // Notebook copy
        let bookEntry = try core.createNotebook(in: "", title: "Physics")
        let bookID = try XCTUnwrap(bookEntry.notebookID)
        let notebook = try core.openNotebook(id: bookID)
        let pageID = try XCTUnwrap(notebook.pages().first?.id)
        let page = try notebook.openPage(id: pageID)
        let points = (0..<12).map { i in
            InkSample(x: Float(10 + i), y: 50, pressure: 0.5, altitude: 1.0, azimuth: 0, tMs: UInt32(i * 8))
        }
        let style = InkStyle(tool: .fountain, color: "#1A1A1A", width: 1.5)
        _ = try page.addStroke(style: style, points: points)
        try page.save()
        _ = try page.addStroke(style: style, points: points)
        try page.save()
        XCTAssertTrue(try XCTUnwrap(notebook.history?.checkpointPages()))

        let pageVersions = try XCTUnwrap(notebook.history?.pageVersions())
        let oldestPageVersion = try XCTUnwrap(pageVersions.last)
        let notebookSource = try XCTUnwrap(NotebookVersionSource(notebook: notebook, library: core, path: bookEntry.path))
        XCTAssertTrue(notebookSource.canCopy)

        let copiedBook = try notebookSource.copy(oldestPageVersion)
        XCTAssertEqual(copiedBook.path, "Physics (2).ink")
        let copiedNotebook = try core.openNotebook(id: try XCTUnwrap(copiedBook.notebookID))
        let copiedPage = try copiedNotebook.openPage(id: try XCTUnwrap(copiedNotebook.pages().first?.id))
        XCTAssertEqual(try copiedPage.strokes().count, 1)
        XCTAssertEqual(try page.strokes().count, 2)
    }
    #endif
}
