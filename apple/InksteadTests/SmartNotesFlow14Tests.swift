// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 14 on iPad and iPhone (AUD-22, AUD-23, AUD-24; S1–S6): where the entry points show, the Ask card's
/// words, where the answer's sticky note goes, and what the Views panel reads from a view file. Uses the stub
/// service; the core's own tests cover the plans and the view files.
final class SmartNotesFlow14Tests: XCTestCase {
    private func service() -> StubAIService { StubAIService(library: StubLibraryBackend.shared) }

    // MARK: Entry points

    func testLibraryCardWhileAIIsOffUntilNotNow() throws {
        let service = service()
        var state = service.aiState
        XCTAssertTrue(AIEntryRules.showsLibraryCard(state, atHome: true, readyCardShown: false, allowed: true))
        // Only on the library home, and after the ready card.
        XCTAssertFalse(AIEntryRules.showsLibraryCard(state, atHome: false, readyCardShown: false, allowed: true))
        XCTAssertFalse(AIEntryRules.showsLibraryCard(state, atHome: true, readyCardShown: true, allowed: true))
        XCTAssertFalse(AIEntryRules.showsLibraryCard(state, atHome: true, readyCardShown: false, allowed: false))

        AISwitchActions.closeCard(service)
        state = service.aiState
        XCTAssertFalse(AIEntryRules.showsLibraryCard(state, atHome: true, readyCardShown: false, allowed: true))
        // S1: the More row stays after Not now; the phone's note goes with the card.
        XCTAssertTrue(AIEntryRules.showsTurnOnRow(state))
        XCTAssertFalse(AIEntryRules.showsMoreNote(state, compact: true))
    }

    func testTurningAIOnHidesTheCardAndTheRow() throws {
        let service = service()
        XCTAssertTrue(AIEntryRules.showsMoreNote(service.aiState, compact: true))
        XCTAssertFalse(AIEntryRules.showsMoreNote(service.aiState, compact: false))
        try AISwitchActions.setEnabled(service, true)
        let state = service.aiState
        XCTAssertFalse(AIEntryRules.showsLibraryCard(state, atHome: true, readyCardShown: false, allowed: true))
        XCTAssertFalse(AIEntryRules.showsTurnOnRow(state))
        XCTAssertTrue(AIEntryRules.showsViews(state))
    }

    func testManagedDeviceHasNoWayToTurnAIOn() {
        let service = service()
        service.setManagedOff(true)
        let state = service.aiState
        XCTAssertFalse(AIEntryRules.showsLibraryCard(state, atHome: true, readyCardShown: false, allowed: true))
        XCTAssertFalse(AIEntryRules.showsTurnOnRow(state))
    }

    func testAskInTheLassoBarNeedsItsSwitchAndAnEngine() throws {
        let service = service()
        XCTAssertFalse(AIEntryRules.showsAskSelection(service.aiState, askEngine: .ownServer))
        try service.setAIEnabled(true)
        XCTAssertTrue(AIEntryRules.showsAskSelection(service.aiState, askEngine: .ownServer))
        XCTAssertFalse(AIEntryRules.showsAskSelection(service.aiState, askEngine: .off))
        try service.setFeatureSwitch(.askSelection, false)
        XCTAssertFalse(AIEntryRules.showsAskSelection(service.aiState, askEngine: .ownServer))
        // Off means gone for that feature only.
        XCTAssertTrue(AIEntryRules.showsViews(service.aiState))
        try service.setFeatureSwitch(.noteViews, false)
        XCTAssertFalse(AIEntryRules.showsViews(service.aiState))
    }

    func testCardSentenceNamesTheDevice() {
        XCTAssertTrue(AIEntryRules.cardSentenceKey(pad: true).hasSuffix("this iPad."))
        XCTAssertTrue(AIEntryRules.cardSentenceKey(pad: false).hasSuffix("this iPhone."))
    }

    func testEveryFeatureSwitchHasItsOwnName() {
        let titles = AISwitch.allCases.map(\.title)
        XCTAssertEqual(Set(titles).count, titles.count)
        XCTAssertFalse(titles.contains(""))
    }

    // MARK: Ask card

    func testSuggestionsAreTheScreensCopyAndRoundTrip() {
        TestLanguage.pinEnglish(for: self)
        XCTAssertEqual(AIAskSuggestion.allCases.map(\.label), ["Explain", "Check my working", "Summarize"])
        for suggestion in AIAskSuggestion.allCases {
            XCTAssertEqual(AIAskSuggestion.from(label: suggestion.label), suggestion)
        }
        XCTAssertNil(AIAskSuggestion.from(label: "Make a flashcard"))
    }

    func testReadsLineQuotesTheSelectionOnOneLine() {
        TestLanguage.pinEnglish(for: self)
        let line = AIAskCardText.reads("T = 2π √(L / g)\nL = 0.80 m\n\n", external: false, reading: false)
        XCTAssertEqual(line, "Reads: T = 2π √(L / g), L = 0.80 m · on this device")
        let long = AIAskCardText.reads(String(repeating: "x", count: 200), external: true, reading: false)
        XCTAssertTrue(long.contains(String(repeating: "x", count: AIAskCardText.readsLimit - 1) + "…"))
        XCTAssertTrue(long.hasSuffix("sent to your engine after you agree"))
        XCTAssertEqual(AIAskCardText.reads("anything", external: false, reading: true), "Reading the selection…")
        // A drawing with nothing to read says so (AUD-24 edge case).
        XCTAssertTrue(AIAskCardText.reads("  \n", external: false, reading: false).hasPrefix("There is no text"))
    }

    func testAnswerOnPaperDropsSourceNumbers() {
        TestLanguage.pinEnglish(for: self)
        XCTAssertEqual(AIAskCardText.plain("g ≈ 9.86 m/s² [1], within 1 % of 9.81 [1, 2]."), "g ≈ 9.86 m/s², within 1 % of 9.81.")
        XCTAssertEqual(AIAskCardText.answered(external: false), "Answered on this device")
    }

    func testCardStartsReadingAndHasNothingToContinueYet() {
        TestLanguage.pinEnglish(for: self)
        let model = AIAskSelectionModel(service: service(), notePath: "Lab.ink")
        XCTAssertTrue(model.reading)
        XCTAssertEqual(model.readsLine, "Reading the selection…")
        model.load(text: "T = 1.79 s", picture: nil)
        XCTAssertFalse(model.reading)
        XCTAssertEqual(model.readsLine, "Reads: T = 1.79 s · on this device")
        XCTAssertTrue(model.continueEntries.isEmpty)
        XCTAssertFalse(model.hasAnswer)
    }

    func testContinueInAskCarriesTheChatOn() {
        let service = service()
        let chat = service.newChat()
        let engine = AIEngineInfo(engine: "local", name: "", baseURL: "", model: "", external: false, contextTokens: 0)
        let outcome = AIOutcome(text: "Your working is right.", parts: [], sources: [], engine: engine)
        let entry = AIAskModel.Entry(question: "Check my working", streamed: outcome.text, outcome: outcome)
        let ask = AIAskModel(service: service, notePath: "Lab.ink", folderPath: "", scope: .note, chat: chat, entries: [entry])
        XCTAssertTrue(ask.chat === chat)
        XCTAssertEqual(ask.entries.first?.question, "Check my working")
        XCTAssertEqual(ask.scope, .note)
    }

    // MARK: A14-1: the popover points at the selection

    func testPopoverPointsAtTheVisibleSelectionInTheBarsCoordinates() {
        let window = CGRect(x: 0, y: 0, width: 1180, height: 820)
        let bar = CGRect(x: 300, y: 700, width: 580, height: 60)
        let rect = AIAskAnchor.rect(selection: CGRect(x: 400, y: 200, width: 160, height: 90), window: window, bar: bar)
        XCTAssertEqual(rect, CGRect(x: 100, y: -500, width: 160, height: 90))
        // Partly scrolled off: only the part on screen.
        let part = AIAskAnchor.rect(selection: CGRect(x: 400, y: -50, width: 160, height: 90), window: window, bar: bar)
        XCTAssertEqual(part, CGRect(x: 100, y: -700, width: 160, height: 40))
    }

    func testPopoverFallsBackToTheBar() {
        let window = CGRect(x: 0, y: 0, width: 1180, height: 820)
        let bar = CGRect(x: 300, y: 700, width: 580, height: 60)
        XCTAssertNil(AIAskAnchor.rect(selection: nil, window: window, bar: bar))
        XCTAssertNil(AIAskAnchor.rect(selection: .null, window: window, bar: bar))
        XCTAssertNil(AIAskAnchor.rect(selection: CGRect(x: 0, y: -400, width: 100, height: 100), window: window, bar: bar), "off screen")
        XCTAssertNil(AIAskAnchor.rect(selection: CGRect(x: 10, y: 816, width: 100, height: 100), window: window, bar: bar), "4 pt on screen")
    }

    // MARK: A14-2: the Views panel on the open Duo

    func testViewsPanelTakesTheHalfAwayFromTheWritingHand() {
        XCTAssertEqual(FoldLayout.viewsPanelHalf(hand: nil), .leading)
        XCTAssertEqual(FoldLayout.viewsPanelHalf(hand: .right), .leading)
        XCTAssertEqual(FoldLayout.viewsPanelHalf(hand: .left), .trailing)
    }

    func testViewsPanelIsOneHalfAndNeverCrossesTheHinge() {
        let fold = FoldLayout.foldOffset(idiom: .phone, windowWidth: 951)
        let width = FoldLayout.viewsPanelWidth(fold: fold)
        XCTAssertEqual(width, 476)
        XCTAssertLessThanOrEqual(width ?? .infinity, fold ?? 0)
        // No fold (iPad, Duo folded): the inspector or the sheet instead.
        XCTAssertNil(FoldLayout.viewsPanelWidth(fold: FoldLayout.foldOffset(idiom: .phone, windowWidth: 466)))
        XCTAssertNil(FoldLayout.viewsPanelWidth(fold: FoldLayout.foldOffset(idiom: .pad, windowWidth: 1180)))
    }

    // MARK: Put on page

    func testAnswerNoteGoesBesideTheSelectionOrUnderIt() {
        let page = CGSize(width: 595, height: 842)
        let side = StickyNote.side
        let beside = NotebookEditorModel.answerNoteOrigin(beside: CGRect(x: 60, y: 100, width: 200, height: 80), page: page, side: side)
        XCTAssertEqual(beside, CGPoint(x: 272, y: 100))
        // No room on the right: under the selection, kept on the page.
        let under = NotebookEditorModel.answerNoteOrigin(beside: CGRect(x: 400, y: 100, width: 180, height: 80), page: page, side: side)
        XCTAssertEqual(under.y, 192)
        XCTAssertLessThanOrEqual(under.x + side, page.width + 0.001)
    }

    // MARK: Views panel

    func testViewBodyLeavesTheFrontMatterOut() {
        let file = "---\nview: key-points\nmade: 2026-11-27\nfrom: v3\nengine: local\n---\n\n- The period depends on L [1]\n"
        XCTAssertEqual(NoteViewText.body(file), "- The period depends on L [1]")
        XCTAssertEqual(NoteViewText.body("# No front matter"), "# No front matter")
    }

    func testActionItemsKeepTheirChecks() {
        let items = NoteViewText.actionItems("Intro\n- [ ] Bring the stopwatch\n- [x] Measure L three times\n- plain line")
        XCTAssertEqual(items.map(\.text), ["Bring the stopwatch", "Measure L three times"])
        XCTAssertEqual(items.map(\.done), [false, true])
    }

    func testFooterNamesTheEngine() {
        TestLanguage.pinEnglish(for: self)
        XCTAssertEqual(NoteViewText.engineName("local"), "Local model")
        XCTAssertEqual(NoteViewText.engineName("system"), "System model")
        let view = AISavedView(name: "Key points", path: "Lab.views/Key points.md", view: "key-points", made: "today 10:42",
                               from: "v3", engine: "local", outOfDate: false)
        XCTAssertEqual(NoteViewText.meta(view), "Made on this device · Local model · today 10:42")
    }

    func testStubLibraryHasNoViewsYet() {
        let model = NoteViewsModel(service: service(), library: StubLibraryBackend.shared, path: "Lab.ink")
        MainActor.assumeIsolated { model.reload() }
        XCTAssertTrue(model.views.isEmpty)
        XCTAssertNil(model.current)
        XCTAssertFalse(model.specs.isEmpty)
    }
}
