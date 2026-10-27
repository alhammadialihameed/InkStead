// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import XCTest
@testable import Inkstead

/// The M3 helpers and the stub's documents: coordinates, snippets, file
/// names, and a fake PDF that keeps highlights, margins and ink per path.
final class DocumentTests: XCTestCase {
    // MARK: Page space

    func testPageSpaceRoundTripsAtEveryRotation() {
        let crop = CGRect(x: 10, y: 20, width: 400, height: 600)
        let points = [CGPoint(x: 10, y: 20), CGPoint(x: 410, y: 620), CGPoint(x: 123.5, y: 456.25)]
        for rotation in [0, 90, 180, 270, -90, 450] {
            let space = PageSpace(crop: crop, rotation: rotation)
            for p in points {
                let back = space.toPage(space.toVisible(p))
                XCTAssertEqual(back.x, p.x, accuracy: 0.001, "rotation \(rotation)")
                XCTAssertEqual(back.y, p.y, accuracy: 0.001, "rotation \(rotation)")
            }
        }
    }

    func testPageSpaceIsTopLeftYDown() {
        let space = PageSpace(crop: CGRect(x: 0, y: 0, width: 595, height: 842), rotation: 0)
        // PDFKit's top left corner is (0, 842); in document space it is the origin.
        XCTAssertEqual(space.toVisible(CGPoint(x: 0, y: 842)), .zero)
        let rect = space.toVisible(CGRect(x: 100, y: 700, width: 50, height: 20))
        XCTAssertEqual(rect, CGRect(x: 100, y: 122, width: 50, height: 20))
    }

    func testRotatedPageSwapsVisibleSize() {
        let space = PageSpace(crop: CGRect(x: 0, y: 0, width: 595, height: 842), rotation: 90)
        XCTAssertEqual(space.visibleSize, CGSize(width: 842, height: 595))
        XCTAssertEqual(PageSpace(crop: .zero, rotation: 450).rotation, 90)
    }

    // MARK: Helpers

    func testSnippetParts() {
        let parts = DocSnippet.parts("before \u{2}match\u{3} after")
        XCTAssertEqual(parts.map(\.text), ["before ", "match", " after"])
        XCTAssertEqual(parts.map(\.isMatch), [false, true, false])
        XCTAssertEqual(DocSnippet.plain("a \u{2}b\u{3} c"), "a b c")
    }

    func testDocumentKindFromFileName() {
        XCTAssertEqual(DocumentKind(fileName: "Books/Novel.EPUB"), .epub)
        XCTAssertEqual(DocumentKind(fileName: "Paper.pdf"), .pdf)
        XCTAssertNil(DocumentKind(fileName: "pdf"))
        XCTAssertNil(DocumentKind(fileName: "Paper.pdf.md"))
        XCTAssertNil(DocumentKind(fileName: ".pdf"))
    }

    func testWebPageTitleAndFileName() {
        let html = "<html><head><title> Cats &amp; dogs: a story </title></head></html>"
        XCTAssertEqual(WebPageTitle.from(html: html), "Cats & dogs: a story")
        XCTAssertEqual(WebPageTitle.fileName(for: "Cats & dogs: a/story"), "Cats & dogs a story")
        XCTAssertEqual(WebPageTitle.fileName(for: "..."), "Web page")
        XCTAssertNil(WebPageTitle.from(html: "<p>No title</p>"))
    }

    func testWebAddressNormalization() {
        XCTAssertEqual(DocumentImporter.normalizedURL("example.org/a")?.absoluteString, "https://example.org/a")
        XCTAssertEqual(DocumentImporter.normalizedURL(" http://example.org ")?.absoluteString, "http://example.org")
        XCTAssertNil(DocumentImporter.normalizedURL("not a url"))
        XCTAssertNil(DocumentImporter.normalizedURL("file:///etc/hosts"))
        XCTAssertNil(DocumentImporter.normalizedURL("localhost"))
    }

    func testExcerptScaleIsCapped() {
        XCTAssertEqual(DocumentUnits.excerptScale(for: CGRect(x: 0, y: 0, width: 100, height: 100)), 300 / 72, accuracy: 0.0001)
        let big = CGRect(x: 0, y: 0, width: 1200, height: 300)
        XCTAssertEqual(DocumentUnits.excerptScale(for: big) * 1200, 2400, accuracy: 0.01)
        XCTAssertEqual(DocumentUnits.marginWidth(share: 1, pageWidth: 5000), 2000)
    }

    func testHighlightPaletteHasFiveColors() {
        XCTAssertEqual(HighlightPalette.all.count, 5)
        XCTAssertEqual(Set(HighlightPalette.all.map(\.hex)).count, 5)
        XCTAssertNotNil(HighlightPalette.entry(for: HighlightPalette.defaultHex))
    }

    // MARK: Stub documents

    private func stubPDF(_ name: String) throws -> (StubLibraryBackend, LibraryEntry) {
        let library = StubLibraryBackend()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try StubPDF.blankDocument().write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let entry = try library.importFile(at: url.path(percentEncoded: false), into: "")
        return (library, entry)
    }

    func testStubBlankDocumentHasThreePages() throws {
        let document = try XCTUnwrap(PDFDocument(data: StubPDF.blankDocument()))
        XCTAssertEqual(document.pageCount, StubPDF.pageCount)
        XCTAssertEqual(StubPDF.pageCount, 3)
    }

    func testStubDocumentKeepsHighlightsAndMargins() throws {
        let name = "Stub \(UUID().uuidString.prefix(8)).pdf"
        let (library, entry) = try stubPDF(name)
        let documents = try XCTUnwrap((library as LibraryBackend).documents)
        let document = try documents.openDocument(entry.path)
        XCTAssertEqual(document.kind(), .pdf)
        XCTAssertEqual(document.pageCount(), 3)

        let added = try document.addHighlight(
            page: 1, rects: [CGRect(x: 10, y: 10, width: 100, height: 12)], cfi: nil,
            quote: "quoted text", color: HighlightPalette.defaultHex, note: "remember this"
        )
        try document.setMargin(0, width: 240)
        try document.updateHighlight(id: added.id, color: added.color, note: "changed")

        let reopened = try documents.openDocument(entry.path)
        XCTAssertEqual(try reopened.highlights().map(\.note), ["changed"])
        XCTAssertEqual(reopened.margin(0), 240)
        XCTAssertEqual(try reopened.search("quoted", limit: 10).first?.page, 1)

        try reopened.deleteHighlight(id: added.id)
        XCTAssertTrue(try reopened.highlights().isEmpty)
        try reopened.setMargin(0, width: 0)
        XCTAssertEqual(reopened.margin(0), 0)
    }

    /// A colour-only change keeps a note another device wrote since the
    /// reader loaded the highlight, and a note-only change keeps its colour.
    func testHighlightColourChangeKeepsRemoteNote() throws {
        let (library, entry) = try stubPDF("Remote \(UUID().uuidString.prefix(8)).pdf")
        let document = try XCTUnwrap((library as LibraryBackend).documents).openDocument(entry.path)
        let loaded = try document.addHighlight(
            page: 0, rects: [CGRect(x: 1, y: 1, width: 50, height: 10)], cfi: nil,
            quote: "q", color: HighlightPalette.defaultHex, note: "first"
        )
        // Another device changes the note; the reader still holds `loaded`.
        try document.updateHighlight(id: loaded.id, color: loaded.color, note: "from the tablet")
        XCTAssertEqual(document.currentHighlight(id: loaded.id)?.note, "from the tablet")

        try document.updateHighlight(id: loaded.id, color: "#3B82F6", note: nil, fallback: loaded)
        var now = try XCTUnwrap(document.currentHighlight(id: loaded.id))
        XCTAssertEqual(now.note, "from the tablet")
        XCTAssertEqual(now.color, "#3B82F6")

        // And the other way: the colour changed elsewhere, the note here.
        try document.updateHighlight(id: loaded.id, color: "#22C55E", note: now.note)
        try document.updateHighlight(id: loaded.id, color: nil, note: "mine", fallback: loaded)
        now = try XCTUnwrap(document.currentHighlight(id: loaded.id))
        XCTAssertEqual(now.color, "#22C55E")
        XCTAssertEqual(now.note, "mine")
        XCTAssertNil(document.currentHighlight(id: "gone"))
    }

    func testStubInkPagePerPDFPage() throws {
        let (library, entry) = try stubPDF("Ink \(UUID().uuidString.prefix(8)).pdf")
        let document = try XCTUnwrap((library as LibraryBackend).documents).openDocument(entry.path)
        let first = try document.openInkPage(0)
        let again = try document.openInkPage(0)
        XCTAssertEqual(try first.summary().id, try again.summary().id)
        XCTAssertNotEqual(try document.openInkPage(2).summary().id, try first.summary().id)
        XCTAssertThrowsError(try document.openInkPage(3))
    }

    func testStubWebPageImport() throws {
        let library = StubLibraryBackend()
        let html = "<html><head><title>Saved article</title></head><body>Text</body></html>"
        let entry = try library.importWebPage(url: "https://example.org/a", html: html, into: "")
        XCTAssertEqual(entry.name, "Saved article.pdf")
    }
}
