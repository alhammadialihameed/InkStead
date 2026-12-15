// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The stub's library, trash, search and links follow the core's contract,
/// so the app behaves the same without the Rust core.
final class StubLibraryTests: XCTestCase {
    private var library: StubLibraryBackend!

    override func setUpWithError() throws {
        library = StubLibraryBackend()
    }

    private func note(_ title: String, in folder: String = "", text: String) throws -> LibraryEntry {
        let entry = try library.createNote(in: folder, title: title)
        let note = try library.openNote(entry.path)
        try note.setText(text)
        try note.save()
        return entry
    }

    private func temporaryFile(_ name: String) throws -> String {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        return url.path
    }

    // MARK: Tree

    func testAllNotesCountMatchesTheListAcrossFolderChanges() throws {
        let folder = try library.createFolder(in: "", name: "Courses")
        let nested = try library.createFolder(in: folder.path, name: "Labs")
        _ = try library.createNote(in: "", title: "Plan")
        _ = try library.createNotebook(in: nested.path, title: "Sketches")
        XCTAssertEqual(AllNotes.count(library), 2)
        _ = try library.createNote(in: folder.path, title: "Cells")
        XCTAssertEqual(AllNotes.count(library), AllNotes.list(library, sort: SortSpec()).notes.count)
    }

    func testCreateListAndNames() throws {
        let folder = try library.createFolder(in: "", name: "Courses")
        let cells = try library.createNote(in: folder.path, title: "Cells")
        let book = try library.createNotebook(in: folder.path, title: "Lab")

        XCTAssertEqual(cells.path, "Courses/Cells.md")
        XCTAssertEqual(cells.name, "Cells")
        XCTAssertEqual(cells.kind, .note)
        XCTAssertEqual(book.path, "Courses/Lab.ink")
        XCTAssertNotNil(book.notebookItem)

        let listed = try library.listFolder("Courses", sort: SortSpec())
        XCTAssertEqual(listed.map(\.name), ["Cells", "Lab"])
        XCTAssertEqual(try library.item("Courses").childCount, 2)
    }

    func testDuplicateNamesGetANumber() throws {
        _ = try library.createNote(in: "", title: "Plan")
        let second = try library.createNote(in: "", title: "Plan")
        XCTAssertEqual(second.path, "Plan (2).md")
    }

    func testInvalidNamesAreRefused() {
        XCTAssertThrowsError(try library.createFolder(in: "", name: "a/b"))
        XCTAssertThrowsError(try library.createFolder(in: "", name: "   "))
        XCTAssertThrowsError(try library.createNote(in: "Missing", title: "Note"))
    }

    func testNaturalSortWithFoldersFirst() throws {
        for title in ["Note 10", "note 2", "Note 1"] { _ = try library.createNote(in: "", title: title) }
        _ = try library.createFolder(in: "", name: "Zebra")

        let names = try library.listFolder("", sort: SortSpec()).map(\.name)
        XCTAssertEqual(names, ["Zebra", "Note 1", "note 2", "Note 10"])

        let mixed = try library.listFolder("", sort: SortSpec(key: .name, ascending: false, foldersFirst: false)).map(\.name)
        XCTAssertEqual(mixed, ["Zebra", "Note 10", "note 2", "Note 1"])
    }

    func testMoveAndMoveIntoItself() throws {
        let a = try library.createFolder(in: "", name: "A")
        let b = try library.createFolder(in: "A", name: "B")
        let n = try library.createNote(in: "", title: "Loose")

        let moved = try library.move(n.path, to: b.path)
        XCTAssertEqual(moved.path, "A/B/Loose.md")
        XCTAssertThrowsError(try library.move(a.path, to: b.path))
        XCTAssertThrowsError(try library.move(a.path, to: a.path))
    }

    func testRenameKeepsExtensionAndUpdatesLinks() throws {
        _ = try note("Cells", text: "# Cells\n")
        let other = try note("Index", text: "See [[Cells]], [[Cells#Membrane|the membrane]] and ![[Cells]].")

        let renamed = try library.rename("Cells.md", to: "Cell biology")
        XCTAssertEqual(renamed.path, "Cell biology.md")
        XCTAssertEqual(renamed.name, "Cell biology")

        let file = try library.importFile(at: try temporaryFile("photo.png"), into: "")
        XCTAssertEqual(try library.rename(file.path, to: "Diagram").path, "Diagram.png")

        let text = try library.openNote(other.path).text()
        XCTAssertEqual(text, "See [[Cell biology]], [[Cell biology#Membrane|the membrane]] and ![[Cell biology]].")
    }

    // MARK: Trash

    func testTrashRestoreAndPurge() throws {
        let folder = try library.createFolder(in: "", name: "Old")
        _ = try library.createNote(in: "Old", title: "Inside")

        let item = try library.trash(folder.path)
        XCTAssertEqual(item.kind, .folder)
        XCTAssertEqual(item.daysLeft, 30)
        XCTAssertThrowsError(try library.item("Old/Inside.md"))
        XCTAssertEqual(try library.listTrash().count, 1)

        let restored = try library.restoreTrash(id: item.id)
        XCTAssertEqual(restored.path, "Old")
        XCTAssertNoThrow(try library.item("Old/Inside.md"))
        XCTAssertTrue(try library.listTrash().isEmpty)

        let again = try library.trash("Old/Inside.md")
        library.backdateTrash(id: again.id, days: 31)
        XCTAssertEqual(try library.listTrash().first?.daysLeft, 0)
        XCTAssertEqual(try library.purgeTrash(retentionDays: 30), 1)
        XCTAssertTrue(try library.listTrash().isEmpty)
    }

    func testRestoreGoesToTheRootWhenTheFolderIsGone() throws {
        _ = try library.createFolder(in: "", name: "Gone")
        let note = try library.createNote(in: "Gone", title: "Kept")
        let item = try library.trash(note.path)
        let folderItem = try library.trash("Gone")
        try library.deleteTrash(id: folderItem.id)

        let restored = try library.restoreTrash(id: item.id)
        XCTAssertEqual(restored.path, "Kept.md")
    }

    // MARK: Search

    func testSearchSyntax() throws {
        _ = try library.createFolder(in: "", name: "Bio")
        _ = try note("Cells", in: "Bio", text: "The cell membrane is thin.\n#course/biology")
        _ = try note("Plants", in: "Bio", text: "Plant cells have walls.\n#course/botany")
        _ = try note("Physics", text: "Waves and the membrane of a drum.")

        XCTAssertEqual(Set(try library.search("membrane", limit: 50).map(\.title)), ["Cells", "Physics"])
        XCTAssertEqual(try library.search("membrane -drum", limit: 50).map(\.title), ["Cells"])
        XCTAssertEqual(try library.search("\"cell membrane\"", limit: 50).map(\.title), ["Cells"])
        XCTAssertEqual(Set(try library.search("walls OR drum", limit: 50).map(\.title)), ["Plants", "Physics"])
        XCTAssertEqual(Set(try library.search("tag:#course", limit: 50).map(\.title)), ["Cells", "Plants"])
        XCTAssertEqual(try library.search("tag:#course/botany", limit: 50).map(\.title), ["Plants"])
        XCTAssertEqual(Set(try library.search("path:Bio cell*", limit: 50).map(\.title)), ["Cells", "Plants"])
        XCTAssertEqual(try library.search("title:phys", limit: 50).map(\.title), ["Physics"])
        XCTAssertTrue(try library.search("kind:notebook membrane", limit: 50).isEmpty)
    }

    func testSnippetMarksTheMatch() throws {
        _ = try note("Cells", text: "Intro\nThe membrane is thin.")
        let hit = try XCTUnwrap(try library.search("membrane", limit: 5).first)
        XCTAssertEqual(hit.line, 1)
        XCTAssertEqual(SnippetText.plain(hit.snippet), "The membrane is thin.")
        XCTAssertEqual(SnippetText.parts(hit.snippet).filter(\.isMatch).map(\.text), ["membrane"])
    }

    func testQuickSwitchAndRecents() throws {
        _ = try library.createNote(in: "", title: "Cell biology")
        _ = try library.createNote(in: "", title: "Chemistry")
        XCTAssertEqual(try library.quickSwitch("cellb", limit: 10).first?.name, "Cell biology")
        XCTAssertTrue(try library.quickSwitch("", limit: 10).isEmpty)

        try library.markOpened("Chemistry.md")
        try library.markOpened("Cell biology.md")
        XCTAssertEqual(try library.recent(limit: 10).map(\.name), ["Cell biology", "Chemistry"])
        XCTAssertEqual(try library.quickSwitch("", limit: 10).map(\.name), ["Cell biology", "Chemistry"])
    }

    func testRestoredNoteKeepsItsRecentEntry() throws {
        _ = try library.createNote(in: "", title: "Cell biology")
        _ = try library.createNote(in: "", title: "Chemistry")
        try library.markOpened("Chemistry.md")
        try library.markOpened("Cell biology.md")

        let trashed = try library.trash("Cell biology.md")
        XCTAssertEqual(try library.recent(limit: 10).map(\.name), ["Chemistry"])
        _ = try library.restoreTrash(id: trashed.id)
        XCTAssertEqual(try library.recent(limit: 10).map(\.name), ["Cell biology", "Chemistry"])
    }

    // MARK: Links and tags

    func testResolveBacklinksAndUnlinkedMentions() throws {
        _ = try library.createFolder(in: "", name: "A")
        _ = try note("Target", in: "A", text: "# Target")
        _ = try note("Linker", text: "Intro\nSee [[Target]] here.")
        _ = try note("Mentioner", text: "The target is near.")

        XCTAssertEqual(try library.resolveLink("Target", from: "Linker.md"), "A/Target.md")
        XCTAssertEqual(try library.resolveLink("A/Target", from: "Linker.md"), "A/Target.md")
        XCTAssertNil(try library.resolveLink("Nowhere", from: "Linker.md"))

        let back = try library.backlinks("A/Target.md")
        XCTAssertEqual(back.map(\.sourcePath), ["Linker.md"])
        XCTAssertEqual(back.first?.line, 1)
        XCTAssertEqual(back.first?.context, "See [[Target]] here.")

        let unlinked = try library.unlinkedMentions("A/Target.md")
        XCTAssertEqual(unlinked.map(\.sourcePath), ["Mentioner.md"])
    }

    func testNestedTags() throws {
        _ = try note("One", text: "---\ntags: [course/biology]\n---\nText")
        _ = try note("Two", text: "Body #course/physics and #todo")

        let tags = Dictionary(uniqueKeysWithValues: try library.tags().map { ($0.tag, $0.count) })
        XCTAssertEqual(tags["course/biology"], 1)
        XCTAssertEqual(tags["course/physics"], 1)
        XCTAssertEqual(tags["todo"], 1)
        XCTAssertEqual(Set(try library.items(withTag: "course").map(\.name)), ["One", "Two"])
        XCTAssertEqual(try library.items(withTag: "#todo").map(\.name), ["Two"])
    }

    func testNoteUndoRedo() throws {
        let entry = try library.createNote(in: "", title: "Draft")
        let note = try library.openNote(entry.path)
        XCTAssertEqual(note.text(), "# Draft\n", "a new note starts with its title")
        try note.setText("")
        try note.replace(start: 0, length: 0, with: "Hello")
        try note.replace(start: 5, length: 0, with: " world")
        XCTAssertEqual(note.text(), "Hello world")
        XCTAssertTrue(try note.undo())
        XCTAssertEqual(note.text(), "Hello")
        XCTAssertTrue(try note.redo())
        XCTAssertEqual(note.text(), "Hello world")
        XCTAssertFalse(note.canRedo())
    }

    func testPropertiesComeAsJSONLists() {
        let props = library.noteProperties("---\ntitle: \"Cells\"\naliases:\n  - Cell\n  - Cytology\n---\nBody")
        XCTAssertEqual(props.map(\.key), ["title", "aliases"])
        XCTAssertEqual(props[0].value, "Cells")
        XCTAssertEqual(props[1].listValues, ["Cell", "Cytology"])
        XCTAssertEqual(props[1].displayValue, "Cell, Cytology")
    }
}
