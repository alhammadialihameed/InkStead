// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// Group 7 Study and tasks: the numbers and each part's element tokens in all six themes.
@MainActor
final class InkStudyTests: XCTestCase {
    func testTheTimerReadsMinutesAndSecondsAndHours() {
        XCTAssertEqual(InkTimerText.format(1122), "18:42")
        XCTAssertEqual(InkTimerText.format(59), "0:59")
        XCTAssertEqual(InkTimerText.format(3723), "1:02:03")
        XCTAssertEqual(InkTimerText.format(-5), "0:00")
    }

    func testTheQuizScoreIsAShare() {
        XCTAssertEqual(InkQuizScore.share(7, of: 10), 0.7, accuracy: 1e-9)
        XCTAssertEqual(InkQuizScore.share(3, of: 0), 0)
        XCTAssertEqual(InkQuizScore.share(12, of: 10), 1)
    }

    /// After answering, the right option and a wrong pick have their own fill, edge and mark; the others none.
    func testQuizOptionsAreMarkedRightAndWrong() {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let right = InkQuizOption.look(.right, c)
            XCTAssertEqual(right.fill, QuizTokens.rightFill(c))
            XCTAssertEqual(right.mark, QuizTokens.rightMark(c))
            let wrong = InkQuizOption.look(.wrong, c)
            XCTAssertEqual(wrong.edge, QuizTokens.wrongEdge(c))
            XCTAssertNil(InkQuizOption.look(.dimmed, c).mark, theme.rawValue)
        }
    }

    func testGoodIsTheMainRatingAndTheOthersAreRaised() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let good = try Pixels(InkReviewButton(Text(verbatim: "Good"), interval: Text(verbatim: "1 day"), spoken: Text(verbatim: "Good"),
                                                  isMain: true) {}.frame(width: 120), theme: theme)
            try good.assert(x: 60, y: 3, is: ReviewButtonsTokens.mainFill(c), "Good, \(theme.rawValue)")
            let again = try Pixels(InkReviewButton(Text(verbatim: "Again"), interval: Text(verbatim: "1 min"), spoken: Text(verbatim: "Again")) {}
                .frame(width: 120), theme: theme)
            try again.assert(x: 60, y: 4, is: ReviewButtonsTokens.fill(c), "Again, \(theme.rawValue)")
            let off = try Pixels(InkReviewButton(Text(verbatim: "Good"), interval: Text(verbatim: "1 day"), spoken: Text(verbatim: "Good"),
                                                 isMain: true) {}.disabled(true).frame(width: 120), theme: theme)
            try off.assert(x: 60, y: 4, is: ReviewButtonsTokens.disabledFill(c), "dimmed Good, \(theme.rawValue)")
        }
    }

    func testTheFlashcardFaceIsTheTintedPage() throws {
        for theme in Tokens.Theme.allCases {
            let card = try Pixels(InkFlashcard(questionLabel: Text(verbatim: "Question"), answerLabel: Text(verbatim: "Answer"),
                                               question: Text(verbatim: "Why?"), answer: Text(verbatim: "Because."), isTurned: false,
                                               spoken: Text(verbatim: "Card")) {}.frame(width: 300), theme: theme)
            try card.assert(x: 150, y: 4, is: FlashcardTokens.face(theme.colors), "face, \(theme.rawValue)")
        }
    }

    func testAStudiedDayIsFilledAndTheCardMarkIsTheAccent() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let streak = try Pixels(InkStreak(count: Text(verbatim: "2 days"), days: [InkStreakDay("M", studied: true)],
                                              spoken: Text(verbatim: "2 days")), theme: theme)
            let dayTop = streak.height - 4 - 24 - 13
            try streak.assert(x: 12, y: dayTop + 3, is: StreakTokens.dayFill(c), "studied day, \(theme.rawValue)")
            let mark = try Pixels(InkCardMark(spoken: Text(verbatim: "Flashcard")) {}, theme: theme)
            try mark.assert(x: mark.width / 2 - 8, y: mark.height / 2 - 8, is: CardMarkTokens.fill(c), "card mark, \(theme.rawValue)")
        }
    }
}
