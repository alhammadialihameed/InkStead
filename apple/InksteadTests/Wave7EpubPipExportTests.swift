// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import PDFKit
import UIKit
import XCTest
@testable import Inkstead

@MainActor
final class Wave7EpubPipExportTests: XCTestCase {
    private func freshDefaults() -> UserDefaults {
        let name = "wave7.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func sampleStroke(offset: Float = 0) -> [InkSample] {
        [
            InkSample(x: 20 + offset, y: 30, pressure: 0.5, altitude: 1.0, azimuth: 0, tMs: 0),
            InkSample(x: 60 + offset, y: 50, pressure: 0.6, altitude: 1.0, azimuth: 0, tMs: 16),
            InkSample(x: 110 + offset, y: 80, pressure: 0.5, altitude: 1.0, azimuth: 0, tMs: 32),
        ]
    }

    private func makePDFDocument(pageCount: Int) -> PDFDocument {
        let doc = PDFDocument()
        let format = UIGraphicsPDFRendererFormat()
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 600)
        for index in 0..<pageCount {
            let data = UIGraphicsPDFRenderer(bounds: bounds, format: format).pdfData { ctx in
                ctx.beginPage()
                let text = "Sample PDF page \(index + 1)" as NSString
                text.draw(at: CGPoint(x: 40, y: 40), withAttributes: [.font: UIFont.systemFont(ofSize: 16)])
            }
            if let single = PDFDocument(data: data), let page = single.page(at: 0) {
                doc.insert(page, at: doc.pageCount)
            }
        }
        return doc
    }

    private func importStubPDF(named name: String, into library: StubLibraryBackend, pdf: PDFDocument) throws -> DocumentBackend {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        let data = try XCTUnwrap(pdf.dataRepresentation())
        try data.write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let entry = try library.importFile(at: url.path(percentEncoded: false), into: "")
        return try library.openDocument(entry.path)
    }

    // MARK: - 1. Flow 4: ePub More — Ink notes beside the text

    func testEpubInkMarginPersistsStrokesPerChapterInRealNotebook() throws {
        let library = StubLibraryBackend()
        let defaults = freshDefaults()
        let bookPath = "Books/Physics.epub"

        let controller = EpubInkMarginController(library: library, bookPath: bookPath, defaults: defaults)
        controller.selectChapter(href: "Text/ch01.xhtml#sec1", title: "1 · Motion")
        XCTAssertEqual(controller.currentChapterKey, "Text/ch01.xhtml")
        XCTAssertNotNil(controller.notebook)
        XCTAssertEqual(controller.strokes.count, 0)

        controller.commitStroke(points: sampleStroke(offset: 0))
        XCTAssertEqual(controller.strokes.count, 1)
        XCTAssertTrue(controller.canUndo)

        // Switching chapters opens a separate page in the same companion notebook.
        controller.selectChapter(href: "Text/ch02.xhtml", title: "2 · Energy")
        XCTAssertEqual(controller.currentChapterKey, "Text/ch02.xhtml")
        XCTAssertEqual(controller.strokes.count, 0)

        controller.commitStroke(points: sampleStroke(offset: 20))
        controller.commitStroke(points: sampleStroke(offset: 40))
        XCTAssertEqual(controller.strokes.count, 2)

        controller.undo()
        XCTAssertEqual(controller.strokes.count, 1)
        XCTAssertTrue(controller.canRedo)
        controller.redo()
        XCTAssertEqual(controller.strokes.count, 2)

        // Reopening with a brand-new controller reloads persisted chapter ink from the library notebook.
        let reopened = EpubInkMarginController(library: library, bookPath: bookPath, defaults: defaults)
        reopened.selectChapter(href: "Text/ch01.xhtml", title: "1 · Motion")
        XCTAssertEqual(reopened.strokes.count, 1)
        reopened.selectChapter(href: "Text/ch02.xhtml", title: "2 · Energy")
        XCTAssertEqual(reopened.strokes.count, 2)
    }

    // MARK: - 2. Flow 4: Another app's annotations — Take over & Ask again

    func testPDFExternalAnnotationsDetectedAndTakenOverIntoCore() throws {
        let library = StubLibraryBackend()
        let pdf = makePDFDocument(pageCount: 2)
        let docBackend = try importStubPDF(named: "Annotated.pdf", into: library, pdf: pdf)
        let page0 = try XCTUnwrap(pdf.page(at: 0))
        let page1 = try XCTUnwrap(pdf.page(at: 1))

        // Add external highlight, ink stroke, and an ignored link annotation on page 0.
        let highlight = PDFAnnotation(bounds: CGRect(x: 36, y: 520, width: 140, height: 22), forType: .highlight, withProperties: nil)
        highlight.color = UIColor.yellow
        highlight.contents = "Important definition"
        page0.addAnnotation(highlight)

        let inkAnn = PDFAnnotation(bounds: CGRect(x: 40, y: 400, width: 120, height: 60), forType: .ink, withProperties: nil)
        inkAnn.color = UIColor.blue
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 5, y: 5))
        path.addLine(to: CGPoint(x: 40, y: 20))
        path.addLine(to: CGPoint(x: 80, y: 45))
        inkAnn.add(path)
        page0.addAnnotation(inkAnn)

        let link = PDFAnnotation(bounds: CGRect(x: 10, y: 10, width: 50, height: 20), forType: .link, withProperties: nil)
        page0.addAnnotation(link)

        // Add another external underline on page 1.
        let underline = PDFAnnotation(bounds: CGRect(x: 40, y: 500, width: 100, height: 18), forType: .underline, withProperties: nil)
        underline.color = UIColor.green
        page1.addAnnotation(underline)

        // Links are excluded; only the 2 external annotations on page 0 are detected.
        XCTAssertEqual(PDFExternalAnnotationDetector.externalAnnotations(on: page0).count, 2)

        let model = PDFReaderModel(library: library, backend: docBackend, pdf: pdf)
        model.askAgainForExternalAnnotations = true
        model.inspectExternalAnnotations(onPage: 0)
        XCTAssertEqual(model.externalAnnotationPrompt, PDFExternalTakeoverPrompt(page: 0, count: 2))

        let takenOver = model.takeOverExternalAnnotations(onPage: 0)
        XCTAssertEqual(takenOver, 2)
        XCTAssertNil(model.externalAnnotationPrompt)
        XCTAssertEqual(model.externalTakeoverCompletedCount, 2)
        XCTAssertEqual(model.toast, L10n.tr("Annotations taken over. You can edit them here."))
        // Converted annotations are removed from PDFKit page (link remains) and stored in core.
        XCTAssertEqual(PDFExternalAnnotationDetector.externalAnnotations(on: page0).count, 0)
        XCTAssertEqual(page0.annotations.count, 1)
        XCTAssertEqual((try docBackend.highlights()).count, 1)
        XCTAssertEqual((try docBackend.openInkPage(0).strokes()).count, 1)

        // With askAgain == true, moving to page 1 prompts again.
        model.pageDidChange(to: 1)
        XCTAssertEqual(model.externalAnnotationPrompt, PDFExternalTakeoverPrompt(page: 1, count: 1))
    }

    func testPDFExternalAnnotationsRespectsAskAgainOff() throws {
        let library = StubLibraryBackend()
        let pdf = makePDFDocument(pageCount: 2)
        let docBackend = try importStubPDF(named: "Multi.pdf", into: library, pdf: pdf)
        for index in 0..<2 {
            let ann = PDFAnnotation(bounds: CGRect(x: 30, y: 500, width: 100, height: 20), forType: .highlight, withProperties: nil)
            ann.color = UIColor.yellow
            pdf.page(at: index)?.addAnnotation(ann)
        }

        let model = PDFReaderModel(library: library, backend: docBackend, pdf: pdf)
        model.askAgainForExternalAnnotations = false
        model.inspectExternalAnnotations(onPage: 0)
        XCTAssertNotNil(model.externalAnnotationPrompt)

        model.dismissExternalAnnotationPrompt()
        XCTAssertNil(model.externalAnnotationPrompt)

        // Moving to page 1 must not prompt again because "Ask again for other pages" was off.
        model.pageDidChange(to: 1)
        XCTAssertNil(model.externalAnnotationPrompt)
    }

    // MARK: - 3. Flow 13: Picture in Picture for a video

    func testVideoPiPFallbackWhenUnsupportedOnDevice() {
        let pip = VideoPiPController(isSupportedOverride: false)
        XCTAssertFalse(pip.isSupported)
        XCTAssertFalse(pip.isActive)
        XCTAssertNil(pip.unavailableMessage)

        let started = pip.togglePictureInPicture()
        XCTAssertFalse(started)
        XCTAssertEqual(pip.unavailableMessage, VideoPiPController.unsupportedFallbackMessage)

        pip.clearUnavailableMessage()
        XCTAssertNil(pip.unavailableMessage)
    }

    func testVideoPlaybackWiresPiPControllerAndDetachesCleanly() {
        let hostView = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 180))
        let dummyURL = URL(fileURLWithPath: "/tmp/nonexistent-study-video.mp4")
        let playback = VideoPlayback(
            objectID: "vid-1",
            url: dummyURL,
            frame: hostView.bounds,
            in: hostView,
            pipSupportedOverride: false
        )
        XCTAssertFalse(playback.pip.isSupported)
        XCTAssertFalse(playback.pip.startPictureInPicture())
        XCTAssertEqual(playback.pip.unavailableMessage, VideoPiPController.unsupportedFallbackMessage)
        playback.stop()
        XCTAssertNil(playback.layer.superlayer)
    }

    // MARK: - 4. Flow 2 & Flow 13: Notebook Export Sheet Completeness

    func testPageRangeParserParsesValidRangesAndRejectsInvalidOnes() {
        XCTAssertEqual(NotebookPageRangeParser.parse("1-3, 5", pageCount: 6), .success([0, 1, 2, 4]))
        XCTAssertEqual(NotebookPageRangeParser.parse("4, 2-3, 2", pageCount: 5), .success([1, 2, 3]))
        XCTAssertEqual(NotebookPageRangeParser.format([0, 1, 2, 4]), "1-3, 5")

        XCTAssertEqual(NotebookPageRangeParser.parse("", pageCount: 5), .failure(.empty))
        XCTAssertEqual(NotebookPageRangeParser.parse("1-7", pageCount: 5), .failure(.outOfBounds(7, max: 5)))
        XCTAssertEqual(NotebookPageRangeParser.parse("4-2", pageCount: 5), .failure(.reversedRange(4, 2)))
        XCTAssertEqual(NotebookPageRangeParser.parse("1, abc", pageCount: 5), .failure(.invalidSyntax))
    }

    func testExportSizeEstimatorUpdatesDynamicallyWithOptions() {
        var pdfOpts = NotebookExportOptions(format: .pdf)
        let basePDF = NotebookExportSizeEstimator.estimateBytes(
            options: pdfOpts, selectedPageCount: 2, totalPageCount: 4,
            visibleLayerCount: 1, hiddenLayerCount: 1, strokeCount: 40,
            recordingBytes: 500_000, namedVersionCount: 3
        )

        pdfOpts.includeHiddenLayers = true
        let withHidden = NotebookExportSizeEstimator.estimateBytes(
            options: pdfOpts, selectedPageCount: 2, totalPageCount: 4,
            visibleLayerCount: 1, hiddenLayerCount: 1, strokeCount: 40,
            recordingBytes: 500_000, namedVersionCount: 3
        )
        XCTAssertGreaterThan(withHidden, basePDF)

        pdfOpts.includePageTemplate = false
        pdfOpts.includeLinksAndBookmarks = false
        pdfOpts.includeRecognizedText = false
        pdfOpts.includeHiddenLayers = false
        let minimalPDF = NotebookExportSizeEstimator.estimateBytes(
            options: pdfOpts, selectedPageCount: 2, totalPageCount: 4,
            visibleLayerCount: 1, hiddenLayerCount: 1, strokeCount: 40,
            recordingBytes: 500_000, namedVersionCount: 3
        )
        XCTAssertLessThan(minimalPDF, basePDF)

        let pngTwoPages = NotebookExportSizeEstimator.estimateBytes(
            options: NotebookExportOptions(format: .images), selectedPageCount: 2, totalPageCount: 4,
            visibleLayerCount: 1, hiddenLayerCount: 0, strokeCount: 40,
            recordingBytes: 0, namedVersionCount: 0
        )
        let pngFourPages = NotebookExportSizeEstimator.estimateBytes(
            options: NotebookExportOptions(format: .images), selectedPageCount: 4, totalPageCount: 4,
            visibleLayerCount: 1, hiddenLayerCount: 0, strokeCount: 40,
            recordingBytes: 0, namedVersionCount: 0
        )
        XCTAssertGreaterThan(pngFourPages, pngTwoPages)

        var nbOpts = NotebookExportOptions(format: .notebook, includeRecordings: false, includeNamedVersions: false)
        let nbBase = NotebookExportSizeEstimator.estimateBytes(
            options: nbOpts, selectedPageCount: 4, totalPageCount: 4,
            visibleLayerCount: 1, hiddenLayerCount: 0, strokeCount: 40,
            recordingBytes: 1_000_000, namedVersionCount: 4
        )
        nbOpts.includeRecordings = true
        let nbWithAudio = NotebookExportSizeEstimator.estimateBytes(
            options: nbOpts, selectedPageCount: 4, totalPageCount: 4,
            visibleLayerCount: 1, hiddenLayerCount: 0, strokeCount: 40,
            recordingBytes: 1_000_000, namedVersionCount: 4
        )
        XCTAssertGreaterThan(nbWithAudio, nbBase)
        nbOpts.includeNamedVersions = true
        let nbWithHistory = NotebookExportSizeEstimator.estimateBytes(
            options: nbOpts, selectedPageCount: 4, totalPageCount: 4,
            visibleLayerCount: 1, hiddenLayerCount: 0, strokeCount: 40,
            recordingBytes: 1_000_000, namedVersionCount: 4
        )
        XCTAssertGreaterThan(nbWithHistory, nbWithAudio)
    }

    func testNotebookExportGeneratesPNGsAndInkArchiveWithOptions() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Chemistry")
        let model = try NotebookEditorModel(library: library, notebookID: item.id)
        model.addPage(template: "grid", position: .atEnd)
        model.addPage(template: "lined", position: .atEnd)
        let chosenIDs = [model.pages[0].id, model.pages[2].id]

        // 1) Images (one PNG per chosen page)
        let pngOptions = NotebookExportOptions(
            format: .images,
            pageScope: .custom,
            pageRangeText: "1, 3",
            includePageTemplate: true,
            includeHiddenLayers: true,
            includeTape: true
        )
        let pngURLs = try XCTUnwrap(model.exportNotebook(options: pngOptions, pageIDs: chosenIDs, layerIDs: []))
        XCTAssertEqual(pngURLs.count, 2)
        for url in pngURLs {
            let data = try Data(contentsOf: url)
            XCTAssertGreaterThan(data.count, 100)
            // Verify real PNG magic header: 89 50 4E 47
            XCTAssertEqual(Array(data.prefix(4)), [0x89, 0x50, 0x4E, 0x47])
        }

        // 2) Inkstead notebook (.ink) with Recordings + Named versions flags
        let inkOptions = NotebookExportOptions(
            format: .notebook,
            includeRecordings: true,
            includeNamedVersions: true
        )
        let inkURLs = try XCTUnwrap(model.exportNotebook(options: inkOptions, pageIDs: model.pages.map(\.id), layerIDs: []))
        XCTAssertEqual(inkURLs.count, 1)
        XCTAssertEqual(inkURLs[0].pathExtension, "ink")
        let manifestData = try Data(contentsOf: inkURLs[0])
        let manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: manifestData) as? [String: Any])
        XCTAssertEqual(manifest["format"] as? String, "inkstead.notebook")
        XCTAssertEqual(manifest["includeRecordings"] as? Bool, true)
        XCTAssertEqual(manifest["includeNamedVersions"] as? Bool, true)
        XCTAssertNotNil(manifest["recordings"])
        XCTAssertNotNil(manifest["namedVersions"])

        // 3) PDF export succeeds
        let pdfOptions = NotebookExportOptions(
            format: .pdf,
            pageScope: .all,
            includePageTemplate: true,
            includeLinksAndBookmarks: true,
            includeRecognizedText: true,
            includeHiddenLayers: false,
            includeTape: true
        )
        let pdfURLs = try XCTUnwrap(model.exportNotebook(options: pdfOptions, pageIDs: chosenIDs, layerIDs: []))
        XCTAssertEqual(pdfURLs.count, 1)
        XCTAssertEqual(pdfURLs[0].pathExtension, "pdf")
    }
}
