// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import XCTest
@testable import Inkstead

/// Document fixes: where a PDF the app made came from (item 12), the page
/// width following the sidebar (14a), and the extra margin on rotated
/// pages (item 10).
final class DocumentFixesTests: XCTestCase {
    // MARK: Item 12: document meta

    func testSavedIsUTCWithoutFractions() {
        let date = Date(timeIntervalSince1970: 1_793_008_800.75)  // 2026-10-26T10:00:00.75Z
        XCTAssertEqual(DocumentMeta.timestamp(date), "2026-10-26T10:00:00Z")
    }

    func testWebSaveRecordsAddressDateAuthorAndPublished() {
        let url = URL(string: "https://example.org/a?b=1")!
        let fields = DocumentMeta.webSave(
            url: url, saved: Date(timeIntervalSince1970: 1_793_008_800),
            page: WebPageMeta(author: "Ada Lovelace", published: "2026-10-01")
        )
        XCTAssertEqual(fields.map(\.key), ["source-url", "saved", "author", "published"])
        XCTAssertEqual(fields[0].value, "https://example.org/a?b=1")
        XCTAssertEqual(fields[1].value, "2026-10-26T10:00:00Z")
        XCTAssertEqual(fields[2].value, "Ada Lovelace")
    }

    func testWebSaveLeavesOutWhatThePageDoesNotSay() {
        let fields = DocumentMeta.webSave(url: URL(string: "https://example.org")!, saved: .now)
        XCTAssertEqual(fields.map(\.key), ["source-url", "saved"])
    }

    func testOfficeConversionNamesTheOriginalAndTheMethod() {
        XCTAssertEqual(DocumentMeta.officeConversion(original: "Report.docx"), [
            DocumentMeta.Field(key: "source-original", value: "Report.docx"),
            DocumentMeta.Field(key: "conversion-method", value: "webkit-print"),
        ])
    }

    func testPageMetaFromHTML() {
        let html = """
        <html><head>
        <meta charset="utf-8">
        <META NAME="Author" CONTENT="Grace Hopper">
        <meta property='article:published_time' content='2026-09-30T08:00:00Z'>
        <meta property="article:author" content="https://example.org/people/grace">
        </head></html>
        """
        let meta = WebPageMeta(html: html)
        XCTAssertEqual(meta.author, "Grace Hopper")
        XCTAssertEqual(meta.published, "2026-09-30T08:00:00Z")
    }

    func testPageMetaIgnoresProfileLinksAndEmptyValues() {
        let html = #"<meta property="article:author" content="https://example.org/me"><meta name="date" content=" ">"#
        XCTAssertEqual(WebPageMeta(html: html), WebPageMeta())
    }

    func testStubKeepsTheMeta() throws {
        let library = StubLibraryBackend()
        let entry = try library.createNote(in: "", title: "Page")
        try library.setDocumentMeta(entry.path, DocumentMeta.officeConversion(original: "Page.docx"))
        XCTAssertEqual(locked { library.syncState.documentMeta[entry.path]?["source-original"] }, "Page.docx")
    }

    // MARK: Item 14a: zoom follows the width

    func testZoomStaysRelativeToTheFittingWidth() {
        // 150 % of a 1.0 fit stays 150 % of the narrower 0.6 fit.
        XCTAssertEqual(PDFFit.rescaled(1.5, oldFit: 1.0, newFit: 0.6), 0.9, accuracy: 0.0001)
        XCTAssertEqual(PDFFit.rescaled(2, oldFit: 0, newFit: 1), 2)
    }

    // MARK: Item 10: extra margin on rotated pages

    func testMarginWidensTheSideThatShowsOnTheRight() {
        let landscape = CGRect(x: 0, y: 0, width: 841.89, height: 595.28)
        // /Rotate 90: the page's top shows on the right.
        XCTAssertEqual(MarginPDFPage.widened(landscape, by: 238, rotation: 90), CGRect(x: 0, y: 0, width: 841.89, height: 833.28))
        // /Rotate 270: its bottom.
        XCTAssertEqual(MarginPDFPage.widened(landscape, by: 238, rotation: 270), CGRect(x: 0, y: -238, width: 841.89, height: 833.28))
        // /Rotate 180: its left.
        XCTAssertEqual(MarginPDFPage.widened(landscape, by: 10, rotation: 180), CGRect(x: -10, y: 0, width: 851.89, height: 595.28))
        XCTAssertEqual(MarginPDFPage.widened(landscape, by: 10, rotation: 0), CGRect(x: 0, y: 0, width: 851.89, height: 595.28))
        XCTAssertEqual(MarginPDFPage.widened(landscape, by: 0, rotation: 90), landscape)
    }

    func testRotatedPageVisibleWidthGrowsByTheMargin() {
        let crop = MarginPDFPage.widened(CGRect(x: 0, y: 0, width: 841.89, height: 595.28), by: 238, rotation: 90)
        let size = PageSpace(crop: crop, rotation: 90).visibleSize
        XCTAssertEqual(size.width, 595.28 + 238, accuracy: 0.001)
        XCTAssertEqual(size.height, 841.89, accuracy: 0.001)
    }

    func testMarginOnARotatedPageIsDrawnRightOfThePageWithHorizontalLines() {
        // PDFKit hands a rotated page's drawing context over turned upright, y up.
        let space = PageSpace(crop: CGRect(x: 0, y: 0, width: 841.89, height: 595.28), rotation: 90)
        let t = MarginPDFPage.visibleToContext(space: space)
        // Visible top right of the page (y down) is the context's top right (y up).
        let topRight = CGPoint(x: 595.28, y: 0).applying(t)
        XCTAssertEqual(topRight.x, 595.28, accuracy: 0.001)
        XCTAssertEqual(topRight.y, 841.89, accuracy: 0.001)
        // A horizontal line stays horizontal.
        let a = CGPoint(x: 600, y: 100).applying(t), b = CGPoint(x: 800, y: 100).applying(t)
        XCTAssertEqual(a.y, b.y, accuracy: 0.001)
    }

    func testUnrotatedPageKeepsPageSpaceDrawing() {
        let space = PageSpace(crop: CGRect(x: 0, y: 0, width: 595, height: 842), rotation: 0)
        let t = MarginPDFPage.visibleToContext(space: space)
        XCTAssertEqual(CGPoint(x: 595, y: 0).applying(t), CGPoint(x: 595, y: 842))
    }
}
