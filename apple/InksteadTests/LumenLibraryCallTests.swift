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
                                      deviceID: "d-library-tests")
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

    func testExactRemovalPreservesNestedTagsAndCountsChangedNotes() throws {
        let backend = try library()
        let entry = try backend.createNote(in: "", title: "Optics")
        let note = try backend.openNote(entry.path)
        try note.setText("#lab #lab/light #labels")
        try note.save()
        let preview = try LumenTagReport.scan(backend, tag: "lab", nested: false, preview: true)
        XCTAssertEqual(preview.pending, [entry.path])
        let applied = try LumenTagReport.scan(backend, tag: "lab", nested: false, preview: false)
        XCTAssertEqual(applied.changed, preview.pending)
        XCTAssertEqual(note.text().split(separator: " "), ["#lab/light", "#labels"])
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

    func testMentionCountsExcludeLockedSourcesAndRejectLockedFocus() throws {
        let backend = try library()
        let focus = try backend.createNote(in: "", title: "Optics")
        let linked = try backend.createNote(in: "", title: "Reading")
        let plain = try backend.createNote(in: "", title: "Journal")
        for (entry, text) in [(linked, "See [[Optics]]"), (plain, "Study Optics today")] {
            let note = try backend.openNote(entry.path)
            try note.setText(text)
            try note.save()
        }
        let visible = try LumenMentions.read(backend, path: focus.path)
        XCTAssertEqual(visible.linked.map(\.sourcePath), [linked.path])
        XCTAssertEqual(visible.unlinked.map(\.sourcePath), [plain.path])
        _ = try backend.setUpEncryption(password: UUID().uuidString, recoveryCode: false)
        let sealed = try backend.encrypt(linked.path)
        _ = try backend.encrypt(plain.path)
        try backend.lockEncryption()
        let filtered = try LumenMentions.read(backend, path: focus.path)
        XCTAssertTrue(filtered.linked.isEmpty)
        XCTAssertTrue(filtered.unlinked.isEmpty)
        XCTAssertThrowsError(try LumenMentions.read(backend, path: sealed.path))
    }

    func testProtectedGraphNodesDoNotContributeToLabelsOrLinkCounts() {
        func node(_ path: String, locked: Bool = false) -> NoteGraphNode {
            NoteGraphNode(path: path, title: path, kind: .note, depth: 1, encrypted: false,
                          locked: locked, links: 2, position: .zero)
        }
        let edge = NoteGraphEdge(from: 0, to: 1, both: false)
        let graph = NoteGraph(nodes: [node("A"), node("Private", locked: true), node("B")],
                              edges: [edge, NoteGraphEdge(from: 0, to: 2, both: false)], hidden: 1)
        let shown = graph.lumenVisibleGraph
        XCTAssertEqual(shown.nodes.map(\.title), ["A", "B"])
        XCTAssertEqual(shown.nodes.map(\.links), [1, 1])
        XCTAssertEqual(shown.edges, [edge])
        XCTAssertEqual(shown.hidden, 0)
    }

    func testDatabaseWarningDoesNotRevealLockedCounts() {
        XCTAssertNil(LumenDatabaseList(sources: [], locked: 7, unreadable: 0).warning)
        let warning = LumenDatabaseList(sources: [], locked: 0, unreadable: 1).warning
        XCTAssertNotNil(warning)
        XCTAssertEqual(LumenDatabaseList(sources: [], locked: 7, unreadable: 1).warning, warning)
    }

    func testDatabaseSkipSummary() {
        XCTAssertTrue(LumenDatabaseList(sources: [], locked: 1, unreadable: 0).hasSkipped)
        XCTAssertTrue(LumenDatabaseList(sources: [], locked: 0, unreadable: 1).hasSkipped)
        XCTAssertEqual(LumenDatabaseList.Source(id: "A#1.base", views: []).path, "A#1.base")
    }

    func testMissingDayKeepsAgendaUntilCreation() throws {
        let backend = try library()
        let knowledge = try XCTUnwrap(backend.knowledge)
        let date = "2026-03-01"
        try knowledge.calendarAdd("calendar.txt", date: date, text: "09:00 Seminar")
        let empty = try LumenDay.read(backend, date: date)
        XCTAssertEqual(empty.note, .missing)
        XCTAssertEqual(empty.events, 1)
        let event = try XCTUnwrap(empty.agenda.first)
        XCTAssertEqual(event.title, "09:00 Seminar")
        XCTAssertNil(LumenDay.separateTime(event))
        XCTAssertTrue(try knowledge.dailyNoteDates(month: "2026-03").isEmpty)
        let entry = try knowledge.dailyNote(date: date)
        let note = try backend.openNote(entry.path)
        try note.setText(String(repeating: "a", count: 170))
        try note.save()
        let filled = try LumenDay.read(backend, date: date)
        XCTAssertEqual(filled.note, .available(entry.path, String(repeating: "a", count: 160)))
    }

    func testLockTakesPrecedenceOverMissingOrCachedText() {
        XCTAssertEqual(LumenDay.Note(locked: true, path: nil, excerpt: ""), .locked)
        XCTAssertEqual(LumenDay.Note(locked: true, path: "day.md", excerpt: "old"), .locked)
    }

    func testReadingPositionRequiresSavedProgress() {
        XCTAssertNil(LumenReadingPosition(index: nil, total: nil, fraction: nil))
        XCTAssertNil(LumenReadingPosition(index: nil, total: nil, fraction: .nan))
        let pdf = LumenReadingPosition(index: 0, total: nil, fraction: 0.25)
        XCTAssertEqual(pdf?.page, 1)
        XCTAssertEqual(pdf?.fraction, 0.25)
        let epub = LumenReadingPosition(index: nil, total: nil, fraction: 0.75)
        XCTAssertNil(epub?.page)
        XCTAssertEqual(epub?.fraction, 0.75)
    }

    func testNotebookProgressTracksLivePage() throws {
        let backend = try library()
        let entry = try backend.createNotebook(in: "", title: "Optics")
        XCTAssertNil(try LumenReadingPosition.read(backend, path: entry.path))
        let book = try backend.openNotebook(id: XCTUnwrap(entry.notebookID))
        let page = try book.addPage(at: 1, template: "blank")
        backend.setPosition(path: entry.path, pageID: page.id)
        let position = try XCTUnwrap(LumenReadingPosition.read(backend, path: entry.path))
        XCTAssertEqual(position.page, 2)
        XCTAssertEqual(position.total, 2)
        try book.deletePage(id: page.id)
        XCTAssertNil(try LumenReadingPosition.read(backend, path: entry.path))
    }

    func testLockedLibraryHidesContentButKeepsCounts() throws {
        let backend = try library()
        let knowledge = try XCTUnwrap(backend.knowledge)
        let date = "2026-03-01"
        try knowledge.calendarAdd("calendar.txt", date: date, text: "09:00 Seminar")
        let entry = try knowledge.dailyNote(date: date)
        do {
            let note = try backend.openNote(entry.path)
            try note.setText("#lab\n```base\nviews: [{type: list, name: Books}]\n```")
            try note.save()
        }
        _ = try backend.setUpEncryption(password: UUID().uuidString, recoveryCode: false)
        let sealed = try backend.encrypt(entry.path)
        try backend.lockEncryption()
        let day = try LumenDay.read(backend, date: date)
        XCTAssertEqual(day.note, .locked)
        XCTAssertEqual(day.events, 1)
        XCTAssertEqual(day.agenda.count, 1)
        let databases = try LumenDatabaseList.read(backend)
        XCTAssertTrue(databases.sources.isEmpty)
        XCTAssertEqual(databases.locked, 1)
        let report = try LumenTagReport.scan(backend, tag: "lab", nested: false, preview: true)
        XCTAssertFalse(report.canRemove)
        XCTAssertEqual(report.locked, [sealed.path])

        let other = try backend.createNote(in: "", title: "Public")
        let editable = try backend.openNote(other.path)
        try editable.setText("#lab #lab/light")
        try editable.save()
        let preview = try LumenTagReport.scan(backend, tag: "lab", nested: false, preview: true)
        XCTAssertEqual(preview.pending, [other.path])
        XCTAssertEqual(preview.locked, [sealed.path])
        let applied = try LumenTagReport.scan(backend, tag: "lab", nested: false, preview: false)
        XCTAssertEqual(applied.changed, preview.pending)
        XCTAssertEqual(applied.locked, preview.locked)
        XCTAssertEqual(editable.text().trimmingCharacters(in: .whitespaces), "#lab/light")
    }
}
#endif
