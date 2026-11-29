// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import UIKit
import XCTest
@testable import Inkstead

/// Export as PDF's Pages, password and file name (flow 4, the owner's kept rows).
final class PDFExportOptionsTests: XCTestCase {
    func testARangeIsReadAsPeopleCountPages() {
        XCTAssertEqual(PDFExportOptions.pages(fromRange: "1-3, 5", count: 10), [0, 1, 2, 4])
        XCTAssertEqual(PDFExportOptions.pages(fromRange: "2–2; 9 – 10", count: 10), [1, 8, 9])
        XCTAssertEqual(PDFExportOptions.pages(fromRange: "3, 1-3", count: 10), [2, 0, 1], "no page twice")
        XCTAssertNil(PDFExportOptions.pages(fromRange: "0-2", count: 10))
        XCTAssertNil(PDFExportOptions.pages(fromRange: "5-11", count: 10))
        XCTAssertNil(PDFExportOptions.pages(fromRange: "4-2", count: 10))
        XCTAssertNil(PDFExportOptions.pages(fromRange: "one", count: 10))
        XCTAssertNil(PDFExportOptions.pages(fromRange: "", count: 10))
    }

    func testTheChapterRunsToTheNextOne() {
        XCTAssertEqual(PDFExportOptions.chapter(containing: 12, starts: [0, 10, 20], count: 30)?.range, 10..<20)
        XCTAssertEqual(PDFExportOptions.chapter(containing: 25, starts: [20, 0, 10, 10], count: 30)?.range, 20..<30)
        XCTAssertNil(PDFExportOptions.chapter(containing: 3, starts: [5], count: 30), "before the first chapter")
        XCTAssertNil(PDFExportOptions.chapter(containing: 3, starts: [], count: 30))
    }

    func testTheFileNameEndsInPDFOnce() {
        XCTAssertEqual(PDFExportOptions.fileName("Mechanics, chapter 4", fallback: "x"), "Mechanics, chapter 4.pdf")
        XCTAssertEqual(PDFExportOptions.fileName("Notes.PDF", fallback: "x"), "Notes.pdf")
        XCTAssertEqual(PDFExportOptions.fileName("  ", fallback: "Mechanics (annotated)"), "Mechanics (annotated).pdf")
        XCTAssertEqual(PDFExportOptions.fileName("a/b:c", fallback: "x"), "a-b-c.pdf")
    }

    func testPagesAreKeptAndThePasswordLocksTheFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 200))
        try renderer.writePDF(to: url) { context in
            for _ in 0..<5 { context.beginPage() }
        }
        try PDFExportOptions.apply(to: url, keep: [1, 3], password: "pendulum", expectedCount: 5)
        let document = try XCTUnwrap(PDFDocument(url: url))
        XCTAssertTrue(document.isLocked, "the file is not locked")
        XCTAssertTrue(document.unlock(withPassword: "pendulum"))
        XCTAssertEqual(document.pageCount, 2)
    }

    func testAFileWithAddedPagesKeepsThemAll() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 200)).writePDF(to: url) { context in
            for _ in 0..<6 { context.beginPage() }
        }
        try PDFExportOptions.apply(to: url, keep: [0], password: nil, expectedCount: 5)
        XCTAssertEqual(PDFDocument(url: url)?.pageCount, 6)
    }
}
