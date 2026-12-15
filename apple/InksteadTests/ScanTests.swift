// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import UIKit
import XCTest
@testable import Inkstead

/// Flow 10, scanning: the page order, the crop and its corners, what each
/// save destination does, and the words of the text recognition; with the
/// core, a saved scan that the core reads and finds.
@MainActor
final class ScanTests: XCTestCase {
    // MARK: Pages

    func testMovingAPageKeepsTheOthersInOrder() {
        XCTAssertEqual(ScanRules.move([1, 2, 3, 4], from: 0, to: 2), [2, 3, 1, 4])
        XCTAssertEqual(ScanRules.move([1, 2, 3, 4], from: 3, to: 0), [4, 1, 2, 3])
        XCTAssertEqual(ScanRules.move([1, 2, 3], from: 1, to: 1), [1, 2, 3])
        XCTAssertEqual(ScanRules.move([1, 2, 3], from: 0, to: 5), [1, 2, 3], "off the end does nothing")
    }

    func testRotateTurnsAQuarterLeft() {
        XCTAssertEqual(ScanRules.rotatedLeft(0), 3)
        XCTAssertEqual(ScanRules.rotatedLeft(3), 2)
        XCTAssertEqual(ScanRules.pageSize(quad: .whole, photo: CGSize(width: 300, height: 400), turns: 1), CGSize(width: 400, height: 300))
    }

    // MARK: Crop

    func testCornersStayOnThePhotoAndCrossedCornersAreRefused() {
        let moved = ScanQuad.whole.moving(0, to: CGPoint(x: -0.2, y: 0.1))
        XCTAssertEqual(moved.points[0], CGPoint(x: 0, y: 0.1))
        XCTAssertTrue(moved.isConvex)
        // The top left corner dragged past the bottom right one.
        XCTAssertFalse(ScanQuad.whole.moving(0, to: CGPoint(x: 1, y: 1)).isConvex)
        XCTAssertFalse(ScanQuad.whole.moving(1, to: CGPoint(x: 0, y: 0.9)).moving(3, to: CGPoint(x: 1, y: 0.1)).isConvex)
    }

    func testTheStraightenedPageTakesTheLongerOfOppositeEdges() {
        // A page photographed at a slant: wider at the bottom.
        let quad = ScanQuad(points: [CGPoint(x: 0.2, y: 0.1), CGPoint(x: 0.7, y: 0.1), CGPoint(x: 0.9, y: 0.9), CGPoint(x: 0.1, y: 0.9)])
        let size = quad.outputSize(in: CGSize(width: 1000, height: 1000))
        XCTAssertEqual(size.width, 800)
        XCTAssertEqual(size.height, (hypot(200, 800) as CGFloat).rounded())
    }

    func testCropPointsGoBetweenTheStageAndThePhoto() {
        let fit = ScanCropGeometry.fit(CGSize(width: 1500, height: 2000), in: CGSize(width: 900, height: 600))
        XCTAssertEqual(fit, CGRect(x: 225, y: 0, width: 450, height: 600))
        let point = CGPoint(x: 0.25, y: 0.75)
        let back = ScanCropGeometry.toPhoto(ScanCropGeometry.toView(point, in: fit), in: fit)
        XCTAssertEqual(back.x, point.x, accuracy: 1e-9)
        XCTAssertEqual(back.y, point.y, accuracy: 1e-9)
    }

    func testEdgesAreFoundOnASamplePhoto() throws {
        let photo = try XCTUnwrap(ScanSamples.photos().first)
        let quad = try XCTUnwrap(ScanImaging.findEdges(photo), "Vision found no page")
        XCTAssertTrue(quad.isConvex)
        XCTAssertFalse(quad.isWhole)
        // The paper is 1100 of 1500 wide, give or take the tilt.
        let size = quad.outputSize(in: CGSize(width: 1500, height: 2000))
        XCTAssertEqual(size.width, 1100, accuracy: 60)
        let page = ScanPage(photo: photo, found: quad)
        let image = try XCTUnwrap(ScanImaging.render(page))
        XCTAssertEqual(image.size.width / image.size.height, 1100 / 1556, accuracy: 0.05)
    }

    // MARK: Saving

    func testEachDestinationSaysWhereTheScanGoes() {
        TestLanguage.pinEnglish(for: self)
        var plan = ScanSavePlan(destination: .pdf, name: "Lab 4 worksheet", folder: "School", notebook: nil, notePath: nil, pages: 4)
        XCTAssertEqual(plan.pathLine, "School/Lab 4 worksheet.pdf")
        XCTAssertEqual(plan.buttonTitle, "Save PDF")
        XCTAssertEqual(plan.fileName, "Lab 4 worksheet.pdf")
        XCTAssertNil(plan.problem)
        XCTAssertTrue(plan.makesPDF)

        plan.destination = .notebook
        XCTAssertEqual(plan.pathLine, "School/Lab 4 worksheet.ink")
        XCTAssertEqual(plan.buttonTitle, "Create notebook")
        XCTAssertFalse(plan.makesPDF)
        plan.notebook = (id: "b-1", title: "Physics lab", after: 47)
        XCTAssertEqual(plan.pathLine, "Pages 49 to 52 of Physics lab")
        XCTAssertEqual(plan.buttonTitle, "Add 4 pages to Physics lab")

        plan = ScanSavePlan(destination: .attachment, name: "Lab 4 worksheet", folder: "School", notebook: nil, notePath: nil, pages: 4)
        XCTAssertEqual(plan.problem, "Pick the note it goes in")
        plan.notePath = "Physics/Lab notes/Lab 4: the pendulum.md"
        XCTAssertNil(plan.problem)
        XCTAssertEqual(plan.targetFolder, "Physics/Lab notes")
        XCTAssertEqual(plan.buttonTitle, "Attach to note")

        plan.name = "  "
        XCTAssertEqual(plan.problem, "Give the scan a name first")
        XCTAssertEqual(ScanRules.pathLine(folder: "", name: "a/b", destination: .pdf), "a/b.pdf")
        XCTAssertEqual(ScanRules.fileName(" ../a/b: c "), "-a-b- c")
    }

    func testTheAttachmentGoesAtTheEndOfTheNoteOnALineOfItsOwn() {
        XCTAssertEqual(ScanSavePlan.appending("![[Lab.pdf]]", to: "# Lab\n\nText"), "# Lab\n\nText\n\n![[Lab.pdf]]\n")
        XCTAssertEqual(ScanSavePlan.appending("![[Lab.pdf]]", to: "# Lab\n"), "# Lab\n\n![[Lab.pdf]]\n")
        XCTAssertEqual(ScanSavePlan.appending("![[Lab.pdf]]", to: ""), "![[Lab.pdf]]\n")
    }

    #if canImport(InksteadCore)
    /// C5: "Automatic" asks with the device region ("nl-US"); the reader's own tag of that language is used.
    func testRecognitionLanguagesMatchByLanguage() {
        let supported = ["en-US", "fr-FR", "nl-NL", "ar-SA"]
        XCTAssertEqual(VisionTextReader.matching(["nl-US", "en-US"], supported: supported), ["nl-NL", "en-US"])
        XCTAssertEqual(VisionTextReader.matching(["ar-NL", "en-GB"], supported: supported), ["ar-SA", "en-US"])
        XCTAssertEqual(VisionTextReader.matching(["ar-SA"], supported: ["en-US"]), [])
    }
    #endif

    func testTheReviewAndSaveLinesReadAsThePrototype() {
        TestLanguage.pinEnglish(for: self)
        // C8: the count only.
        XCTAssertEqual(ScanRules.reviewLine(pages: 4), "4 pages")
        XCTAssertEqual(ScanRules.reviewLine(pages: 1), "1 page")
        XCTAssertEqual(ScanRules.reviewLine(pages: 0), "No pages")
        // Its own locale: the simulator's region decides the decimal mark otherwise.
        XCTAssertEqual(ScanRules.sizeLine(pages: 4, bytes: 2_400_000, locale: Locale(identifier: "en_US")), "4 pages, 2.4 MB")
        XCTAssertEqual(ScanRules.seconds(pages: 4), 20)
        XCTAssertEqual(ScanSaver.fit(CGSize(width: 100, height: 200), in: CGSize(width: 600, height: 600)), CGRect(x: 150, y: 0, width: 300, height: 600))
        XCTAssertEqual(ScanRules.pdfPageSize(for: CGSize(width: 1000, height: 1414)).height, 842)
    }

    // MARK: Recognizing

    func testTheProgressReadsAsTheResultBoards() {
        TestLanguage.pinEnglish(for: self)
        XCTAssertEqual(ScanRules.ocrTitle(done: 1, total: 4, paused: false), "Recognizing text · page 2 of 4")
        XCTAssertEqual(ScanRules.ocrTitle(done: 1, total: 4, paused: true), "Paused · 1 of 4 pages ready")
        XCTAssertEqual(ScanRules.ocrNote(done: 0), "Keep reading or writing. Pages are ready one by one.")
        XCTAssertEqual(ScanRules.ocrNote(done: 2), "2 pages ready to search. Keep reading or writing.")
        XCTAssertEqual(ScanRules.ocrFraction(done: 1, total: 4, paused: false), 0.375)
        XCTAssertEqual(ScanRules.ocrFraction(done: 4, total: 4, paused: false), 1)
        XCTAssertTrue(ScanRules.looksScanned(pageTexts: ["", " \n"]))
        XCTAssertFalse(ScanRules.looksScanned(pageTexts: ["", "Chapter 1"]))
        XCTAssertFalse(ScanRules.looksScanned(pageTexts: []))
    }

    func testRecognizedLinesAreFoundAndMarked() {
        let lines = [0: [ScanWord(text: "Lab 4: the pendulum", rect: CGRect(x: 10, y: 10, width: 200, height: 20))],
                     2: [ScanWord(text: "Pendulums swing", rect: CGRect(x: 10, y: 40, width: 150, height: 20))]]
        let hits = DocumentOCR.hits("PENDULUM", in: lines)
        XCTAssertEqual(hits.map(\.page), [0, 2])
        XCTAssertEqual(ScanSnippet.mark("pendulum", in: "Lab 4: the Pendulum"), "Lab 4: the \u{2}Pendulum\u{3}")
    }

    /// A search that read a page before it was recognized must not put its empty lines back once the page is
    /// recognized and forgotten (the race behind "the scan's words are not found").
    func testAReadFromBeforeARecognitionIsNotKept() {
        let cache = ScanWordCache()
        let line = ScanWord(text: "Results", rect: CGRect(x: 0, y: 0, width: 10, height: 10))
        // The search's read: the page is recognized (and forgotten) while it reads the old, empty lines.
        let stale = cache.words(page: 0) {
            cache.forget(page: 0)
            return []
        }
        XCTAssertEqual(stale, [])
        XCTAssertEqual(cache.words(page: 0) { [line] }, [line], "the empty read from before the recognition was kept")
        // Without a recognition in between, a read is kept.
        XCTAssertEqual(cache.words(page: 0) { [] }, [line])
    }

    // MARK: With the core

    /// The sample pages saved as a PDF through the core's import, read by
    /// the core's OCR one page at a time, and found by search.
    func testASavedScanIsRecognizedAndFound() throws {
        try XCTSkipUnless(CoreBridge.isLinked, "needs the core")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-scan-\(UUID().uuidString)", isDirectory: true)
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-scan-index-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: cache)
        }
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        _ = try library.attachIndex(cacheDir: cache.path(percentEncoded: false))
        let school = try library.createFolder(in: "", name: "School")
        let pages = ScanSamples.photos().prefix(2).map { ScanPage(photo: $0, found: ScanImaging.findEdges($0)) }
        let plan = ScanSavePlan(destination: .pdf, name: "Lab 4 worksheet", folder: school.path, notebook: nil, notePath: nil, pages: pages.count)
        guard case .pdf(let entry) = try ScanSaver.save(pages, plan: plan, library: library) else { return XCTFail("no PDF") }
        XCTAssertEqual(entry.path, "School/Lab 4 worksheet.pdf")

        let ocr = try XCTUnwrap(library as? ScanTextBackend)
        let url = try XCTUnwrap(library.fileURL(for: entry.path))
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        XCTAssertEqual(pdf.pageCount, 2)
        XCTAssertTrue(ScanRules.looksScanned(pageTexts: (0..<2).map { pdf.page(at: $0)?.string ?? "" }))
        XCTAssertEqual(try ocr.ocrPlan(path: entry.path, pageCount: 2, openPage: 1, textLayer: []), [1, 0], "the open page first")
        let page = try XCTUnwrap(pdf.page(at: 0))
        let image = try XCTUnwrap(DocumentOCR.grayImage(page))
        XCTAssertGreaterThan(try ocr.ocrPage(path: entry.path, page: 0, size: page.bounds(for: .mediaBox).size, image: image, languages: ["en-US"]), 0)
        let progress = try ocr.ocrProgress(path: entry.path, pageCount: 2, textLayer: [])
        XCTAssertEqual(progress.done, 1)
        XCTAssertEqual(progress.total, 2)
        let words = ocr.ocrWords(path: entry.path, page: 0)
        XCTAssertTrue(words.contains { $0.text.localizedCaseInsensitiveContains("pendulum") }, "\(words.map(\.text))")
        // The words sit on the page, in its points.
        XCTAssertTrue(words.allSatisfy { page.bounds(for: .mediaBox).insetBy(dx: -1, dy: -1).contains($0.rect) })

        (library as? SourceSearchBackend)?.refreshSearchSources(entry.path)
        let hits = try XCTUnwrap(library as? SourceSearchBackend).searchAll("pendulum", limit: 20).hits
        XCTAssertTrue(hits.contains { $0.source == .scan && $0.path == entry.path }, "\(hits)")
    }

    /// Notebook pages: one page per scan, the scan locked over it to write on.
    func testNotebookPagesCarryTheScan() throws {
        try XCTSkipUnless(CoreBridge.isLinked, "needs the core")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-scan-nb-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let pages = ScanSamples.photos().map { ScanPage(photo: $0, found: nil) }
        let plan = ScanSavePlan(destination: .notebook, name: "Lab scans", folder: "", notebook: nil, notePath: nil, pages: pages.count)
        guard case .notebook(let entry, _) = try ScanSaver.save(pages, plan: plan, library: library),
              let id = entry.notebookID else { return XCTFail("no notebook") }
        let notebook = try library.openNotebook(id: id)
        let infos = try notebook.pages()
        XCTAssertEqual(infos.count, 3, "the empty first page gave way")
        let objects = try XCTUnwrap(notebook.openPage(id: infos[0].id) as? CanvasPageBackend).objects()
        XCTAssertEqual(objects.count, 1)
        XCTAssertEqual(objects.first?.kind, .image)
    }

    // MARK: Sideways pages (Vision)

    #if canImport(InksteadCore)
    /// Vision's boxes for a picture read turned a quarter come back in the picture's own space.
    func testABoxReadSidewaysComesBackInThePicturesSpace() {
        // Shown turned clockwise, the picture's left column is the top strip.
        let top = CGRect(x: 0, y: 0.9, width: 1, height: 0.1) // Vision: bottom-left origin
        let right = VisionTextReader.pictureBox(top, orientation: .right)
        XCTAssertEqual(right.minX, 0, accuracy: 1e-9)
        XCTAssertEqual(right.width, 0.1, accuracy: 1e-9)
        XCTAssertEqual(right.height, 1, accuracy: 1e-9)
        // Shown turned anticlockwise, it is the picture's right column.
        let left = VisionTextReader.pictureBox(top, orientation: .left)
        XCTAssertEqual(left.minX, 0.9, accuracy: 1e-9)
        XCTAssertEqual(left.width, 0.1, accuracy: 1e-9)
        // Upright, only the origin moves to the top left.
        let up = VisionTextReader.pictureBox(CGRect(x: 0.2, y: 0.7, width: 0.3, height: 0.1), orientation: .up)
        XCTAssertEqual(up.minY, 0.2, accuracy: 1e-9)
        XCTAssertEqual(up.minX, 0.2, accuracy: 1e-9)
    }

    /// A printed page turned a quarter left (as the scan review's Rotate leaves an upright page) is still read.
    func testAPrintedPageTurnedSidewaysIsRead() throws {
        let size = CGSize(width: 1100, height: 1556)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            ("Results" as NSString).draw(at: CGPoint(x: 90, y: 110), withAttributes: [.font: UIFont.systemFont(ofSize: 64, weight: .bold)])
            ("The period grows with the length." as NSString).draw(at: CGPoint(x: 90, y: 260), withAttributes: [.font: UIFont.systemFont(ofSize: 44)])
        }
        // A quarter turn left: the text runs from the bottom up.
        let turnedSize = CGSize(width: size.height, height: size.width)
        let turned = UIGraphicsImageRenderer(size: turnedSize, format: format).image { context in
            context.cgContext.translateBy(x: 0, y: turnedSize.height)
            context.cgContext.rotate(by: -.pi / 2)
            upright.draw(at: .zero)
        }
        let image = try XCTUnwrap(turned.cgImage)
        let lines = try VisionTextReader.readLines(image, langs: ["en-US"], printed: true)
        XCTAssertTrue(lines.contains { $0.text.localizedCaseInsensitiveContains("Results") }, "\(lines.map(\.text))")
    }
    #endif
}
