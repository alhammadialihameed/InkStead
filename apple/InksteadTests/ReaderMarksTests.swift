// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import PDFKit
import XCTest
@testable import Inkstead

/// Marking words in the PDF reader (flow 4): the selection bar's colors and actions, the editor opening after a color
/// or Underline, Copy's toast, Share's words, Look up's web search and the question before a web link, and the
/// Apple Pencil writing while reading (P1).
@MainActor
final class ReaderMarksTests: XCTestCase {
    // MARK: Colors (HLC, decision 2 A)

    func testTheColorsAreInTheDesignsOrderWithItsOrange() {
        XCTAssertEqual(HighlightPalette.all.map(\.name), ["Yellow", "Green", "Pink", "Blue", "Orange"])
        XCTAssertEqual(HighlightPalette.all.last?.hex, "#FFB766FF")
        XCTAssertEqual(HighlightPalette.defaultHex, HighlightPalette.all[0].hex)
    }

    func testAnEarlierOrangeStillReadsAsOrange() throws {
        let orange = try XCTUnwrap(HighlightPalette.all.last)
        XCTAssertEqual(HighlightPalette.entry(for: "#FFB86BFF")?.name, "Orange")
        XCTAssertTrue(HighlightPalette.matches("#FFB86BFF", orange))
        XCTAssertTrue(HighlightPalette.matches(orange.hex, orange))
        XCTAssertFalse(HighlightPalette.matches(HighlightPalette.defaultHex, orange))
    }

    // MARK: Selection bar

    func testTheBarHasFiveActionsBeforeMoreAndNoMarkButtons() {
        XCTAssertEqual(SelectionAction.allCases.map(\.id), [
            "pdf.selection.copy", "pdf.selection.note", "pdf.selection.lookUp", "pdf.selection.clip", "pdf.selection.flashcard",
        ])
        // Q-DOC-6: what takes text out of the PDF waits for copying to be allowed.
        XCTAssertEqual(SelectionAction.allCases.filter(\.needsCopying), [.copy, .lookUp, .flashcard])
    }

    func testAColorHighlightsAndOpensTheEditor() throws {
        let model = try stubReader()
        model.textSelection = selection("angular frequency")
        model.highlightSelection(color: HighlightPalette.all[2].hex)
        XCTAssertNil(model.textSelection)
        let opened = try XCTUnwrap(model.activeHighlight, "the editor did not open")
        XCTAssertEqual(opened.kind, .highlight)
        XCTAssertEqual(HighlightPalette.entry(for: opened.color)?.name, "Pink")
        XCTAssertEqual(model.highlights.count, 1)
    }

    func testUnderlineDrawsTheLineAndOpensTheEditorOnUnderline() throws {
        let model = try stubReader()
        model.textSelection = selection("the simple pendulum")
        model.underlineSelection()
        XCTAssertNil(model.textSelection)
        XCTAssertEqual(model.activeHighlight?.kind, .underline)
        XCTAssertEqual(model.highlights.first?.kind, .underline)
    }

    func testCopyTellsWhereTheLinkGoes() throws {
        let model = try stubReader()
        XCTAssertTrue(model.copiedToast(page: 0).contains(model.title), "the toast does not name the document")
        XCTAssertTrue(model.copiedToast(page: 0).contains(model.pageLabel(0)))
    }

    func testShareHandsTheWordsAndWhereTheyAreFrom() {
        let text = ReaderShare.text(quote: "The pendulum\nswings", title: "Mechanics", page: 111, link: "[[Mechanics.pdf#page=112]]")
        XCTAssertTrue(text.hasPrefix("“The pendulum swings”"), text)
        XCTAssertTrue(text.contains("Mechanics"))
        XCTAssertTrue(text.contains("112"))
        XCTAssertTrue(text.hasSuffix("[[Mechanics.pdf#page=112]]"))
    }

    func testSearchTheBookFoldsTheSelectionToOneLine() throws {
        XCTAssertEqual(ReaderShare.searchQuery("  angular\n  frequency \t"), "angular frequency")
        XCTAssertEqual(ReaderShare.searchQuery(String(repeating: "a", count: 300)).count, ReaderShare.maxQuery)
        let model = try stubReader()
        model.textSelection = selection("angular\nfrequency")
        model.searchBook("angular\nfrequency")
        XCTAssertEqual(model.searchQuery, "angular frequency")
        XCTAssertEqual(model.searchRequest, 1, "the search panel was not asked for")
        XCTAssertNil(model.textSelection)
        model.searchBook("   ")
        XCTAssertEqual(model.searchRequest, 1, "an empty search opened the panel")
    }

    // MARK: Look up (P5)

    func testMyNotesCountsHighlightsAndNotesWithTheWords() throws {
        let model = try stubReader()
        model.textSelection = selection("Angular frequency is ω")
        model.highlightSelection(color: HighlightPalette.defaultHex, opensEditor: false)
        XCTAssertNil(model.activeHighlight)
        XCTAssertEqual(model.notesMatching("angular").count, 1)
        XCTAssertEqual(model.notesMatching("pendulum").count, 0)
        XCTAssertEqual(model.notesMatching(" ").count, 0)
    }

    func testTheWebSearchGoesToSafarisOwnSearchEngine() throws {
        let url = try XCTUnwrap(ReaderLinks.webSearchURL("angular frequency"))
        XCTAssertEqual(url.absoluteString, "x-web-search://?angular%20frequency")
        let odd = try XCTUnwrap(ReaderLinks.webSearchURL("a&b=c?"))
        XCTAssertFalse(odd.absoluteString.dropFirst("x-web-search://?".count).contains("&"))
        XCTAssertNil(ReaderLinks.webSearchURL("  "))
    }

    func testTheCardShowsTheWordsWithoutStrayPunctuation() {
        XCTAssertEqual(ReaderLinks.lookUpWord("“frequency,” "), "frequency")
        XCTAssertEqual(ReaderLinks.shortened("short"), "short")
        let long = ReaderLinks.shortened(String(repeating: "word ", count: 30))
        XCTAssertTrue(long.hasSuffix("…"))
        XCTAssertLessThanOrEqual(long.count, 61)
    }

    // MARK: Links (pdf-link-confirm)

    func testOnlyWebLinksAskBeforeLeaving() throws {
        XCTAssertTrue(ReaderLinks.asksFirst(try XCTUnwrap(URL(string: "https://en.wikipedia.org/wiki/Pendulum"))))
        XCTAssertTrue(ReaderLinks.asksFirst(try XCTUnwrap(URL(string: "HTTP://example.org"))))
        XCTAssertFalse(ReaderLinks.asksFirst(try XCTUnwrap(URL(string: "mailto:someone@example.org"))))
        XCTAssertFalse(ReaderLinks.asksFirst(try XCTUnwrap(URL(string: "inkstead://open?path=a.md"))))
        XCTAssertEqual(ReaderLinks.shownAddress(URL(string: "https://en.wikipedia.org/wiki/Pendulum")), "en.wikipedia.org")
        XCTAssertEqual(ReaderLinks.shownAddress(nil), "")
    }

    // MARK: Editor

    func testTheEditorOffersLinesForUnderlinesAndNoColorForAStrike() {
        XCTAssertEqual(HighlightEditorRules.swatchStyle(for: .highlight), .fill)
        XCTAssertEqual(HighlightEditorRules.swatchStyle(for: .underline), .line)
        XCTAssertEqual(HighlightEditorRules.swatchStyle(for: .strikethrough), .line)
        XCTAssertTrue(HighlightEditorRules.takesColor(.underline))
        XCTAssertFalse(HighlightEditorRules.takesColor(.strikethrough))
    }

    // MARK: P1: the Pencil writes while reading

    func testThePencilWritesWithTheLastPenWhileReading() {
        XCTAssertEqual(ReaderTool.select.pencilTool(lastPen: .fountain), .pen(.fountain))
        XCTAssertEqual(ReaderTool.eraser.pencilTool(lastPen: .fountain), .eraser)
        XCTAssertEqual(ReaderTool.pen(.highlighter).pencilTool(lastPen: .fountain), .pen(.highlighter))
        XCTAssertFalse(ReadingPencilIsTap.stroke)
        XCTAssertTrue(ReaderLinks.isStroke(from: .zero, to: CGPoint(x: 3, y: 3)))
    }

    func testTheReaderStartsWithThePencilWriting() throws {
        XCTAssertTrue(try stubReader().pencilWritesWhileReading)
    }

    // MARK: Scrubber

    func testTheScrubberHandleIsBigEnoughToTouch() {
        XCTAssertGreaterThanOrEqual(ScrubberLayout.handleWidth, 44)
        XCTAssertGreaterThanOrEqual(ScrubberLayout.handleHeight, 44)
    }

    // MARK: Helpers

    /// A Pencil that moved 2 pt is a tap, not a stroke.
    private enum ReadingPencilIsTap {
        static var stroke: Bool { ReaderLinks.isStroke(from: .zero, to: CGPoint(x: 2, y: 0)) }
    }

    private func selection(_ text: String) -> PDFTextSelection {
        PDFTextSelection(parts: [.init(page: 0, rects: [CGRect(x: 72, y: 100, width: 180, height: 14)], text: text)])
    }

    private func stubReader() throws -> PDFReaderModel {
        let library = StubLibraryBackend()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = dir.appendingPathComponent("Marks \(UUID().uuidString.prefix(6)).pdf")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try StubPDF.blankDocument().write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let entry = try library.importFile(at: url.path(percentEncoded: false), into: "")
        let backend = try XCTUnwrap((library as LibraryBackend).documents).openDocument(entry.path)
        let pdf = try XCTUnwrap(PDFDocument(data: StubPDF.blankDocument()))
        return PDFReaderModel(library: library, backend: backend, pdf: pdf)
    }
}
