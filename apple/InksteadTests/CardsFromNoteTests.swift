// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// LRN-16, cards from a whole note: the draft list's words (f6-m12 "Cards from this note") and which notes can make
/// cards. Nothing joins a deck before Keep; the core's tests cover the drafts and the deck file.
final class CardsFromNoteTests: XCTestCase {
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

    private func draft(_ q: String, _ a: String, cloze: Bool = false, already: Bool = false, keep: Bool = true) -> AICardDraft {
        AICardDraft(cloze: cloze, question: q, answer: a, source: "Physics/Pendulum lab#p-2", sourceLabel: "Pendulum lab, p. 2",
                    alreadyInDeck: already, keep: keep)
    }

    func testTheCountAndTheKeepButtonFollowTheTicks() {
        let drafts = [draft("What sets the period?", "Its length and g."), draft("Mass?", "No.", keep: false)]
        XCTAssertEqual(CardDraftText.count(drafts), "2 cards · 1 kept")
        XCTAssertEqual(CardDraftText.keepButton(drafts, deck: "Physics"), "Keep 1 in Physics")
    }

    func testAClozeShowsItsGap() {
        let cloze = draft("T = 2π √(L / {{g}})", "g", cloze: true)
        XCTAssertEqual(CardDraftText.question(cloze), "T = 2π √(L / …)")
        XCTAssertEqual(CardDraftText.detail(cloze, deck: "Physics"), "g · Cloze · Pendulum lab, p. 2")
    }

    func testACardAlreadyInTheDeckSaysSo() {
        let known = draft("What did we measure at L = 0.50 m?", "1.43 s", already: true)
        XCTAssertEqual(CardDraftText.detail(known, deck: "Physics"), "1.43 s · Already in Physics · Pendulum lab, p. 2")
    }

    func testTheAmountLine() {
        XCTAssertEqual(CardDraftText.amount(AICardsSettings(perThousandWords: 8, types: "both")),
                       "About 8 per 1,000 words · questions and cloze")
        XCTAssertEqual(CardDraftText.amount(AICardsSettings(perThousandWords: 5, types: "cloze")), "About 5 per 1,000 words · cloze")
    }

    func testTheKeptLine() {
        XCTAssertEqual(CardDraftText.kept(5, deck: "Physics"), "5 cards added to Physics. First review today.")
    }

    /// With no search the picker lists the recents, then the other notes once each, up to the limit: a library
    /// where nothing was opened yet still has notes to pick (M12d).
    func testThePickerListsTheRecentsThenTheOtherNotes() {
        func entry(_ path: String) -> LibraryEntry {
            LibraryEntry(path: path, name: path, kind: .note, parent: "", modifiedMs: 0, createdMs: 0, size: 0, childCount: 0)
        }
        let all = ["A.md", "B.md", "C.md", "D.md"].map(entry)
        XCTAssertEqual(AllNotes.recentsFirst([], then: all, limit: 60).map(\.path), ["A.md", "B.md", "C.md", "D.md"])
        XCTAssertEqual(AllNotes.recentsFirst([entry("C.md")], then: all, limit: 60).map(\.path),
                       ["C.md", "A.md", "B.md", "D.md"], "a recent listed twice")
        XCTAssertEqual(AllNotes.recentsFirst([entry("C.md")], then: all, limit: 2).map(\.path), ["C.md", "A.md"])
    }

    func testNotebooksNotesAndPDFsMakeCards() {
        func entry(_ path: String, _ kind: EntryKind) -> LibraryEntry {
            LibraryEntry(path: path, name: path, kind: kind, parent: "", modifiedMs: 0, createdMs: 0, size: 0, childCount: 0)
        }
        XCTAssertTrue(CardDraftText.canMakeCards(entry("Lab.ink", .notebook)))
        XCTAssertTrue(CardDraftText.canMakeCards(entry("Pendulum.md", .note)))
        XCTAssertTrue(CardDraftText.canMakeCards(entry("Lecture 4.pdf", .file)))
        XCTAssertFalse(CardDraftText.canMakeCards(entry("photo.jpg", .file)))
        XCTAssertFalse(CardDraftText.canMakeCards(entry("Physics", .folder)))
    }
}
