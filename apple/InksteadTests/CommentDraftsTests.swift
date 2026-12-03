// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import XCTest
@testable import Inkstead

/// A highlight's note never says "saved" when it wasn't, isn't lost when its editor closes, and an editor that's made
/// again never puts back older text. Made-up documents and notes, the in-memory library, and drafts of each test's own.
@MainActor
final class CommentDraftsTests: XCTestCase {
    private var drafts: CommentDrafts!

    override func setUp() async throws {
        drafts = CommentDrafts()
    }

    private func editing(_ loaded: String = "first note", id: String = "h1") -> CommentEditing {
        CommentEditing(path: "Made up.pdf", highlightID: id, loaded: loaded, drafts: drafts)
    }

    // MARK: Saved only when it was

    /// A highlight removed meanwhile: the result says so, not "saved".
    func testANoteForARemovedHighlightIsNotSaved() throws {
        let model = try stubReader()
        let highlight = try highlighted(model)
        try model.backend.deleteHighlight(id: highlight.id)
        let result = model.update(highlight, note: "made-up marker 41")
        XCTAssertEqual(result, .gone, "a failed comment said saved")
        XCTAssertNil(model.errorMessage, "the editor says it, not an alert over it")
    }

    /// A note that's saved is in the document.
    func testASavedNoteIsInTheDocument() throws {
        let model = try stubReader()
        let highlight = try highlighted(model)
        XCTAssertEqual(model.update(highlight, note: "made-up marker 42"), .saved)
        XCTAssertEqual(model.backend.currentHighlight(id: highlight.id)?.note, "made-up marker 42")
    }

    /// A failed save keeps the text and the reason; a failed clear says it wasn't cleared.
    func testAFailedSaveKeepsTheTextAndSaysWhy() {
        var note = editing()
        note.type("made-up marker 43")
        XCTAssertEqual(note.save { _ in .failed("disk full") }, .failed("disk full"))
        XCTAssertEqual(note.text, "made-up marker 43")
        XCTAssertTrue(note.edited)
        XCTAssertNotNil(note.problem)
        let reopened = editing()
        XCTAssertEqual(reopened.text, "made-up marker 43", "a failed save lost the typed note")
        XCTAssertTrue(reopened.fromBefore)

        var cleared = editing()
        cleared.type("")
        cleared.save { _ in .failed("disk full") }
        XCTAssertEqual(cleared.problem?.hasPrefix(L10n.tr("The note wasn't cleared.")), true, "a failed clear hid the result")
    }

    /// The same in a book: a note for a removed highlight isn't saved, and a saved one is in the document.
    func testABookNoteIsSavedOnlyWhenItIs() throws {
        let model = try stubBook()
        let kept = try model.backend.addHighlight(page: nil, rects: [], cfi: "made-up-cfi-1", quote: "made-up words",
                                                  color: HighlightPalette.defaultHex, note: "")
        let removed = try model.backend.addHighlight(page: nil, rects: [], cfi: "made-up-cfi-2", quote: "other made-up words",
                                                     color: HighlightPalette.defaultHex, note: "")
        model.reloadHighlights()
        try model.backend.deleteHighlight(id: removed.id)
        XCTAssertEqual(model.update(removed, note: "made-up marker 48"), .gone, "a failed book comment said saved")
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(model.update(kept, note: "made-up marker 49"), .saved)
        XCTAssertEqual(model.backend.currentHighlight(id: kept.id)?.note, "made-up marker 49")
    }

    // MARK: Only typed text

    /// An editor made again with a newer note, and nothing typed, sends nothing.
    func testAnUnchangedEditorSendsNothing() {
        var note = editing("older note")
        var sent: [String] = []
        let result = note.save { text in
            sent.append(text)
            return .saved
        }
        XCTAssertNil(result)
        XCTAssertEqual(sent, [], "an unchanged editor put back an old comment")
    }

    /// Typing the same text back isn't an edit.
    func testTypingTheSameTextIsNoChange() {
        var note = editing("same")
        note.type("same")
        XCTAssertFalse(note.edited)
    }

    // MARK: Closing

    /// Any close that couldn't save keeps the text, and the editor shows it again with "not saved yet".
    func testATypedNoteIsKeptWhenItsSaveFailsOnClose() {
        var note = editing()
        note.type("made-up marker 44")
        note.save { _ in .gone }
        let reopened = editing()
        XCTAssertEqual(reopened.text, "made-up marker 44", "closing lost a typed comment")
        XCTAssertTrue(reopened.fromBefore)
        XCTAssertTrue(reopened.edited)
        XCTAssertEqual(editing(id: "h2").text, "first note", "another highlight got this draft")
    }

    /// A close that saves sends exactly the typed text, and leaves no draft.
    func testACloseThatSavesSendsTheTextAndLeavesNoDraft() {
        var note = editing()
        note.type("made-up marker 45")
        var sent: [String] = []
        XCTAssertEqual(note.save { sent.append($0); return .saved }, .saved)
        XCTAssertEqual(sent, ["made-up marker 45"])
        XCTAssertNil(drafts.text(path: "Made up.pdf", highlightID: "h1"))
        XCTAssertFalse(editing().fromBefore)
    }

    /// Discard is the person's: the document's note comes back and the draft goes.
    func testDiscardBringsBackTheDocumentsNote() {
        var note = editing()
        note.type("made-up marker 46")
        note.save { _ in .failed("x") }
        var reopened = editing()
        reopened.discard()
        XCTAssertEqual(reopened.text, "first note")
        XCTAssertFalse(reopened.edited)
        XCTAssertNil(drafts.text(path: "Made up.pdf", highlightID: "h1"))
    }

    /// Deleting the highlight takes its draft along, but only once the delete worked.
    func testDeletingTheHighlightForgetsItsDraftOnlyWhenDeleted() {
        var note = editing()
        note.type("made-up marker 47")
        note.save { _ in .failed("x") }
        editing().deleted(false)
        XCTAssertEqual(drafts.text(path: "Made up.pdf", highlightID: "h1"), "made-up marker 47", "a failed delete lost the note")
        editing().deleted(true)
        XCTAssertNil(drafts.text(path: "Made up.pdf", highlightID: "h1"))
    }

    // MARK: Helpers

    private func stubReader() throws -> PDFReaderModel {
        let library = StubLibraryBackend()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = dir.appendingPathComponent("Notes \(UUID().uuidString.prefix(6)).pdf")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try StubPDF.blankDocument().write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let entry = try library.importFile(at: url.path(percentEncoded: false), into: "")
        let backend = try XCTUnwrap((library as LibraryBackend).documents).openDocument(entry.path)
        let pdf = try XCTUnwrap(PDFDocument(data: StubPDF.blankDocument()))
        return PDFReaderModel(library: library, backend: backend, pdf: pdf)
    }

    private func stubBook() throws -> EpubReaderModel {
        let library = StubLibraryBackend()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = dir.appendingPathComponent("Book \(UUID().uuidString.prefix(6)).pdf")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try StubPDF.blankDocument().write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let entry = try library.importFile(at: url.path(percentEncoded: false), into: "")
        let backend = try XCTUnwrap((library as LibraryBackend).documents).openDocument(entry.path)
        let suite = "CommentDraftsTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: suite) }
        return EpubReaderModel(library: library, backend: backend, fileURL: url, appDark: false, darkPages: false, defaults: defaults)
    }

    private func highlighted(_ model: PDFReaderModel) throws -> DocHighlight {
        model.textSelection = PDFTextSelection(parts: [.init(page: 0, rects: [CGRect(x: 72, y: 100, width: 180, height: 14)],
                                                             text: "made-up words")])
        model.highlightSelection(color: HighlightPalette.defaultHex, opensEditor: false)
        return try XCTUnwrap(model.highlights.first)
    }
}
