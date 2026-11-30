// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// "Save this note as a template" uses only the note that is open now in this library (flow 3, the owner's kept rows):
/// never a closed one, or another note that has the same path.
@MainActor
final class NoteForTemplateTests: XCTestCase {
    private func library(_ text: String) throws -> (library: StubLibraryBackend, path: String) {
        let library = StubLibraryBackend()
        return (library, try note(text, in: library))
    }

    /// A new note with `text`, named Shared plan.
    private func note(_ text: String, in library: StubLibraryBackend) throws -> String {
        let entry = try library.createNote(in: "", title: "Shared plan")
        try library.openNote(entry.path).setText(text)
        return entry.path
    }

    /// The front tab shows the note at `path`, as the app does it.
    private func open(_ path: String, in tabs: WorkspaceModel, _ store: LibraryStore) {
        tabs.backend = store.backend
        tabs.open(.note(path: path, line: nil), path: path)
        store.frontTabChanged(tabs.active, of: tabs.backend)
    }

    func testAnotherLibraryWithTheSamePath() throws {
        let (first, path) = try library("First")
        let (second, samePath) = try library("CANARY-TEXT")
        XCTAssertEqual(samePath, path, "the control: not the same path")
        let store = LibraryStore(backend: first), tabs = WorkspaceModel()
        open(path, in: tabs, store)
        XCTAssertEqual(store.noteForTemplate()?.text(), "First", "the control: the open note isn't offered")

        store.closeLibrary()
        XCTAssertNil(store.noteForTemplate(), "a note of the closed library is offered")
        store.adopt(second)
        defer { store.closeLibrary() }
        XCTAssertNil(store.noteForTemplate(), "another library's note is offered")
        // The old library's tab is still there, and is in front again.
        store.frontTabChanged(tabs.active, of: first)
        XCTAssertNil(store.noteForTemplate(), "another library's note is offered")

        // Really opened in this library, it is this library's note.
        let newTabs = WorkspaceModel()
        open(path, in: newTabs, store)
        XCTAssertEqual(store.noteForTemplate()?.text(), "CANARY-TEXT")
    }

    /// Also without closing the first library in between.
    func testTheLibraryIsReplacedWhileItsNoteIsOpen() throws {
        let (first, path) = try library("First")
        let (second, _) = try library("CANARY-TEXT")
        let store = LibraryStore(backend: first)
        open(path, in: WorkspaceModel(), store)
        XCTAssertNotNil(store.noteForTemplate(), "the control: the open note isn't offered")
        store.adopt(second)
        defer { store.closeLibrary() }
        XCTAssertNil(store.noteForTemplate(), "another library's note is offered")
    }

    func testAClosedNoteIsNotOffered() throws {
        let (backend, path) = try library("Open")
        let store = LibraryStore(backend: backend), tabs = WorkspaceModel()
        open(path, in: tabs, store)
        XCTAssertNotNil(store.noteForTemplate(), "the control: the open note isn't offered")
        tabs.close(try XCTUnwrap(tabs.activeID))
        store.frontTabChanged(tabs.active, of: tabs.backend)
        XCTAssertNil(store.noteForTemplate(), "a closed note is offered")
    }

    /// Only the front tab counts, and only when it is a note.
    func testOnlyTheFrontTabCounts() throws {
        let (backend, path) = try library("One")
        let other = try note("Two", in: backend)
        XCTAssertNotEqual(other, path)
        let store = LibraryStore(backend: backend), tabs = WorkspaceModel()
        open(path, in: tabs, store)
        open(other, in: tabs, store)
        XCTAssertEqual(store.noteForTemplate()?.text(), "Two")
        tabs.open(.document(path: "Book.pdf"), path: "Book.pdf")
        store.frontTabChanged(tabs.active, of: tabs.backend)
        XCTAssertNil(store.noteForTemplate(), "a note behind the front tab is offered")
    }

    /// It stays the same note after a rename and a move, also when another note takes its old path.
    func testARenamedAndMovedNoteIsStillThatNote() throws {
        let (backend, path) = try library("Mine")
        let store = LibraryStore(backend: backend)
        open(path, in: WorkspaceModel(), store)
        _ = try backend.createFolder(in: "", name: "Moved for test")
        let renamed = try backend.rename(path, to: "Renamed")
        let moved = try backend.move(renamed.path, to: "Moved for test")
        XCTAssertEqual(try note("CANARY-TEXT", in: backend), path, "the control: not the old path")

        let source = try XCTUnwrap(store.noteForTemplate())
        XCTAssertEqual(source.path, moved.path)
        let template = try TemplateGallery.saveAsTemplate(source, library: backend, folder: "Templates for test")
        XCTAssertEqual(try backend.openNote(template.path).text(), "Mine")
        XCTAssertEqual(template.name, "Renamed")
    }

    /// A deleted note isn't offered, also when another note has its path now.
    func testADeletedNoteIsNotOffered() throws {
        let (backend, path) = try library("Mine")
        let store = LibraryStore(backend: backend)
        open(path, in: WorkspaceModel(), store)
        XCTAssertNotNil(store.noteForTemplate(), "the control: the open note isn't offered")
        _ = try backend.trash(path)
        XCTAssertNil(store.noteForTemplate(), "a deleted note is offered")
        XCTAssertEqual(try note("CANARY-TEXT", in: backend), path, "the control: not the same path")
        XCTAssertNil(store.noteForTemplate(), "another note with its path is offered")
    }

    /// What is typed after the tab opened is in the template.
    func testTheTemplateHasTheTextAsItIsNow() throws {
        let (backend, path) = try library("Before")
        let store = LibraryStore(backend: backend)
        open(path, in: WorkspaceModel(), store)
        try backend.openNote(path).setText("After")
        let source = try XCTUnwrap(store.noteForTemplate())
        let template = try TemplateGallery.saveAsTemplate(source, library: backend, folder: "Templates for test")
        XCTAssertEqual(try backend.openNote(template.path).text(), "After")
    }
}
