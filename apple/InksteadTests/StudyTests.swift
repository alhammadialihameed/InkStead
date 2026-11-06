// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

final class StudyTests: XCTestCase {
    func testCardPiecesSplitTextAndImages() {
        let pieces = CardPiece.parse("Question line\n![[_media/biology-p003-a1b2.svg]]\nmore text\n![alt](pics/heart%20one.png)")
        XCTAssertEqual(pieces, [
            .text("Question line"),
            .image("_media/biology-p003-a1b2.svg"),
            .text("more text"),
            .image("pics/heart one.png"),
        ])
        XCTAssertEqual(CardPiece.embedTarget("![[a.png|300]]"), "a.png")
        XCTAssertNil(CardPiece.embedTarget("[[not an image]]"))
    }

    func testIntervalsRead() {
        // In the app's language: compare with the same strings.
        XCTAssertEqual(SL.interval(ms: 60_000), SL.tr("\(1) min"))
        XCTAssertEqual(SL.interval(ms: 10 * 60_000), SL.tr("\(10) min"))
        XCTAssertEqual(SL.interval(ms: 3 * 3_600_000), SL.tr("\(3) h"))
        XCTAssertEqual(SL.interval(ms: 5 * 86_400_000), SL.tr("\(5) d"))
        XCTAssertEqual(SL.interval(ms: 90 * 86_400_000), SL.tr("\(3) mo"))
    }

    func testSidesTakeTheirOwnDirection() {
        XCTAssertEqual(CardSideView.direction(of: "مَكْتَبَة"), .rightToLeft)
        XCTAssertEqual(CardSideView.direction(of: "  12 library"), .leftToRight)
    }

    func testDeckParents() {
        let deck = DeckEntry(deck: "physics/oscillations", name: "oscillations", depth: 1, new: 2, learning: 1, due: 3,
                             total: 10, preset: "Default")
        XCTAssertEqual(deck.parent, "physics")
        XCTAssertEqual(deck.waiting, 6)
        XCTAssertTrue(StudyModel.isLeaf(deck, in: [deck]))
    }

    func testStubHasNoCards() throws {
        let stub = StubLibraryBackend()
        let study = try XCTUnwrap((stub as LibraryBackend).study)
        XCTAssertTrue(try study.studyOverview(nowMs: 0).decks.isEmpty)
        XCTAssertThrowsError(try study.studyRate(card: "c_x", rating: 3, ms: 0, nowMs: 0))
    }

    // MARK: Statistics (flow 6, Stats A1)

    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    func testStatsRangesAndTheirAxis() {
        XCTAssertEqual(StudyStatsFigures.ranges, [7, 30])
        XCTAssertEqual(StudyStatsFigures.axisDays(7), [-6, -3, 0])
        XCTAssertEqual(StudyStatsFigures.axisDays(30), [-29, -15, 0])
        XCTAssertEqual(StudyStatsFigures.axisDays(1), [0])
    }

    func testStatsCountReviewsFromTheLog() {
        var info = StudyStatsInfo()
        info.rightPerDay = [3, 0, 5, 2, 0, 0, 4]
        info.againPerDay = [1, 0, 0, 2, 0, 0, 1]
        info.forecast = [6, 2, 0, 4]
        info.msPerCard = 6_240
        let f = StudyStatsFigures(stats: info, today: Date(), calendar: utc)
        XCTAssertEqual(f.reviewsPerDay, [4, 0, 5, 4, 0, 0, 5])
        XCTAssertEqual(f.right, 14)
        XCTAssertEqual(f.again, 4)
        XCTAssertEqual(f.dueTotal, 12)
        XCTAssertEqual(f.dueToday, 6)
        XCTAssertEqual(f.secondsPerCard, "6.2")
        XCTAssertEqual(StudyStatsFigures.amount(0.04), nil)
        XCTAssertEqual(StudyStatsFigures.amount(3.46), "3.5")
        XCTAssertEqual(StudyStatsFigures.amount(12.4), "12")
        XCTAssertEqual(StudyStatsFigures.level(0, top: 10), 0)
        XCTAssertEqual(StudyStatsFigures.level(1, top: 10), 1)
        XCTAssertEqual(StudyStatsFigures.level(10, top: 10), 4)
    }

    func testStudyDaysLineUpByWeekdayWithMonths() throws {
        // 2025-11-07 is a Friday: four blank squares above it, Monday on top.
        var info = StudyStatsInfo()
        info.heatmapStart = "2025-11-07"
        info.heatmap = Array(repeating: 0, count: 365)
        info.heatmap[364] = 3
        info.heatmap[0] = 1
        let f = StudyStatsFigures(stats: info, today: Date(), calendar: utc)
        XCTAssertEqual(f.leadingBlanks, 4)
        XCTAssertEqual(f.cell(0).column, 0)
        XCTAssertEqual(f.cell(0).row, 4)
        XCTAssertEqual(f.cell(3).column, 1)
        XCTAssertEqual(f.cell(3).row, 0)
        XCTAssertEqual(f.columns, (364 + 4) / 7 + 1)
        XCTAssertEqual(f.studiedDays, 2)
        // Every second month is named: Nov, Jan, Mar, …
        let months = f.monthLabels().map { utc.component(.month, from: $0.month) }
        XCTAssertEqual(Array(months.prefix(4)), [11, 1, 3, 5])
        let first = try XCTUnwrap(f.monthLabels().first)
        XCTAssertEqual(first.column, 0)
    }

    // MARK: Session summary (flow 6, Stats A2)

    func testSessionTallyCountsNewAndMissedOnce() {
        func card(_ id: String) -> FlashcardEntry {
            FlashcardEntry(id: id, block: id, path: "Flashcards/Physics.md", line: 1, deck: "physics", form: "inline", side: 0,
                           front: "Q", back: "A", image: nil, masks: [], mode: "", asked: 0, source: nil)
        }
        var tally = SessionTally()
        tally.record(card("a"), phase: "new", rating: 3)
        tally.record(card("b"), phase: "new", rating: 1)
        // b comes back in the same session, still learning: not new again, missed once.
        tally.record(card("b"), phase: "learning", rating: 1)
        tally.record(card("c"), phase: "review", rating: 1)
        tally.record(card("d"), phase: "review", rating: 4)
        XCTAssertEqual(tally.newLearned, 2)
        XCTAssertEqual(tally.missed.map(\.id), ["b", "c"])
    }

    func testCardSourceLinksSplit() {
        let link = CardSourceLink("School/Biology.ink#page=p-12ab")
        XCTAssertEqual(link?.notebookPath, "School/Biology.ink")
        XCTAssertEqual(link?.pageID, "p-12ab")
        XCTAssertNil(CardSourceLink("Flashcards/Cell.md"))
        XCTAssertNil(CardSourceLink(nil))
    }
}
