// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

final class TagsAndSavedSearchesTests: XCTestCase {
    private var library: StubLibraryBackend!

    override func setUpWithError() throws {
        library = StubLibraryBackend()
    }

    private func addNote(_ title: String, in folder: String = "", text: String) throws -> LibraryEntry {
        let entry = try library.createNote(in: folder, title: title)
        let note = try library.openNote(entry.path)
        try note.setText(text)
        try note.save()
        return entry
    }

    // MARK: - Tag rename, merge, remove (StubLibraryBackend)

    func testRenameTagUpdatesInlineFrontMatterAndDescendants() throws {
        let a = try addNote("Cells", text: "---\ntags: [course, course/bio]\n---\nNotes on #course and #course/bio.")
        let b = try addNote("Other", text: "Unrelated #lab note.")

        let report = try library.renameTag("course", to: "study")
        XCTAssertEqual(report.changedNotes, 1)
        XCTAssertEqual(report.skippedLockedNotes, 0)

        let updatedA = try library.openNote(a.path).text()
        XCTAssertTrue(updatedA.contains("#study"))
        XCTAssertTrue(updatedA.contains("#study/bio"))
        XCTAssertFalse(updatedA.contains("#course"))
        XCTAssertTrue(updatedA.contains("tags: [study, study/bio]"))

        let unchangedB = try library.openNote(b.path).text()
        XCTAssertEqual(unchangedB, "Unrelated #lab note.")

        let tagNames = try library.tags().map(\.tag)
        XCTAssertEqual(tagNames, ["lab", "study", "study/bio"])
    }

    func testRenameTagRejectsInvalidTargetsAndOwnSubtree() throws {
        _ = try addNote("Cells", text: "#course")
        XCTAssertThrowsError(try library.renameTag("course", to: "   "))
        XCTAssertThrowsError(try library.renameTag("course", to: "bad tag"))
        XCTAssertThrowsError(try library.renameTag("course", to: "course/sub"))
        XCTAssertThrowsError(try library.renameTag("course", to: "a//b"))
    }

    func testMergeTagsDeduplicatesInlineAndFrontMatter() throws {
        let a = try addNote("Lab", text: "---\ntags: [old, target]\n---\nWork on #old and #target today.")
        let b = try addNote("Child", text: "Deep #old/part note.")

        let report = try library.mergeTags(from: "old", into: "target")
        XCTAssertEqual(report.changedNotes, 2)

        let textA = try library.openNote(a.path).text()
        XCTAssertFalse(textA.contains("#old"))
        XCTAssertEqual(textA.components(separatedBy: "#target").count - 1, 1)
        XCTAssertTrue(textA.contains("tags: [target]"))

        let textB = try library.openNote(b.path).text()
        XCTAssertTrue(textB.contains("#target/part"))
        XCTAssertFalse(textB.contains("#old/part"))
    }

    func testRemoveTagFromNoteRemovesOnlyExactTag() throws {
        let a = try addNote("Bio", text: "---\ntags: [bio, bio/cells]\n---\nRead #bio and #bio/cells.")
        let b = try addNote("Other", text: "Keep #bio here.")

        XCTAssertTrue(try library.removeTag("bio", fromNote: a.path))
        XCTAssertFalse(try library.removeTag("bio", fromNote: a.path))

        let textA = try library.openNote(a.path).text()
        XCTAssertFalse(StubMarkdown.tags(textA).contains("bio"))
        XCTAssertTrue(StubMarkdown.tags(textA).contains("bio/cells"))

        let textB = try library.openNote(b.path).text()
        XCTAssertTrue(StubMarkdown.tags(textB).contains("bio"))
    }

    func testMergeTargetsExcludeSourceAndDescendants() {
        let tags = [
            TagInfo(tag: "course", count: 3),
            TagInfo(tag: "course/bio", count: 2),
            TagInfo(tag: "course/physics", count: 1),
            TagInfo(tag: "lab", count: 4),
            TagInfo(tag: "archive", count: 1),
        ]
        let targets = TagActions.mergeTargets(for: "course", from: tags)
        XCTAssertEqual(targets.map(\.tag), ["archive", "lab"])
    }

    // MARK: - Saved searches (StubLibraryBackend & helpers)

    func testSavedSearchCreateListRenameAndDelete() throws {
        let first = try library.saveSearch(
            SavedSearchEntry(id: "", name: "Physics notes", query: "momentum", folder: "Courses", tag: "physics", kind: "note")
        )
        XCTAssertFalse(first.id.isEmpty)
        XCTAssertEqual(first.name, "Physics notes")

        let second = try library.saveSearch(
            SavedSearchEntry(id: "", name: "All PDFs", query: "exam", folder: nil, tag: nil, kind: "file")
        )
        let listed = try library.listSavedSearches()
        XCTAssertEqual(listed.map(\.name), ["All PDFs", "Physics notes"])

        var renamed = first
        renamed.name = "  Mechanics  "
        let updated = try library.saveSearch(renamed)
        XCTAssertEqual(updated.id, first.id)
        XCTAssertEqual(updated.name, "Mechanics")

        try library.deleteSavedSearch(id: second.id)
        XCTAssertEqual(try library.listSavedSearches().map(\.id), [first.id])
    }

    func testSavedSearchRejectsBlankName() {
        XCTAssertThrowsError(
            try library.saveSearch(SavedSearchEntry(id: "", name: "   ", query: "cells", folder: nil, tag: nil, kind: nil))
        )
    }

    func testSavedSearchQueryBuildingAndSummary() {
        let query = SavedSearchQuery.coreQuery(
            query: "mitosis",
            kind: .note,
            folder: "Term 1/Biology",
            tag: "#bio"
        )
        XCTAssertEqual(query, "mitosis folder:\"Term 1/Biology\" tag:bio kind:note")

        let entry = SavedSearchQuery.entry(
            name: "  Bio exam  ",
            query: "  mitosis ",
            kind: .note,
            folder: "Biology",
            tag: "#exam"
        )
        XCTAssertEqual(entry.name, "Bio exam")
        XCTAssertEqual(entry.query, "mitosis")
        XCTAssertEqual(entry.folder, "Biology")
        XCTAssertEqual(entry.tag, "exam")
        XCTAssertEqual(entry.kind, "note")
        XCTAssertEqual(SavedSearchQuery.kindFilter(for: entry.kind), .note)
        XCTAssertFalse(SavedSearchQuery.summary(for: entry).isEmpty)
    }

    // MARK: - LibraryStore integration

    @MainActor
    func testLibraryStoreTagAndSavedSearchActions() throws {
        let note = try addNote("Cells", text: "Study #bio and #exam.")
        let store = LibraryStore(backend: library)

        let renamed = store.renameTag("#bio", to: "biology")
        XCTAssertEqual(renamed?.changedNotes, 1)
        XCTAssertEqual(store.tags.map(\.tag), ["biology", "exam"])

        let merged = store.mergeTags(from: "exam", into: "biology")
        XCTAssertEqual(merged?.changedNotes, 1)
        XCTAssertEqual(store.tags.map(\.tag), ["biology"])

        XCTAssertTrue(store.removeTag("biology", fromNote: note.path))
        XCTAssertTrue(store.tags.isEmpty)

        // Blank name sets errorMessage and saves nothing.
        XCTAssertNil(store.saveSearch(SavedSearchEntry(id: "", name: "   ", query: "cells", folder: nil, tag: nil, kind: nil)))
        XCTAssertNotNil(store.errorMessage)
        store.errorMessage = nil

        let saved = try XCTUnwrap(
            store.saveSearch(SavedSearchEntry(id: "", name: "Cells", query: "cells", folder: nil, tag: nil, kind: "note"))
        )
        XCTAssertEqual(store.savedSearches, [saved])

        store.openSavedSearch(saved)
        XCTAssertEqual(store.searchRequest, saved)
        XCTAssertEqual(store.sectionRequest, .search)

        XCTAssertTrue(store.deleteSavedSearch(id: saved.id))
        XCTAssertTrue(store.savedSearches.isEmpty)
    }

    // MARK: - Real Rust core roundtrip

    func testCoreBridgeTagsAndSavedSearchesRoundtrip() throws {
        guard CoreBridge.isLinked else { return }
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-wave5b-\(UUID().uuidString)", isDirectory: true)
        let libraryDir = root.appendingPathComponent("library", isDirectory: true)
        let cache = root.appendingPathComponent("cache", isDirectory: true)
        try FileManager.default.createDirectory(at: libraryDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }

        let core = try CoreBridge.openLibrary(path: libraryDir.path(percentEncoded: false), cloudFolder: false)
        _ = try core.attachIndex(cacheDir: cache.path(percentEncoded: false))

        let entry = try core.createNote(in: "", title: "Cells")
        let note = try core.openNote(entry.path)
        try note.setText("---\ntags: [bio, exam]\n---\nNotes on #bio and #exam.")
        try note.save()

        let renameReport = try core.renameTag("bio", to: "biology")
        XCTAssertEqual(renameReport.changedNotes, 1)
        XCTAssertEqual(renameReport.skippedLockedNotes, 0)

        let mergeReport = try core.mergeTags(from: "exam", into: "biology")
        XCTAssertEqual(mergeReport.changedNotes, 1)

        XCTAssertTrue(try core.removeTag("biology", fromNote: entry.path))
        XCTAssertFalse(try core.removeTag("biology", fromNote: entry.path))

        let saved = try core.saveSearch(
            SavedSearchEntry(id: "", name: "Biology", query: "cells", folder: nil, tag: "biology", kind: "note")
        )
        XCTAssertFalse(saved.id.isEmpty)
        XCTAssertEqual(try core.listSavedSearches(), [saved])

        try core.deleteSavedSearch(id: saved.id)
        XCTAssertTrue(try core.listSavedSearches().isEmpty)
    }
}
