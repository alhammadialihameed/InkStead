// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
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

    func testTheReviewAndSaveLinesReadAsThePrototype() {
        XCTAssertEqual(ScanRules.reviewLine(pages: 4, destination: .pdf, folder: "School", notebook: nil), "4 pages · New PDF in School")
        XCTAssertEqual(ScanRules.reviewLine(pages: 1, destination: .notebook, folder: "", notebook: "Physics lab"), "1 page · Into Physics lab")
        // Its own locale: the simulator's region decides the decimal mark otherwise.
        XCTAssertEqual(ScanRules.sizeLine(pages: 4, bytes: 2_400_000, locale: Locale(identifier: "en_US")), "4 pages, 2.4 MB")
        XCTAssertEqual(ScanRules.seconds(pages: 4), 20)
        XCTAssertEqual(ScanSaver.fit(CGSize(width: 100, height: 200), in: CGSize(width: 600, height: 600)), CGRect(x: 150, y: 0, width: 300, height: 600))
        XCTAssertEqual(ScanRules.pdfPageSize(for: CGSize(width: 1000, height: 1414)).height, 842)
    }

    // MARK: Recognizing

    func testTheProgressReadsAsTheResultBoards() {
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
}
