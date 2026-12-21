// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import XCTest
@testable import Inkstead

/// #1224: the highlight sheet's note says "Note saved" only once it is in the file, and a failed save comes back to
/// the sheet instead of a confirmation.
@MainActor
final class HighlightNoteSaveTests: XCTestCase {
    private func reader() throws -> (PDFReaderModel, StubDocumentBackend, DocHighlight) {
        let library = StubLibraryBackend()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = dir.appendingPathComponent("Notes \(UUID().uuidString.prefix(6)).pdf")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try StubPDF.blankDocument().write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let entry = try library.importFile(at: url.path(percentEncoded: false), into: "")
        let backend = try XCTUnwrap((library as LibraryBackend).documents).openDocument(entry.path)
        let stub = try XCTUnwrap(backend as? StubDocumentBackend)
        let highlight = try backend.addHighlight(page: 0, rects: [CGRect(x: 10, y: 10, width: 80, height: 12)], cfi: nil,
                                                 quote: "Words", color: "#FDE047", note: "")
        let pdf = try XCTUnwrap(PDFDocument(data: StubPDF.blankDocument()))
        return (PDFReaderModel(library: library, backend: backend, pdf: pdf), stub, highlight)
    }

    func testASavedNoteSaysSo() throws {
        let (model, backend, highlight) = try reader()

        XCTAssertNil(model.saveNote(highlight, note: "Check this", loaded: ""))

        XCTAssertEqual(model.toast, L10n.tr("Note saved"))
        XCTAssertEqual(backend.currentHighlight(id: highlight.id)?.note, "Check this")
    }

    func testANoteThatFailsToSaveSaysNotSavedAndComesBackAsAnError() throws {
        let (model, backend, highlight) = try reader()
        backend.failsHighlightUpdates = true

        let error = model.saveNote(highlight, note: "Check this", loaded: "")

        XCTAssertNotNil(error)
        XCTAssertNil(model.toast, "said Note saved while nothing was saved")
        XCTAssertNil(model.errorMessage, "the reader would show the error behind the open sheet")
        XCTAssertEqual(backend.currentHighlight(id: highlight.id)?.note, "")
    }

    /// The sheet swiped away while the file can't be written: the note isn't lost, the next sheet shows it again,
    /// and once it is saved nothing is kept any more.
    func testANoteThatFailsToSaveComesBackInTheNextSheet() throws {
        let (model, backend, highlight) = try reader()
        backend.failsHighlightUpdates = true
        XCTAssertNotNil(model.saveNote(highlight, note: "Check this", loaded: ""))
        XCTAssertEqual(model.noteDrafts.note(for: highlight.id), "Check this", "the typed note was lost")

        backend.failsHighlightUpdates = false
        XCTAssertNil(model.saveNote(highlight, note: "Check this", loaded: ""))
        XCTAssertNil(model.noteDrafts.note(for: highlight.id))
        XCTAssertEqual(backend.currentHighlight(id: highlight.id)?.note, "Check this")
    }

    func testAnUnchangedNoteSavesNothing() throws {
        let (model, backend, highlight) = try reader()
        backend.failsHighlightUpdates = true

        XCTAssertNil(model.saveNote(highlight, note: "", loaded: ""))
        XCTAssertNil(model.toast)
    }
}
