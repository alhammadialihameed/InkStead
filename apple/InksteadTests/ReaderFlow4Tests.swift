// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import PDFKit
import XCTest
@testable import Inkstead

/// The PDF reader against flow 4 again: pulling the page edge (Margin A2),
/// the excerpt pen's loop (A3), the excerpt collection (A4) and the lasso
/// in the pen tray (Read A1).
@MainActor
final class ReaderFlow4Tests: XCTestCase {
    func testResizeKeepsTheZoomedPagePointUnderTheCenter() async throws {
        let model = try stubReader()
        let reader = PDFReaderContainer(model: model, startPage: 0)
        let view = reader.pdfView
        let page = try XCTUnwrap(model.pdf.page(at: 0))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 900, height: 900))
        window.addSubview(reader)
        window.isHidden = false
        defer { window.isHidden = true }
        func resize(_ width: CGFloat, _ height: CGFloat) async throws {
            reader.frame = CGRect(x: 0, y: 0, width: width, height: height)
            reader.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(400))
            XCTAssertEqual(reader.visiblePageIndex(), 0)
        }
        try await resize(780, 640)
        try await resize(430, 640)
        XCTAssertEqual(view.scaleFactor, view.scaleFactorForSizeToFit, accuracy: 0.01)
        try await resize(780, 500)
        XCTAssertGreaterThanOrEqual(view.convert(page.bounds(for: view.displayBox), from: page).minY, 0)
        try await resize(430, 640)
        view.autoScales = false
        view.scaleFactor = 2 * view.scaleFactorForSizeToFit
        view.layoutIfNeeded()
        let scroll = try XCTUnwrap(view.firstSubview(of: UIScrollView.self))
        let before = scroll.contentOffset
        let inset = scroll.contentInset
        reader.setInspectorInset(LumenTrayLayout.inspectorScrollRoom(floating: true, direction: .leftToRight))
        XCTAssertEqual(scroll.contentOffset, before)
        XCTAssertGreaterThan(scroll.contentInset.right - inset.right, 340)
        reader.setInspectorInset(.zero)
        XCTAssertEqual(scroll.contentInset, inset)
        XCTAssertEqual(scroll.contentOffset, before)
        scroll.contentOffset = CGPoint(x: 120, y: 220)
        func center() -> CGPoint {
            view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: page)
        }
        let point = center()
        try await resize(780, 500)
        XCTAssertEqual(view.scaleFactor, 2 * view.scaleFactorForSizeToFit, accuracy: 0.01)
        XCTAssertEqual(center().x, point.x, accuracy: 2)
        XCTAssertEqual(center().y, point.y, accuracy: 2)
    }

    // MARK: Margin A2: the width follows the finger

    func testPullAddsTheFingersDistanceAsAShareOfThePage() {
        // 240 points on a page 600 points wide on screen: 40 %.
        XCTAssertEqual(MarginPull.share(start: 0, translation: 240, pageWidthOnScreen: 600), 0.4, accuracy: 0.0001)
        // From a margin of 35 %, back by 90 points: 20 %.
        XCTAssertEqual(MarginPull.share(start: 0.35, translation: -90, pageWidthOnScreen: 600), 0.2, accuracy: 0.0001)
    }

    func testPullStaysBetweenNothingAndJustOverHalfThePage() {
        XCTAssertEqual(MarginPull.share(start: 0.2, translation: -500, pageWidthOnScreen: 600), 0)
        XCTAssertEqual(MarginPull.share(start: 0.2, translation: 900, pageWidthOnScreen: 600), MarginPull.maxShare)
        XCTAssertEqual(MarginPull.share(start: 0.3, translation: 50, pageWidthOnScreen: 0), 0.3)
    }

    func testReleaseKeepsATenthOrMoreInSteps() {
        // Steps of a sixtieth: 243 points of 600 land on 240.
        XCTAssertEqual(MarginPull.committed(243.0 / 600) ?? 0, 0.4, accuracy: 0.0001)
        XCTAssertEqual(MarginPull.committed(0.1) ?? 0, 0.1, accuracy: 0.0001)
        XCTAssertNil(MarginPull.committed(0.09))
        XCTAssertNil(MarginPull.committed(0))
    }

    func testTipSaysTheWidthAndWhatLettingGoDoes() {
        XCTAssertEqual(MarginPull.percent(0.4), 40)
        XCTAssertEqual(MarginPull.percent(0.333), 33)
        XCTAssertEqual(DocumentUnits.percentLabel(0.333), L10n.number(33) + " %")
        XCTAssertTrue(MarginPull.willAdd(0.12))
        XCTAssertFalse(MarginPull.willAdd(0.05))
    }

    func testLettingGoAddsTheMarginOnEveryPageAndPullingBackRemovesIt() throws {
        let model = try stubReader()
        model.finishMarginPull(0.4)
        for page in 0..<model.pageCount {
            XCTAssertEqual(model.marginShare(page), 0.4, accuracy: 0.01)
        }
        XCTAssertEqual(model.toast, L10n.tr("Margin added on every page"))
        XCTAssertNil(model.marginPull)

        model.finishMarginPull(0.04)
        for page in 0..<model.pageCount {
            XCTAssertEqual(model.margin(page), 0)
        }
        XCTAssertEqual(model.toast, L10n.tr("Margin removed"))
    }

    // MARK: Margin A3: the loop

    func testLoopBoundsAreTheBoxAroundIt() {
        let loop = [CGPoint(x: 10, y: 20), CGPoint(x: 80, y: 15), CGPoint(x: 90, y: 60), CGPoint(x: 20, y: 70)]
        XCTAssertEqual(PenLoop.bounds(loop), CGRect(x: 10, y: 15, width: 80, height: 55))
        XCTAssertEqual(PenLoop.polygon(Array(loop.prefix(2))), [10, 20, 80, 15])
    }

    func testATapOrAStrokeIsNoLoop() {
        XCTAssertNil(PenLoop.bounds([CGPoint(x: 1, y: 1), CGPoint(x: 2, y: 2)]))
        let line = [CGPoint(x: 0, y: 10), CGPoint(x: 50, y: 11), CGPoint(x: 100, y: 12), CGPoint(x: 150, y: 12)]
        XCTAssertNil(PenLoop.bounds(line))
    }

    func testAnExcerptFromThePenCarriesItsLoop() {
        let loop = [CGPoint(x: 0, y: 0), CGPoint(x: 40, y: 0), CGPoint(x: 40, y: 40), CGPoint(x: 0, y: 40)]
        XCTAssertTrue(ExcerptArea(page: 0, rect: .zero, loop: loop).fromPen)
        XCTAssertFalse(ExcerptArea(page: 0, rect: .zero).fromPen)
    }

    // MARK: Margin A4: the collection

    func testCollectionReadsTheBlocksTheCoreWrites() {
        let note = """
        # Oscillations

        ![[_excerpts/Mechanics-p21-k01abcdef.png]]
        > The period does not depend
        > on the mass of the bob.
        > Source: [[Mechanics.pdf#page=21|Mechanics, p. 21]] ^k01abcdef

        My own line in between.

        ![[_excerpts/Mechanics-p22-k02.png]]
        > Source: [[Mechanics.pdf#page=22|Mechanics, p. 22]] ^k02

        ![[_excerpts/Waves-p3-k03.png]]
        > Source: [[Waves.pdf#page=3|Waves, p. 3]] ^k03
        """
        let collection = ExcerptCollection(markdown: note)
        XCTAssertEqual(collection.entries.count, 3)
        XCTAssertEqual(collection.sourceCount, 2)
        let first = collection.entries[0]
        XCTAssertEqual(first.id, "k01abcdef")
        XCTAssertEqual(first.image, "_excerpts/Mechanics-p21-k01abcdef.png")
        XCTAssertEqual(first.quote, "The period does not depend\non the mass of the bob.")
        XCTAssertEqual(first.source, "Mechanics.pdf")
        XCTAssertEqual(first.page, 20)
        XCTAssertEqual(first.label, "Mechanics, p. 21")
        XCTAssertEqual(collection.entries[1].quote, "")
        XCTAssertEqual(collection.entries[2].source, "Waves.pdf")
    }

    func testCollectionLeavesOtherQuotesAndLinksAlone() {
        let note = """
        > Just a quote of mine.
        > [[Elsewhere]]

        ![[picture.png]]
        Some text after a picture.
        > Source: [[Book.pdf]]
        """
        XCTAssertTrue(ExcerptCollection(markdown: note).entries.isEmpty)
    }

    func testCollectionPictureIsFoundFromTheNotesFolder() {
        XCTAssertEqual(ExcerptCollection.imagePath("_excerpts/a.png", notePath: "Physics/Excerpts - Mechanics.md"), "Physics/_excerpts/a.png")
        XCTAssertEqual(ExcerptCollection.imagePath("_excerpts/a.png", notePath: "Excerpts - Mechanics.md"), "_excerpts/a.png")
    }

    func testAddToCollectionShowsUpInTheCollection() throws {
        let model = try stubReader()
        XCTAssertNil(model.existingCollectionPath())
        let area = ExcerptArea(page: 1, rect: CGRect(x: 20, y: 20, width: 120, height: 60))
        let path = try XCTUnwrap(model.collectionNotePath())
        XCTAssertNotNil(model.sendExcerpt(area, toNote: path))
        XCTAssertEqual(model.existingCollectionPath(), path)
        XCTAssertEqual(model.excerptRevision, 1)
        let collection = model.collection(at: path)
        XCTAssertEqual(collection.entries.count, 1)
        XCTAssertEqual(collection.entries.first?.page, 1)
        XCTAssertEqual(collection.entries.first?.source, LibraryPath.lastComponent(model.path))
    }

    // MARK: Read A1: the lasso

    func testLassoPicksTheStrokesInsideAndMovesThem() throws {
        let model = try stubReader()
        let style = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1.4)
        let points = (0..<10).map { InkSample(x: Float(100 + $0 * 5), y: 100, pressure: 0.5, altitude: -1, azimuth: .nan, tMs: UInt32($0 * 10)) }
        XCTAssertNotNil(model.commitStroke(page: 0, style: style, points: points))
        model.tool = .lasso

        let empty = [CGPoint(x: 300, y: 300), CGPoint(x: 400, y: 300), CGPoint(x: 400, y: 400), CGPoint(x: 300, y: 400)]
        model.lasso(page: 0, loop: empty)
        XCTAssertNil(model.lassoSelection)

        let around = [CGPoint(x: 80, y: 80), CGPoint(x: 200, y: 80), CGPoint(x: 200, y: 130), CGPoint(x: 80, y: 130)]
        model.lasso(page: 0, loop: around)
        let selection = try XCTUnwrap(model.lassoSelection)
        XCTAssertEqual(selection.ids.count, 1)
        XCTAssertEqual(selection.page, 0)

        XCTAssertNotNil(model.moveLasso(by: CGSize(width: 0, height: 50)))
        let moved = try XCTUnwrap(model.lassoSelection)
        XCTAssertEqual(moved.bounds.minY, selection.bounds.minY + 50, accuracy: 0.5)
        XCTAssertTrue(model.canUndo)

        // Another tool lets go of the selection.
        model.tool = .select
        XCTAssertNil(model.lassoSelection)
    }

    func testPDFPageTurnSwitchesBetweenContinuousScrollAndSinglePages() throws {
        let model = try stubReader()
        let reader = PDFReaderContainer(model: model, startPage: 0)
        XCTAssertEqual(reader.pdfView.displayMode, .singlePageContinuous)
        XCTAssertEqual(reader.pdfView.displayDirection, .vertical)
        reader.applyPreferences(pageTurn: .pages, onTwoFingerTap: nil)
        XCTAssertEqual(reader.pdfView.displayMode, .singlePage)
        XCTAssertEqual(reader.pdfView.displayDirection, .horizontal)
        reader.applyPreferences(pageTurn: .scroll, onTwoFingerTap: nil)
        XCTAssertEqual(reader.pdfView.displayMode, .singlePageContinuous)
        XCTAssertEqual(reader.pdfView.displayDirection, .vertical)
    }

    // MARK: Helpers

    private func stubReader() throws -> PDFReaderModel {
        let library = StubLibraryBackend()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = dir.appendingPathComponent("Reader \(UUID().uuidString.prefix(6)).pdf")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try StubPDF.blankDocument().write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let entry = try library.importFile(at: url.path(percentEncoded: false), into: "")
        let backend = try XCTUnwrap((library as LibraryBackend).documents).openDocument(entry.path)
        let pdf = try XCTUnwrap(PDFDocument(data: StubPDF.blankDocument()))
        return PDFReaderModel(library: library, backend: backend, pdf: pdf)
    }
}
