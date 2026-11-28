// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// AUD-26, Listen to a note: the panel's times, the voice language, the conversation's speakers and the voice picked
/// without the core.
final class ListenTests: XCTestCase {
    // These compare English strings; the in-app language is a synced setting that an Arabic UI run can leave behind.
    private var languageBefore = AppLanguage.system

    override func setUp() {
        super.setUp()
        languageBefore = AppSettings.shared.language
        AppSettings.shared.setLanguage(.en)
    }

    override func tearDown() {
        AppSettings.shared.setLanguage(languageBefore)
        super.tearDown()
    }

    private let script = [
        ListenUtterance(text: String(repeating: "word ", count: 160), lang: ""),
        ListenUtterance(text: String(repeating: "word ", count: 80), lang: "nl", speaker: 1),
    ]

    func testTheTimeFollowsTheWordsAndTheSpeed() {
        XCTAssertEqual(ListenText.seconds(script, speed: 1), 90, accuracy: 0.5)
        XCTAssertEqual(ListenText.seconds(script, speed: 1.5), 60, accuracy: 0.5)
        XCTAssertEqual(ListenText.clock(115), "1:55")
        XCTAssertEqual(ListenText.clock(42.4), "0:42")
    }

    func testAnUtteranceWithoutALanguageTakesTheNotes() {
        XCTAssertEqual(ListenText.language(script[0], note: "en"), "en")
        XCTAssertEqual(ListenText.language(script[1], note: "en"), "nl")
    }

    func testTheConversationsSpeakersAreNumberedFromOne() {
        XCTAssertEqual(ListenText.speaker(script[0]), "Voice 1")
        XCTAssertEqual(ListenText.speaker(script[1]), "Voice 2")
    }

    func testAViewIsReadParagraphByParagraphWithoutTheCore() {
        let script = StubAIService.shared.listenScript(markdown: "# Key points\n\nThe period depends on length.\n\n", noteLang: "en")
        XCTAssertEqual(script.map(\.text), ["# Key points", "The period depends on length."])
    }

    func testTheBestVoiceOfTheLanguageIsPicked() {
        let voices = [
            ListenVoice(id: "en-basic", lang: "en-US", quality: 1),
            ListenVoice(id: "en-premium", lang: "en-GB", quality: 3),
            ListenVoice(id: "nl", lang: "nl-NL", quality: 2),
        ]
        XCTAssertEqual(StubAIService.fallbackVoice(lang: "en", voices: voices, chosen: nil), "en-premium")
        XCTAssertEqual(StubAIService.fallbackVoice(lang: "nl-BE", voices: voices, chosen: nil), "nl")
        XCTAssertEqual(StubAIService.fallbackVoice(lang: "en", voices: voices, chosen: "en-basic"), "en-basic")
        XCTAssertNil(StubAIService.fallbackVoice(lang: "ar", voices: voices, chosen: nil), "a language without a voice")
    }
}
