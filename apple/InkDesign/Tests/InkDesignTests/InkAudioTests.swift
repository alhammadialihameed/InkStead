// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// Group 8 Recording and assistant: the numbers and each part's element tokens in all six themes.
@MainActor
final class InkAudioTests: XCTestCase {
    func testTheWaveHoldsItsBarsAndThePlayedPart() {
        let bars = InkWave.bars([0, 0.5, 1], width: 50)
        XCTAssertEqual(bars.count, 10)
        XCTAssertEqual(bars.first ?? 0, 0.12, accuracy: 1e-9, "a silent bar keeps its minimum")
        XCTAssertEqual(bars.last ?? 0, 1, accuracy: 1e-9)
        XCTAssertEqual(InkWave.bars([], width: 2).count, 1)
        XCTAssertEqual(InkWave.played(10, share: 0.34), 3)
        XCTAssertEqual(InkWave.played(10, share: 2), 10)
        XCTAssertEqual(InkWave.played(10, share: -1), 0)
    }

    /// The skip arrows show the chosen seconds once: the system's numbered symbol, or the plain arrow with the number.
    func testASkipArrowShowsItsSecondsOnce() {
        XCTAssertEqual(InkSkipButton.symbol(back: true, seconds: 15).name, "gobackward.15")
        XCTAssertFalse(InkSkipButton.symbol(back: true, seconds: 15).writesNumber)
        XCTAssertEqual(InkSkipButton.symbol(back: false, seconds: 30).name, "goforward.30")
        XCTAssertEqual(InkSkipButton.symbol(back: false, seconds: 20).name, "goforward")
        XCTAssertTrue(InkSkipButton.symbol(back: false, seconds: 20).writesNumber)
    }

    func testTheWordPlayingAndTheUnsureWordSplitTheText() {
        let parts = InkTranscriptWord.split("The period does not", start: 4, end: 10)
        XCTAssertEqual(parts.before, "The ")
        XCTAssertEqual(parts.word, "period")
        XCTAssertEqual(parts.after, " does not")
        XCTAssertEqual(InkTranscriptWord.split("abc", start: 2, end: 9).before, "abc", "out of range: nothing marked")
        XCTAssertEqual(InkRecognitionText.split("the lenght of", start: 4, end: 10).unsure, "lenght")
    }

    func testSendWaitsForAQuestion() {
        XCTAssertFalse(InkAskCard.canSend(""))
        XCTAssertFalse(InkAskCard.canSend("  \n"))
        XCTAssertTrue(InkAskCard.canSend("Why?"))
    }

    func testTheRecordingCapsuleIsDangerAndWarningWhenPaused() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let recording = try Pixels(InkRecordingCapsule(time: Text(verbatim: "12:48"), isPaused: false, pausedLabel: Text(verbatim: "Paused"),
                                                           spoken: Text(verbatim: "Recording")) {}, theme: theme)
            try recording.assert(x: 5, y: recording.height / 2, is: RecordingBarTokens.capsule(c), "capsule, \(theme.rawValue)")
            let paused = try Pixels(InkRecordingCapsule(time: Text(verbatim: "12:48"), isPaused: true, pausedLabel: Text(verbatim: "Paused"),
                                                        spoken: Text(verbatim: "Paused")) {}, theme: theme)
            try paused.assert(x: 5, y: paused.height / 2, is: RecordingBarTokens.paused(c), "paused, \(theme.rawValue)")
        }
    }

    func testPlayIsTheAccentAndDimmedWhileFetching() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let play = try Pixels(InkPlayButton(isPlaying: false, playLabel: Text(verbatim: "Play"), pauseLabel: Text(verbatim: "Pause")) {},
                                  theme: theme)
            let side = play.width
            try play.assert(x: side / 2, y: 6, is: AudioPlayerTokens.play(c), "play, \(theme.rawValue)")
            let off = try Pixels(InkPlayButton(isPlaying: false, playLabel: Text(verbatim: "Play"), pauseLabel: Text(verbatim: "Pause")) {}
                .disabled(true), theme: theme)
            try off.assert(x: side / 2, y: 6, is: AudioPlayerTokens.progressTrack(c), "fetching, \(theme.rawValue)")
        }
    }

    func testThePassagePlayingNowHasItsFill() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let now = try Pixels(InkTranscriptPassage(speaker: Text(verbatim: "Sam"), time: Text(verbatim: "4:10"), text: "The period",
                                                      isCurrent: true, spoken: Text(verbatim: "Sam")) {}.frame(width: 240), theme: theme)
            try now.assert(x: 6, y: 6, is: TranscriptTokens.current(c), "playing, \(theme.rawValue)")
            let rest = try Pixels(InkTranscriptPassage(speaker: Text(verbatim: "Sam"), time: Text(verbatim: "4:10"), text: "The period",
                                                       spoken: Text(verbatim: "Sam")) {}.frame(width: 240), theme: theme)
            try rest.assertClear(x: 6, y: 6, "not playing, \(theme.rawValue)")
        }
    }

    func testYourMessageIsTheTintAndAnAnswerIsRaised() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let mine = try Pixels(InkMessageBubble(text: Text(verbatim: "Why?"), isMine: true, spoken: Text(verbatim: "You")) { EmptyView() }
                .frame(width: 200), theme: theme)
            try mine.assert(x: mine.width - 16, y: 4, is: AssistantMessagesTokens.mine(c), "yours, \(theme.rawValue)")
            let answer = try Pixels(InkMessageBubble(text: Text(verbatim: "Because."), isMine: false, spoken: Text(verbatim: "Answer")) { EmptyView() }
                .frame(width: 200), theme: theme)
            try answer.assert(x: 16, y: 4, is: AssistantMessagesTokens.answer(c), "answer, \(theme.rawValue)")
        }
    }

    func testTheChosenViewTabHasItsFill() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let tab = try Pixels(InkViewTab(Text(verbatim: "Key points"), isSelected: true) {}, theme: theme)
            try tab.assert(x: 8, y: tab.height / 2, is: NoteViewsPanelTokens.tabSelected(c), "chosen tab, \(theme.rawValue)")
            let other = try Pixels(InkViewTab(Text(verbatim: "Cornell"), isSelected: false) {}, theme: theme)
            try other.assertClear(x: 8, y: other.height / 2, "other tab, \(theme.rawValue)")
        }
    }
}
