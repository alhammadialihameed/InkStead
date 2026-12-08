// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import UIKit
import XCTest
@testable import Inkstead

/// Apple Wave 7C: Flow 4 PDF Export Completeness & Flow 5 Search All Libraries.
final class Wave7PdfExportAllLibrariesTests: XCTestCase {

    private var tempDir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Wave7PdfExportTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
        try super.tearDownWithError()
    }

    // MARK: - Helpers

    private func makeSamplePDF(pageCount: Int, size: CGSize = CGSize(width: 400, height: 600), includeText: Bool = true) throws -> (PDFDocument, URL) {
        let url = tempDir.appendingPathComponent("source-\(UUID().uuidString).pdf")
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size))
        let data = renderer.pdfData { ctx in
            for i in 0..<pageCount {
                ctx.beginPage()
                ctx.cgContext.setFillColor(UIColor.white.cgColor)
                ctx.cgContext.fill(CGRect(origin: .zero, size: size))
                if includeText {
                    let text = "Sample page \(i + 1)" as NSString
                    text.draw(
                        at: CGPoint(x: 36, y: 36),
                        withAttributes: [.font: UIFont.systemFont(ofSize: 16), .foregroundColor: UIColor.black]
                    )
                }
            }
        }
        try data.write(to: url)
        guard let doc = PDFDocument(url: url) else {
            throw NSError(domain: "Wave7Tests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to build PDFDocument"])
        }
        return (doc, url)
    }

    private func sampleStroke() -> InkStroke {
        InkStroke(
            id: "stroke-1",
            style: InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 2),
            bbox: CGRect(x: 50, y: 80, width: 80, height: 40),
            outline: [50, 80, 130, 80, 130, 120, 50, 120],
            opacity: 1.0
        )
    }

    // MARK: - Flow 4: File Name & Page Selection

    func testExportFileNameDefaultAndSanitization() {
        let defaultAnnotated = PDFExportFileName.defaultFileName(for: "Biology/Cells.pdf", kind: .flattened)
        XCTAssertTrue(defaultAnnotated.hasSuffix(".pdf"))
        XCTAssertTrue(defaultAnnotated.contains("Cells"))

        let defaultOriginal = PDFExportFileName.defaultFileName(for: "Biology/Cells.pdf", kind: .original)
        XCTAssertEqual(defaultOriginal, "Cells.pdf")

        XCTAssertEqual(
            PDFExportFileName.sanitized("Lecture 1", fallbackPath: "Biology/Cells.pdf", kind: .flattened),
            "Lecture 1.pdf"
        )
        XCTAssertEqual(
            PDFExportFileName.sanitized("Lecture 1.PDF", fallbackPath: "Biology/Cells.pdf", kind: .flattened),
            "Lecture 1.pdf"
        )
        XCTAssertEqual(
            PDFExportFileName.sanitized("..A/B:C", fallbackPath: "Biology/Cells.pdf", kind: .flattened),
            "A-B-C.pdf"
        )
        XCTAssertEqual(
            PDFExportFileName.sanitized("   ", fallbackPath: "Biology/Cells.pdf", kind: .original),
            "Cells.pdf"
        )
    }

    func testPageSelectorResolvesAllChapterWithNotesAndRange() throws {
        let all = try PDFExportPageSelector.resolve(
            scope: .all,
            rangeText: "",
            pageCount: 5,
            currentChapterRange: 1..<3,
            pagesWithNotes: [0, 3]
        ).get()
        XCTAssertEqual(all, [0, 1, 2, 3, 4])

        let chapter = try PDFExportPageSelector.resolve(
            scope: .chapter,
            rangeText: "",
            pageCount: 5,
            currentChapterRange: 1..<3,
            pagesWithNotes: [0, 3]
        ).get()
        XCTAssertEqual(chapter, [1, 2])

        let withNotes = try PDFExportPageSelector.resolve(
            scope: .withNotes,
            rangeText: "",
            pageCount: 5,
            currentChapterRange: 1..<3,
            pagesWithNotes: [3, 0, 99]
        ).get()
        XCTAssertEqual(withNotes, [0, 3])

        let range = try PDFExportPageSelector.resolve(
            scope: .range,
            rangeText: "1-3, 5",
            pageCount: 5,
            currentChapterRange: nil,
            pagesWithNotes: []
        ).get()
        XCTAssertEqual(range, [0, 1, 2, 4])

        let badRange = PDFExportPageSelector.resolve(
            scope: .range,
            rangeText: "4-2",
            pageCount: 5,
            currentChapterRange: nil,
            pagesWithNotes: []
        )
        if case .failure(.reversedRange(4, 2)) = badRange {
            // Expected
        } else {
            XCTFail("Expected reversedRange(4, 2), got \(badRange)")
        }
    }

    func testSizeEstimatorRespondsToOptionsAndPageCount() {
        var base = PDFExportOptions()
        base.kind = .flattened
        base.includeNotesAppendix = false
        base.protectWithPassword = false

        let twoPages = PDFExportSizeEstimator.estimateBytes(
            sourceFileBytes: 500_000,
            totalPageCount: 10,
            selectedPageCount: 2,
            insertedPageCount: 0,
            highlightCount: 2,
            strokeCount: 10,
            ocrWordCount: 50,
            marginPageCount: 1,
            options: base
        )
        let tenPages = PDFExportSizeEstimator.estimateBytes(
            sourceFileBytes: 500_000,
            totalPageCount: 10,
            selectedPageCount: 10,
            insertedPageCount: 2,
            highlightCount: 12,
            strokeCount: 40,
            ocrWordCount: 200,
            marginPageCount: 4,
            options: base
        )
        XCTAssertGreaterThan(tenPages, twoPages)

        var withExtras = base
        withExtras.includeNotesAppendix = true
        withExtras.protectWithPassword = true
        let extrasBytes = PDFExportSizeEstimator.estimateBytes(
            sourceFileBytes: 500_000,
            totalPageCount: 10,
            selectedPageCount: 10,
            insertedPageCount: 2,
            highlightCount: 12,
            strokeCount: 40,
            ocrWordCount: 200,
            marginPageCount: 4,
            options: withExtras
        )
        XCTAssertGreaterThan(extrasBytes, tenPages)
        XCTAssertFalse(PDFExportSizeEstimator.formattedSize(bytes: extrasBytes).isEmpty)
    }

    // MARK: - Flow 4: Real PDFKit Export (Password, Range, Appendix, Margins, OCR, Inserted Pages, Layers)

    func testExportPasswordProtectedPDFRequiresPasswordToUnlock() throws {
        let (sourcePDF, sourceURL) = try makeSamplePDF(pageCount: 2)
        let destURL = tempDir.appendingPathComponent("protected.pdf")

        var options = PDFExportOptions()
        options.kind = .flattened
        options.protectWithPassword = true
        options.password = "inkstead-secret-42"
        options.confirmPassword = "inkstead-secret-42"

        let input = PDFExportInput(
            sourcePDF: sourcePDF,
            sourceFileURL: sourceURL,
            documentTitle: "Physics",
            highlightsByPage: [:],
            strokesByPage: [:],
            marginsByPage: [:],
            insertedPagesAfter: [:],
            ocrWordsByPage: [:],
            pageLabels: [0: "1", 1: "2"]
        )

        try PDFExporter.export(input: input, options: options, selectedPages: [0, 1], to: destURL)

        let reopened = try XCTUnwrap(PDFDocument(url: destURL))
        XCTAssertTrue(reopened.isEncrypted)
        XCTAssertTrue(reopened.isLocked)
        XCTAssertFalse(reopened.unlock(withPassword: "wrong-password"))
        XCTAssertTrue(reopened.isLocked)
        XCTAssertTrue(reopened.unlock(withPassword: "inkstead-secret-42"))
        XCTAssertFalse(reopened.isLocked)
        XCTAssertEqual(reopened.pageCount, 2)
    }

    func testExportPasswordValidationRejectsMismatch() throws {
        let (sourcePDF, sourceURL) = try makeSamplePDF(pageCount: 1)
        let destURL = tempDir.appendingPathComponent("mismatch.pdf")

        var options = PDFExportOptions()
        options.protectWithPassword = true
        options.password = "abc"
        options.confirmPassword = "xyz"

        let input = PDFExportInput(
            sourcePDF: sourcePDF,
            sourceFileURL: sourceURL,
            documentTitle: "Doc",
            highlightsByPage: [:],
            strokesByPage: [:],
            marginsByPage: [:],
            insertedPagesAfter: [:],
            ocrWordsByPage: [:],
            pageLabels: [0: "1"]
        )

        XCTAssertThrowsError(try PDFExporter.export(input: input, options: options, selectedPages: [0], to: destURL))
    }

    func testExportExtraMarginsKeepFitToPageAndLeaveOut() throws {
        let pageSize = CGSize(width: 400, height: 600)
        let marginWidth: CGFloat = 140
        let (sourcePDF, sourceURL) = try makeSamplePDF(pageCount: 1, size: pageSize)

        let input = PDFExportInput(
            sourcePDF: sourcePDF,
            sourceFileURL: sourceURL,
            documentTitle: "Margins",
            highlightsByPage: [:],
            strokesByPage: [0: [sampleStroke()]],
            marginsByPage: [0: marginWidth],
            insertedPagesAfter: [:],
            ocrWordsByPage: [:],
            pageLabels: [0: "1"]
        )

        // Keep: wider page (400 + 140 = 540).
        var keepOpts = PDFExportOptions()
        keepOpts.extraMargins = .keep
        let keepURL = tempDir.appendingPathComponent("margin-keep.pdf")
        try PDFExporter.export(input: input, options: keepOpts, selectedPages: [0], to: keepURL)
        let keepBounds = try XCTUnwrap(PDFDocument(url: keepURL)?.page(at: 0)?.bounds(for: .mediaBox))
        XCTAssertEqual(keepBounds.width, pageSize.width + marginWidth, accuracy: 1.0)
        XCTAssertEqual(keepBounds.height, pageSize.height, accuracy: 1.0)

        // Fit to page: keeps original page dimensions (400 x 600) with scaled layout.
        var fitOpts = PDFExportOptions()
        fitOpts.extraMargins = .fitToPage
        let fitURL = tempDir.appendingPathComponent("margin-fit.pdf")
        try PDFExporter.export(input: input, options: fitOpts, selectedPages: [0], to: fitURL)
        let fitBounds = try XCTUnwrap(PDFDocument(url: fitURL)?.page(at: 0)?.bounds(for: .mediaBox))
        XCTAssertEqual(fitBounds.width, pageSize.width, accuracy: 1.0)
        XCTAssertEqual(fitBounds.height, pageSize.height, accuracy: 1.0)

        let fitLayout = PDFExporter.pageLayout(visibleSize: pageSize, marginWidth: marginWidth, mode: .fitToPage)
        XCTAssertLessThan(fitLayout.scale, 1.0)
        XCTAssertGreaterThan(fitLayout.offsetY, 0)

        // Leave out: original page dimensions (400 x 600) at 1:1 scale.
        var leaveOpts = PDFExportOptions()
        leaveOpts.extraMargins = .leaveOut
        let leaveURL = tempDir.appendingPathComponent("margin-leave.pdf")
        try PDFExporter.export(input: input, options: leaveOpts, selectedPages: [0], to: leaveURL)
        let leaveBounds = try XCTUnwrap(PDFDocument(url: leaveURL)?.page(at: 0)?.bounds(for: .mediaBox))
        XCTAssertEqual(leaveBounds.width, pageSize.width, accuracy: 1.0)
        XCTAssertEqual(leaveBounds.height, pageSize.height, accuracy: 1.0)
    }

    func testExportNotesAppendixAndInsertedPagesAndPageRange() throws {
        let (sourcePDF, sourceURL) = try makeSamplePDF(pageCount: 4)
        let highlight = DocHighlight(
            id: "hl-1",
            page: 0,
            rects: [CGRect(x: 30, y: 40, width: 120, height: 18)],
            cfi: nil,
            quote: "Mitochondria generate chemical energy",
            color: HighlightPalette.defaultHex,
            note: "Review ATP synthesis before exam",
            createdMs: 1_000,
            kind: .highlight
        )
        let inserted = PDFExportInsertedPage(
            id: "ins-1",
            paper: "lined",
            size: CGSize(width: 400, height: 600),
            strokes: [sampleStroke()]
        )

        let input = PDFExportInput(
            sourcePDF: sourcePDF,
            sourceFileURL: sourceURL,
            documentTitle: "Cell Biology",
            highlightsByPage: [0: [highlight]],
            strokesByPage: [:],
            marginsByPage: [:],
            insertedPagesAfter: [0: [inserted]],
            ocrWordsByPage: [:],
            pageLabels: [0: "1", 1: "2", 2: "3", 3: "4"]
        )

        var options = PDFExportOptions()
        options.kind = .flattened
        options.includeHighlightsAndNotes = true
        options.includeInsertedPages = true
        options.includeNotesAppendix = true

        // Export pages 1 and 3 (indices 0 and 2): 2 PDF pages + 1 inserted page after page 0 + 1 appendix page = 4 pages.
        let destURL = tempDir.appendingPathComponent("appendix-and-inserted.pdf")
        try PDFExporter.export(input: input, options: options, selectedPages: [0, 2], to: destURL)

        let exported = try XCTUnwrap(PDFDocument(url: destURL))
        XCTAssertEqual(exported.pageCount, 4)

        let appendixText = exported.page(at: 3)?.string ?? ""
        XCTAssertTrue(appendixText.contains("Cell Biology"))
        XCTAssertTrue(appendixText.contains("Mitochondria generate chemical energy"))
        XCTAssertTrue(appendixText.contains("Review ATP synthesis before exam"))
    }

    func testExportAddSearchableTextEmbedsInvisibleOCRText() throws {
        let (sourcePDF, sourceURL) = try makeSamplePDF(pageCount: 1, includeText: false)
        let ocrWords = [
            ScanWord(text: "Photosynthesis", rect: CGRect(x: 40, y: 100, width: 140, height: 20)),
            ScanWord(text: "Chloroplast", rect: CGRect(x: 40, y: 130, width: 120, height: 20)),
        ]

        let input = PDFExportInput(
            sourcePDF: sourcePDF,
            sourceFileURL: sourceURL,
            documentTitle: "Scanned Lecture",
            highlightsByPage: [:],
            strokesByPage: [:],
            marginsByPage: [:],
            insertedPagesAfter: [:],
            ocrWordsByPage: [0: ocrWords],
            pageLabels: [0: "1"]
        )

        var options = PDFExportOptions()
        options.kind = .flattened
        options.addSearchableText = true

        let destURL = tempDir.appendingPathComponent("searchable-ocr.pdf")
        try PDFExporter.export(input: input, options: options, selectedPages: [0], to: destURL)

        let exported = try XCTUnwrap(PDFDocument(url: destURL))
        let extracted = exported.page(at: 0)?.string ?? ""
        XCTAssertTrue(extracted.contains("Photosynthesis"), "Expected OCR word in exported PDF text: \(extracted)")
        XCTAssertTrue(extracted.contains("Chloroplast"), "Expected OCR word in exported PDF text: \(extracted)")
    }

    func testExportWithAnnotationLayersPreservesPDFAnnotations() throws {
        let (sourcePDF, sourceURL) = try makeSamplePDF(pageCount: 1)
        let highlight = DocHighlight(
            id: "hl-layer",
            page: 0,
            rects: [CGRect(x: 36, y: 36, width: 100, height: 18)],
            cfi: nil,
            quote: "Sample page 1",
            color: HighlightPalette.defaultHex,
            note: "Editable layer note",
            createdMs: 2_000,
            kind: .highlight
        )

        let input = PDFExportInput(
            sourcePDF: sourcePDF,
            sourceFileURL: sourceURL,
            documentTitle: "Layered",
            highlightsByPage: [0: [highlight]],
            strokesByPage: [0: [sampleStroke()]],
            marginsByPage: [:],
            insertedPagesAfter: [:],
            ocrWordsByPage: [:],
            pageLabels: [0: "1"]
        )

        var options = PDFExportOptions()
        options.kind = .layers
        options.includeHighlightsAndNotes = true
        options.includeInk = true

        let destURL = tempDir.appendingPathComponent("layers.pdf")
        try PDFExporter.export(input: input, options: options, selectedPages: [0], to: destURL)

        let exported = try XCTUnwrap(PDFDocument(url: destURL))
        let annotations = exported.page(at: 0)?.annotations ?? []
        XCTAssertTrue(annotations.contains { $0.contents == "Editable layer note" })
        XCTAssertGreaterThanOrEqual(annotations.count, 2)
    }

    // MARK: - Flow 5: Search All Libraries

    func testCrossLibrarySearchThisLibraryVsAllLibraries() throws {
        let ownLibrary = StubLibraryBackend()
        let sharedLibrary = StubLibraryBackend()

        let ownNote = try ownLibrary.createNote(in: "", title: "Quantum Mechanics")
        let ownDoc = try ownLibrary.openNote(ownNote.path)
        try ownDoc.setText("Schrodinger equation and wave functions.")
        try ownDoc.save()

        let sharedNote = try sharedLibrary.createNote(in: "", title: "Quantum Mechanics")
        let sharedDoc = try sharedLibrary.openNote(sharedNote.path)
        try sharedDoc.setText("Quantum entanglement lab notes.")
        try sharedDoc.save()

        let targets = [
            RegisteredLibraryTarget(
                id: "own",
                name: "My library",
                path: "/tmp/own",
                sharedFolder: nil,
                cloudFolder: false,
                isCurrent: true,
                isLocked: false
            ),
            RegisteredLibraryTarget(
                id: "shared-physics",
                name: "Physics Lab",
                path: "/tmp/shared-physics",
                sharedFolder: "Physics Lab",
                cloudFolder: false,
                isCurrent: false,
                isLocked: false
            ),
        ]

        let backends: [String: LibraryBackend] = [
            "own": ownLibrary,
            "shared-physics": sharedLibrary,
        ]

        // This library only finds hits in "My library".
        let thisOnly = CrossLibrarySearcher.search(
            targets: targets,
            scope: .thisLibrary,
            coreQuery: "Quantum",
            rawQuery: "Quantum",
            filterSet: SearchFilterSet()
        ) { backends[$0.id] }

        XCTAssertEqual(thisOnly.searchedLibraryCount, 1)
        XCTAssertFalse(thisOnly.hits.isEmpty)
        XCTAssertTrue(thisOnly.hits.allSatisfy { $0.libraryID == "own" && $0.libraryName == "My library" })

        // All libraries finds hits across both libraries and keeps identical paths in separate groups.
        let allResults = CrossLibrarySearcher.search(
            targets: targets,
            scope: .allLibraries,
            coreQuery: "Quantum",
            rawQuery: "Quantum",
            filterSet: SearchFilterSet()
        ) { backends[$0.id] }

        XCTAssertEqual(allResults.searchedLibraryCount, 2)
        XCTAssertEqual(allResults.skippedLockedLibraries, 0)
        let libraryIDs = Set(allResults.hits.map(\.libraryID))
        XCTAssertEqual(libraryIDs, ["own", "shared-physics"])

        let groups = ScopedSearchGroup.group(allResults.hits)
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(Set(groups.map(\.libraryName)), ["My library", "Physics Lab"])
    }

    func testCrossLibrarySearchRespectsAppLockOnLockedLibraries() throws {
        let ownLibrary = StubLibraryBackend()
        let lockedLibrary = StubLibraryBackend()

        let ownNote = try ownLibrary.createNote(in: "", title: "Public Plan")
        let ownDoc = try ownLibrary.openNote(ownNote.path)
        try ownDoc.setText("Quarterly roadmap milestones.")
        try ownDoc.save()

        let secretNote = try lockedLibrary.createNote(in: "", title: "Secret Plan")
        let secretDoc = try lockedLibrary.openNote(secretNote.path)
        try secretDoc.setText("Quarterly confidential numbers.")
        try secretDoc.save()

        let targets = [
            RegisteredLibraryTarget(
                id: "own",
                name: "My library",
                path: "/tmp/own",
                sharedFolder: nil,
                cloudFolder: false,
                isCurrent: true,
                isLocked: false
            ),
            RegisteredLibraryTarget(
                id: "locked-shared",
                name: "Confidential",
                path: "/tmp/locked-shared",
                sharedFolder: "Confidential",
                cloudFolder: false,
                isCurrent: false,
                isLocked: true
            ),
        ]

        let backends: [String: LibraryBackend] = [
            "own": ownLibrary,
            "locked-shared": lockedLibrary,
        ]

        let outcome = CrossLibrarySearcher.search(
            targets: targets,
            scope: .allLibraries,
            coreQuery: "Quarterly",
            rawQuery: "Quarterly",
            filterSet: SearchFilterSet()
        ) { backends[$0.id] }

        XCTAssertEqual(outcome.searchedLibraryCount, 1)
        XCTAssertEqual(outcome.skippedLockedLibraries, 1)
        XCTAssertFalse(outcome.hits.isEmpty)
        XCTAssertTrue(outcome.hits.allSatisfy { $0.libraryID == "own" })
    }
}
