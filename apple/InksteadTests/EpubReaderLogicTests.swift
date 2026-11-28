// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import XCTest
@testable import Inkstead

/// The ePub reader's own rules (flow 4, ePub): where the selection bar sits, the chapter a place names, the words
/// Copy, Share and Clip to note hand over, the Highlights tab's order, the text size and the page colors.
@MainActor
final class EpubReaderLogicTests: XCTestCase {
    private let toc = [
        DocOutlineItem(index: 0, title: "Shadows and water", level: 0, page: nil, href: "OEBPS/ch1.xhtml"),
        DocOutlineItem(index: 1, title: "The pendulum clock", level: 0, page: nil, href: "OEBPS/ch2.xhtml"),
        DocOutlineItem(index: 2, title: "The anchor escapement", level: 1, page: nil, href: "OEBPS/ch2.xhtml#anchor"),
        DocOutlineItem(index: 3, title: "7 · Longitude", level: 0, page: nil, href: "OEBPS/ch3.xhtml"),
    ]

    // MARK: Chapters

    func testAChapterIsNumberedByItsPlaceInTheContents() {
        XCTAssertEqual(EpubPlace.chapterNumber(href: "OEBPS/ch1.xhtml", toc: toc), "1")
        XCTAssertEqual(EpubPlace.chapterNumber(href: "ch2.xhtml#p4", toc: toc), "2")
    }

    func testATitleWithItsOwnNumberKeepsIt() {
        XCTAssertEqual(EpubPlace.chapterNumber(href: "OEBPS/ch3.xhtml", toc: toc), "7")
    }

    func testAFileOutsideTheContentsHasNoNumber() {
        XCTAssertNil(EpubPlace.chapterNumber(href: "OEBPS/cover.xhtml", toc: toc))
    }

    // MARK: Locators

    func testTheLocatorGivesItsChapterPositionAndProgression() {
        let json = #"{"href":"OEBPS/ch2.xhtml","type":"application/xhtml+xml","locations":{"position":112,"totalProgression":0.33}}"#
        let info = EpubPlace.locatorInfo(json)
        XCTAssertEqual(info.href, "OEBPS/ch2.xhtml")
        XCTAssertEqual(info.position, 112)
        XCTAssertEqual(info.progression ?? -1, 0.33, accuracy: 0.0001)
    }

    func testACfiOrNothingGivesNoPlace() {
        XCTAssertNil(EpubPlace.locatorInfo("epubcfi(/6/4!/4/2,/1:0,/1:12)").href)
        XCTAssertNil(EpubPlace.locatorInfo(nil).position)
    }

    func testHighlightsAreInTheOrderOfTheBook() {
        func mark(_ id: String, _ at: Double?) -> DocHighlight {
            let cfi = at.map { #"{"href":"ch.xhtml","locations":{"totalProgression":\#($0)}}"# }
            return DocHighlight(id: id, page: nil, rects: [], cfi: cfi, quote: id, color: HighlightPalette.defaultHex, note: "", createdMs: 0)
        }
        let order = EpubPlace.inBookOrder([mark("late", 0.9), mark("none", nil), mark("early", 0.1), mark("middle", 0.5)])
        XCTAssertEqual(order.map(\.id), ["early", "middle", "late", "none"])
    }

    // MARK: Words handed on

    func testCopyQuotesTheWordsWithTheLinkLast() {
        let block = EpubPlace.quoteBlock("Galileo had noticed\nthat a swinging weight keeps time.", link: "[[Timekeeping.epub|Timekeeping, ch. 7]]")
        XCTAssertEqual(block, "> Galileo had noticed\n> that a swinging weight keeps time.\n> — [[Timekeeping.epub|Timekeeping, ch. 7]]\n")
    }

    func testTheLinkCanNotBeBrokenByTheTitle() {
        XCTAssertEqual(EpubPlace.sourceLink(file: "Book.epub", label: "A | B [[x]], ch. 2"), "[[Book.epub|A   B [x], ch. 2]]")
    }

    func testAClipStartsAfterABlankLine() {
        XCTAssertEqual(EpubPlace.appending("> q\n", to: ""), "> q\n")
        XCTAssertEqual(EpubPlace.appending("> q\n", to: "Notes"), "\n\n> q\n")
        XCTAssertEqual(EpubPlace.appending("> q\n", to: "Notes\n"), "\n> q\n")
        XCTAssertEqual(EpubPlace.appending("> q\n", to: "Notes\n\n"), "> q\n")
    }

    func testShareHandsTheWordsTheSourceAndTheLink() {
        let text = EpubPlace.shareText(quote: "The clock\nwas never finished.", source: "Timekeeping, ch. 7", link: "[[T.epub|Timekeeping, ch. 7]]")
        XCTAssertEqual(text, "“The clock was never finished.”\n— Timekeeping, ch. 7\n[[T.epub|Timekeeping, ch. 7]]")
    }

    // MARK: The selection bar

    func testTheBarSitsAboveTheWordsOnAWideScreen() {
        let size = CGSize(width: 1000, height: 800)
        let words = CGRect(x: 400, y: 400, width: 200, height: 40)
        let center = EpubPlace.barCenter(selection: words, in: size, barWidth: 600, barHeight: 120, narrow: false)
        XCTAssertLessThan(center.y + 60, words.minY, "the bar covers the words")
        XCTAssertEqual(center.x, words.midX)
    }

    func testTheBarGoesBelowWordsAtTheTopAndStaysOnScreen() {
        let size = CGSize(width: 800, height: 800)
        let words = CGRect(x: 700, y: 20, width: 90, height: 30)
        let center = EpubPlace.barCenter(selection: words, in: size, barWidth: 600, barHeight: 120, narrow: false)
        XCTAssertGreaterThan(center.y - 60, words.maxY, "the bar covers the words")
        XCTAssertLessThanOrEqual(center.x + 300, size.width - 16, "the bar runs off the screen")
    }

    func testOnAPhoneTheBarStaysAtTheBottom() {
        let size = CGSize(width: 390, height: 700)
        let center = EpubPlace.barCenter(selection: CGRect(x: 20, y: 600, width: 200, height: 40), in: size, barWidth: 358,
                                         barHeight: 140, narrow: true)
        XCTAssertEqual(center, CGPoint(x: 195, y: 700 - 70 - 16))
    }

    func testTheBarsIdentifiersNameTheReader() {
        XCTAssertEqual(SelectionAction.copy.identifier("epub"), "epub.selection.copy")
        XCTAssertEqual(SelectionAction.flashcard.identifier("pdf"), SelectionAction.flashcard.id)
    }

    // MARK: Text and display

    func testTextSizeStaysBetweenHalfAndThreeTimesInTenPercentSteps() {
        XCTAssertEqual(EpubTextSize.clamped(0.2), 0.5, accuracy: 0.0001)
        XCTAssertEqual(EpubTextSize.clamped(4), 3, accuracy: 0.0001)
        XCTAssertEqual(EpubTextSize.clamped(1.14), 1.1, accuracy: 0.0001)
    }

    func testPageColorsEndWithMatchApp() {
        XCTAssertEqual(EpubTheme.pageColorOrder, [.light, .sepia, .dark, .black, .auto])
        XCTAssertEqual(Set(EpubTheme.pageColorOrder), Set(EpubTheme.allCases))
    }

    // MARK: The demo book

    func testTheDemoBookIsAZipWithTheMimetypeFirst() throws {
        let data = DemoEpub.book()
        XCTAssertEqual(Array(data.prefix(4)), [0x50, 0x4B, 0x03, 0x04])
        // The first file's name starts at byte 30 and is "mimetype", stored as it is.
        XCTAssertEqual(String(data: data.subdata(in: 30..<38), encoding: .ascii), "mimetype")
        XCTAssertEqual(String(data: data.subdata(in: 38..<58), encoding: .ascii), "application/epub+zip")
        XCTAssertEqual(StoredZip.crc32(Data("123456789".utf8)), 0xCBF4_3926)
    }
}
