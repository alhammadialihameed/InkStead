// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
#if canImport(InksteadCore)
import InksteadCore
#endif
@testable import Inkstead

/// The Lumen look of Import: behind its own flag (off by default), presentation only. The cards are the apps Import
/// has, each with its own tile; the Lumen files run no importer and reach no backend.
@MainActor
final class LumenImportTests: XCTestCase {
    func testReopeningProgressRetainsTheRunningImportAndItsFolder() {
        let store = LibraryStore()
        let run = ImportRun(app: .other, parent: "Courses")
        store.importRun = run
        store.reopenImportProgress()
        XCTAssertTrue(store.importRun === run)
        XCTAssertEqual(store.importSheet?.folder, run.parent)
    }

    func testColumnsRequireAWidePadWithRoomForText() {
        XCTAssertTrue(LumenImport.usesColumns(width: 680, pad: true, accessibilitySize: false))
        XCTAssertFalse(LumenImport.usesColumns(width: 679, pad: true, accessibilitySize: false))
        XCTAssertFalse(LumenImport.usesColumns(width: 900, pad: false, accessibilitySize: false))
        XCTAssertFalse(LumenImport.usesColumns(width: 900, pad: true, accessibilitySize: true))
    }

    private let suiteName = "LumenImportTests"

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testTheFlagIsOffByDefaultAndItsOwn() throws {
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let flags = LumenFlags(defaults: suite, savedValues: [:], allOn: false)
        XCTAssertFalse(flags.importer, "Import keeps its look until the flag is on")
        flags.set(.importer, true)
        XCTAssertTrue(flags.importer)
        XCTAssertEqual(LumenArea.importer.key, "lumen.import")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [LumenArea.shell.key: true], allOn: false).importer)
    }

    func testPlainPDFDefaultsToOpeningAndOffersOnlyTheNotebookCopy() {
        XCTAssertEqual(PDFImportChoice.choices(recoverable: false), [.original, .notebook])
    }

    func testRecoverablePDFOffersEditableInkAndNoFlattenedNotebook() {
        XCTAssertEqual(PDFImportChoice.choices(recoverable: true), [.ink, .original])
    }

    func testFirstSourcesKeepEveryExistingImporterReachable() {
        let sources = LumenImportSource.matching(" ")
        XCTAssertEqual(Array(sources.prefix(3)), [.appleNotes, .app(.onenote), .notebooks])
        XCTAssertEqual(Set(sources.flatMap(\.routes)), Set(ImportApp.allCases))
        XCTAssertEqual(LumenImportSource.pdfs.routes, [.noteful, .starnote])
        XCTAssertEqual(LumenImportSource.matching("pptx"), [.office])
        XCTAssertEqual(LumenImportSource.matching("Niman"), [.app(.niman)])
        XCTAssertTrue(LumenImportSource.matching("sdocx").isEmpty)
        XCTAssertEqual(LumenImportSource.notebooks.routes, [.goodnotes, .notability])
        XCTAssertEqual(LumenImportSource.matching("notability"), [.notebooks])
        XCTAssertTrue(LumenImportSource.matching("Apple Notes").contains(.appleNotes))
    }

    #if canImport(InksteadCore)
    nonisolated func testCoreHistorySurvivesReopeningAndRecordsOnlyConfirmedMoves() throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let device = newDeviceId()
        func open() throws -> CoreLibraryBackend {
            try CoreLibraryBackend(path: temp.appending(path: "notes").path(percentEncoded: false),
                                   appDataDir: temp.appending(path: "data").path(percentEncoded: false),
                                   deviceID: device)
        }
        let source = temp.appending(path: "Field journal.md")
        try "# Field journal".write(to: source, atomically: true, encoding: .utf8)
        let id: String
        do {
            let backend = try open()
            _ = try backend.importFile(at: source.path(percentEncoded: false), into: "")
            id = try XCTUnwrap(backend.library.listImportRuns(offset: 0, limit: 1).first?.id)
        }
        let reopened = try open()
        XCTAssertEqual(try reopened.library.previewImportUndo(id: id).moved, 1)
        XCTAssertTrue(try reopened.listTrash().isEmpty)
        XCTAssertEqual(try reopened.library.undoImport(id: id).moved, 1)
        XCTAssertEqual(try reopened.listTrash().count, 1)
        let report = try reopened.library.importRunReport(id: id)
        XCTAssertEqual(report.run.state, "undone")
        XCTAssertEqual(report.outcomes["moved"], 1)
    }

    func testNotebookConversionExplainsCopyAndSizeLimits() {
        let copy = InksteadError.InvalidArgument(detail: "invalid argument: PDF does not allow copying")
        let large = InksteadError.InvalidArgument(detail: "invalid argument: PDF backgrounds exceed 128 MiB")
        XCTAssertEqual(PDFImportChoice.failureMessage(copy), LumenImportStrings.tr("This PDF does not allow copying. Open it as a PDF instead."))
        XCTAssertEqual(PDFImportChoice.failureMessage(large), LumenImportStrings.tr("This PDF is too large to copy into a notebook. Try a smaller PDF."))
    }

    nonisolated func testNotebookConversionRejectsCopyProtectedPDF() throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let backend = try CoreLibraryBackend(path: temp.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: temp.appending(path: "data").path(percentEncoded: false),
                                             deviceID: newDeviceId())
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "core/crates/inkstead-core/tests/fixtures/documents/locked.pdf")
        XCTAssertThrowsError(try PDFImportChoice.notebook.convert(path: source.path(percentEncoded: false),
                                                                  parent: "", library: backend, choices: ImportChoices())) {
            XCTAssertEqual(PDFImportChoice.failureMessage($0),
                           LumenImportStrings.tr("This PDF does not allow copying. Open it as a PDF instead."))
        }
        XCTAssertTrue(try backend.listTrash().isEmpty)
    }

    nonisolated func testPDFNotebookKeepsOriginalAndRecordsUndo() throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let backend = try CoreLibraryBackend(path: temp.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: temp.appending(path: "data").path(percentEncoded: false),
                                             deviceID: newDeviceId())
        let source = temp.appending(path: "Lecture.pdf")
        let data = StubPDF.blankDocument()
        try data.write(to: source)
        let path = source.path(percentEncoded: false)
        XCTAssertFalse(try PDFImportChoice.recoverable(at: path))
        let report = try PDFImportChoice.notebook.convert(path: path, parent: "", library: backend, choices: ImportChoices())
        let summary = ImportSummary.make(app: .other, folder: "", notebooks: [report], files: [], exchange: [], failed: [])
        XCTAssertEqual(summary.tiles.first?.label, LumenImportStrings.tr("Notebook"))
        XCTAssertTrue(summary.reportText.contains(try XCTUnwrap(summary.copyNotice)))
        XCTAssertGreaterThan(report.images, 0)
        XCTAssertTrue(report.issues.isEmpty)
        let run = try XCTUnwrap(backend.library.listImportRuns(offset: 0, limit: 1).first)
        XCTAssertEqual(run.source, "pdf-notebook")
        XCTAssertEqual(try backend.library.undoImport(id: run.id).moved, 1)
        let trash = try backend.listTrash()
        XCTAssertEqual(trash.map(\.kind), [.notebook])
        XCTAssertEqual(try Data(contentsOf: source), data)
    }

    nonisolated func testUndoReportsTheActualResultAfterARename() throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let backend = try CoreLibraryBackend(path: temp.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: temp.appending(path: "data").path(percentEncoded: false),
                                             deviceID: newDeviceId())
        let source = temp.appending(path: "Journal.md")
        try "# Journal".write(to: source, atomically: true, encoding: .utf8)
        let imported = try backend.importFile(at: source.path(percentEncoded: false), into: "")
        let id = try XCTUnwrap(backend.library.listImportRuns(offset: 0, limit: 1).first?.id)
        XCTAssertEqual(try backend.library.previewImportUndo(id: id).moved, 1)
        let renamed = try backend.rename(imported.path, to: "Diary.md")
        let result = try backend.library.undoImport(id: id)
        XCTAssertEqual(result.moved, 0)
        XCTAssertEqual(result.changed, 1)
        XCTAssertEqual(try backend.library.importRunReport(id: id).outcomes, ["changed": 1])
        XCTAssertTrue(try backend.listTrash().isEmpty)
        XCTAssertEqual(try backend.item(renamed.path).path, renamed.path)
    }

    func testHistoryPagesKeepOrderWithoutRepeatingTheLookahead() {
        let rows = (0...12).map { index in
            InksteadCore.ImportRun(id: String(index), source: "folder", startedMs: Int64(100 - index),
                                  endedMs: nil, state: "interrupted", notes: 1, notebooks: 0, files: 0, issueCount: 0)
        }
        var history = ImportHistoryPage()
        XCTAssertTrue(history.rows.isEmpty)
        history.append(Array(rows.prefix(11)))
        XCTAssertEqual(history.rows.count, 10)
        XCTAssertTrue(history.hasMore)
        history.append(Array(rows.suffix(4)))
        XCTAssertEqual(history.rows.map(\.id), rows.map(\.id))
        XCTAssertFalse(history.hasMore)
    }

    func testUndoRequiresASettledImportOrAnInterruptedUndo() {
        for state in ["running", "undone", "unknown"] { XCTAssertFalse(ImportHistoryPage.allowsUndo(state)) }
        for state in ["complete", "interrupted", "undoing"] { XCTAssertTrue(ImportHistoryPage.allowsUndo(state)) }
    }

    func testUndoMappingKeepsLateEditsSeparate() {
        let undo = ImportUndo(moved: 1, changed: 2, missing: 3, used: 4, uncertain: 5, changedInTrash: 6, otherDevices: true)
        XCTAssertEqual(undo.decisions, ["moved": 1, "changed": 2, "missing": 3, "used": 4,
                                        "uncertain": 5, "changed_in_trash": 6])
    }
    #endif

    func testHistoryLabelsDoNotExposeRawCodes() {
        XCTAssertEqual(LumenImportStrings.tr(ImportHistoryLabels.source("pdf-notebook")), LumenImportStrings.tr("Notebook from PDF"))
        XCTAssertEqual(LumenImportStrings.tr(ImportHistoryLabels.source("encrypted_archive")), LumenImportStrings.tr("Encrypted archive"))
        XCTAssertEqual(LumenImportStrings.tr(ImportHistoryLabels.state("interrupted")), LumenImportStrings.tr("Interrupted"))
        XCTAssertEqual(LumenImportStrings.tr(ImportHistoryLabels.issue("MissingAttachment")), LumenImportStrings.tr("Missing attachments"))
        XCTAssertEqual(LumenImportStrings.tr(ImportHistoryLabels.issue("future_code")), LumenImportStrings.tr("Other issues"))
    }

    func testEveryAppHasItsCard() {
        for app in ImportApp.allCases {
            XCTAssertFalse(LumenImport.symbol(app).isEmpty, app.rawValue)
            for standing in [false, true] {
                let host = UIHostingController(rootView: LumenImportSourceCard(app: app, standing: standing).inkThemed())
                host.view.frame = CGRect(x: 0, y: 0, width: standing ? 200 : 360, height: 160)
                host.view.layoutIfNeeded()
            }
        }
    }

    /// The Lumen files draw; they do not import. A word from this list in them would mean the Lumen path does
    /// something the classic path doesn't.
    func testTheLumenViewsRunNoImporter() throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Import")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        for file in files {
            let code = try String(contentsOf: file, encoding: .utf8)
                .split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            for word in ["backend", "importFiles", "ImportRun", "fileImporter", "startImport", "store."] {
                XCTAssertFalse(code.contains(word), "\(file.lastPathComponent) uses \(word)")
            }
        }
    }

    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Import/LumenImport.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }

    /// The Arabic beside Latin names reads right to left: it starts with a right-to-left mark when it opens with a Latin
    /// word, and no و is glued to a Latin name ("وePub" broke the line apart).
    func testTheArabicKeepsItsOrderBesideLatinNames() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Import/LumenImport.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        for (key, entry) in strings {
            let ar = try XCTUnwrap(((entry["localizations"] as? [String: Any])?["ar"] as? [String: Any])?["stringUnit"] as? [String: Any])
            let value = try XCTUnwrap(ar["value"] as? String, key)
            XCTAssertNil(value.range(of: "و[A-Za-z]", options: .regularExpression), "و glued to a Latin name: \(key)")
            if let first = value.unicodeScalars.first, ("A"..."z").contains(Character(first)) {
                XCTFail("starts with a Latin word without a right-to-left mark: \(key)")
            }
        }
        // Only "Other files" comes from this table; the other cards keep the shared words.
        XCTAssertEqual(LumenImport.what(.goodnotes), ImportApp.goodnotes.what)
    }
}
