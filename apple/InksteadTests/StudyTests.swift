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
}
