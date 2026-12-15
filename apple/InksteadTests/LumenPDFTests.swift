// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import XCTest
@testable import Inkstead
#if canImport(InksteadCore)
import InksteadCore
#endif

/// The Lumen PDF reader (`LumenFlags.pdf`): and its annotation tray is the notebook's tray, in the
/// same place: one position per device class, kept through the core.
@MainActor
final class LumenPDFTests: XCTestCase {
    func testPDFUsesLumenByDefault() {
        XCTAssertTrue(LumenFlags.shared.pdf)
    }

    /// Read or Write: reading first, the two in the board's order, each with its own words.
    func testReadOrWriteStartsReading() {
        XCTAssertEqual(LumenPDFMode.allCases, [.read, .write])
        XCTAssertNotEqual(LumenPDFMode.read.title, LumenPDFMode.write.title)
    }

    /// The Lumen PDF words (the Read/Write switch and the inspector) are in English, Dutch and Arabic, the
    /// placeholders kept.
    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/PDF/LumenPDF.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: [String: [String: String]]], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
            for (language, unit) in localizations {
                let value = try XCTUnwrap(unit["stringUnit"]?["value"], "\(key) \(language)")
                XCTAssertEqual(value.components(separatedBy: "%@").count, key.components(separatedBy: "%@").count,
                               "\(key) \(language)")
            }
        }
    }

    /// The inspector's Info tab shows Document info's rows (the same rows, so the two never disagree), and the Page
    /// tab's line names the PDF page the ink belongs to.
    func testTheInspectorShowsDocumentInfoAndTheBoundPage() throws {
        let model = try stubReader()
        let ids = PDFInfoSheet(model: model).rows.map(\.id)
        XCTAssertEqual(Array(ids.prefix(2)), ["title", "file"])
        XCTAssertTrue(ids.contains("pages"))
        let page = LumenPDFPageTab(model: model, paper: .constant(ReaderPages.paper), isSheet: false, isWriting: false, onWrite: {})
        XCTAssertTrue(page.boundLabel.contains(model.pageLabel(model.currentPage)), page.boundLabel)
        XCTAssertFalse(page.boundLabel.contains("%@"), page.boundLabel)
    }

    func testInsertedPagesKeepTheirOwnPaperAndOrder() throws {
        let model = try stubReader()
        var inserted: [String] = []
        for name in PaperTemplate.fallbackNames {
            model.insertPage(after: 0, paper: name)
            let id = try XCTUnwrap(model.insertedPageShown)
            inserted.append(id)
            XCTAssertEqual(model.insertedAfterPage(id), 0)
        }
        XCTAssertEqual(inserted.map { model.insertedPaper($0).paper }, PaperTemplate.fallbackNames)
        XCTAssertEqual(model.readingOrder.compactMap(\.inkPage), inserted)
    }

    func testPageFiltersKeepTheReadingOrder() async throws {
        let model = try stubReader()
        model.insertPage(after: 0, paper: "grid")
        XCTAssertEqual(LumenPageFilter.all.entries(in: model), model.pageEntries)
        XCTAssertTrue(LumenPageFilter.annotated.entries(in: model).isEmpty)
        model.toggleBookmark(page: 0)
        XCTAssertEqual(LumenPageFilter.bookmarked.entries(in: model), [.pdf(0)])
        model.toggleBookmark(page: 0)
        XCTAssertTrue(LumenPageFilter.bookmarked.entries(in: model).isEmpty)
        let id = try XCTUnwrap(model.insertedPageShown)
        model.insertPage(after: 0, paper: "blank")
        let empty = try XCTUnwrap(model.insertedPageShown)
        XCTAssertNotEqual(id, empty)
        func filtered() async throws -> [ReaderPageEntry] {
            var marks = try await LumenPageMarks.read(model.backend, inserted: [id, empty])
            marks.pdf.insert(0)
            return LumenPageFilter.annotated.entries(in: model, annotated: marks)
        }
        let key = model.inkKey(inserted: id)
        let style = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 2)
        XCTAssertNotNil(model.commitStroke(page: key, style: style, points: [
            InkSample(x: 2, y: 3, pressure: 0.5, altitude: 1, azimuth: 0, tMs: 0),
            InkSample(x: 12, y: 13, pressure: 0.5, altitude: 1, azimuth: 0, tMs: 10)
        ]))
        let marked = try await filtered()
        XCTAssertEqual(marked, [.pdf(0), .inserted(id: id, after: 0, number: 1)])
        let beforeUndo = model.annotationRevision
        model.undo()
        XCTAssertGreaterThan(model.annotationRevision, beforeUndo)
        let undone = try await filtered()
        XCTAssertEqual(undone, [.pdf(0)])
        let beforeRedo = model.annotationRevision
        model.redo()
        XCTAssertGreaterThan(model.annotationRevision, beforeRedo)
        let redone = try await filtered()
        XCTAssertEqual(redone, marked)
    }

    func testAnnotationQueryRefreshesAfterRemoteChanges() throws {
        let model = try stubReader()
        let revision = model.annotationRevision
        model.pullRemoteChanges()
        XCTAssertGreaterThan(model.annotationRevision, revision)
    }

    private func stubReader() throws -> PDFReaderModel {
        let library = StubLibraryBackend()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = dir.appendingPathComponent("Inspector \(UUID().uuidString.prefix(6)).pdf")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try StubPDF.blankDocument().write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let entry = try library.importFile(at: url.path(percentEncoded: false), into: "")
        let backend = try XCTUnwrap((library as LibraryBackend).documents).openDocument(entry.path)
        let pdf = try XCTUnwrap(PDFDocument(data: StubPDF.blankDocument()))
        return PDFReaderModel(library: library, backend: backend, pdf: pdf)
    }

    #if canImport(InksteadCore)
    #if DEBUG
    func testProtectedPDFReopensLockedWithAnnotationsIntact() throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let library = try CoreLibraryBackend(path: temp.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: temp.appending(path: "data").path(percentEncoded: false),
                                             deviceID: newDeviceId())
        let fixtures = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "core/crates/inkstead-core/tests/fixtures/documents")
        let ownerOnly = fixtures.appending(path: "locked.pdf")
        let ownerPath = try library.importFile(at: ownerOnly.path(percentEncoded: false), into: "").path
        let (restricted, readable) = try PDFReaderScreen.openPDF(library: library, path: ownerPath, password: nil)
        XCTAssertFalse(readable.isLocked)
        try restricted.close()

        let source = fixtures.appending(path: "protected.pdf")
        let encrypted = try Data(contentsOf: source)
        let password = " test reader "
        let path = try library.importFile(at: source.path(percentEncoded: false), into: "").path
        let url = try XCTUnwrap(library.fileURL(for: path))

        func open(_ input: String?) throws -> (DocumentBackend, PDFDocument) {
            try PDFReaderScreen.openPDF(library: library, path: path, password: input)
        }

        XCTAssertThrowsError(try open(nil)) { XCTAssertEqual($0 as? PDFPasswordError, .required) }
        XCTAssertThrowsError(try library.openPdfWithPassword(path: path, password: nil)) {
            XCTAssertEqual($0 as? PDFPasswordError, .cancelled)
        }
        XCTAssertThrowsError(try open("wrong")) { XCTAssertEqual($0 as? PDFPasswordError, .incorrect) }
        XCTAssertThrowsError(try open("test reader")) { XCTAssertEqual($0 as? PDFPasswordError, .incorrect) }
        XCTAssertEqual(try Data(contentsOf: url), encrypted)
        let id: String
        do {
            let (backend, pdf) = try open(password)
            XCTAssertFalse(pdf.isLocked)
            XCTAssertEqual(pdf.pageCount, 1)
            id = try backend.addHighlight(page: 0, rects: [CGRect(x: 72, y: 72, width: 90, height: 20)],
                                          cfi: nil, quote: "Protected fixture content", color: "#FFDD00FF", note: "Keep").id
            try backend.save()
            try backend.close()
        }
        XCTAssertEqual(try Data(contentsOf: url), encrypted)
        XCTAssertTrue(try XCTUnwrap(PDFDocument(url: url)).isLocked)
        XCTAssertThrowsError(try open(nil)) { XCTAssertEqual($0 as? PDFPasswordError, .required) }
        XCTAssertThrowsError(try open("wrong")) { XCTAssertEqual($0 as? PDFPasswordError, .incorrect) }
        let (reopened, _) = try open(password)
        XCTAssertEqual(try reopened.highlights().first { $0.id == id }?.note, "Keep")
        try reopened.close()
        XCTAssertEqual(try Data(contentsOf: url), encrypted)
        XCTAssertEqual(try Data(contentsOf: source), encrypted)
    }
    #endif

    nonisolated func testCoreFindsInkOnAnUnvisitedPageAfterReopening() async throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let library = try CoreLibraryBackend(path: temp.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: temp.appending(path: "data").path(percentEncoded: false),
                                             deviceID: newDeviceId())
        let source = temp.appending(path: "Pages.pdf")
        try StubPDF.blankDocument().write(to: source)
        let entry = try library.importFile(at: source.path(percentEncoded: false), into: "")
        let documents = try XCTUnwrap((library as LibraryBackend).documents)
        let inked: String
        let empty: String
        do {
            let document = try documents.openDocument(entry.path)
            let ink = try document.openInkPage(1)
            let points = (0..<8).map { InkSample(x: 80 + Float($0) * 10, y: 120, pressure: 0.5,
                                                 altitude: -1, azimuth: .nan, tMs: UInt32($0 * 16)) }
            _ = try ink.addStroke(style: InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1.4), points: points)
            try ink.save()
            inked = try document.insertPageAfter(0, paper: "lined")
            empty = try document.insertPageAfter(0, paper: "blank")
            let inserted = try document.openInsertedPage(inked)
            _ = try inserted.addStroke(style: InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1.4), points: points)
            try inserted.save()
            try document.save()
            try document.close()
        }
        let reopened = try XCTUnwrap(documents.openDocument(entry.path) as? CoreDocumentBackend)
        XCTAssertEqual(try reopened.document.annotatedPages(), [1])
        let marks = try await LumenPageMarks.read(reopened, inserted: [inked, empty])
        XCTAssertEqual(marks.pdf, [1])
        XCTAssertEqual(marks.inserted, [inked])
    }

    /// A tray docked in a notebook is docked there in a PDF of the same library too, and back.
    func testThePDFTrayKeepsTheNotebookTraysPlace() throws {
        let temp = FileManager.default.temporaryDirectory
        let root = temp.appending(path: "pdftray-\(UUID().uuidString)")
        let data = temp.appending(path: "pdftray-data-\(UUID().uuidString)")
        defer { [root, data].forEach { try? FileManager.default.removeItem(at: $0) } }
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        let notebook = LumenTrayState(store: LumenTrayStores.store(for: library), deviceClass: .tablet, classic: .floating)
        notebook.place(.left)
        let pdf = LumenTrayState(store: LumenTrayStores.store(for: library), deviceClass: .tablet, classic: .floating)
        XCTAssertEqual(pdf.dock, .left)
        // Floating in the bottom zone: kept and shared as it is.
        pdf.place(.floating(x: 0.3, y: 0.9))
        XCTAssertEqual(LumenTrayState(store: LumenTrayStores.store(for: library), deviceClass: .tablet, classic: .top).dock,
                       .floating(x: 0.3, y: 0.9))
        // Floating over the text: shared too, but the next editor starts with it at the bottom dock (review 2, PDF
        // must-fix 4) until it is moved again.
        pdf.place(.floating(x: 0.3, y: 0.5))
        XCTAssertEqual(LumenTrayState(store: LumenTrayStores.store(for: library), deviceClass: .tablet, classic: .top).dock,
                       .bottom)
    }
    #endif
}
