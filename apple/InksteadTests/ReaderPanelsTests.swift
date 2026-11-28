// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The PDF reader's panels (flow 4): the Notes filter by kind (P6), the section a search keeps to, the chapter
/// headings over the pages, and the close spelling for a search without results.
@MainActor
final class ReaderPanelsTests: XCTestCase {
    private func mark(_ id: String, page: Int, kind: DocMarkKind = .highlight, note: String = "") -> DocHighlight {
        DocHighlight(id: id, page: page, rects: [], cfi: nil, quote: "quote \(id)", color: "#FFE066FF", note: note,
                     createdMs: 0, kind: kind)
    }

    // MARK: P6: Notes by kind

    func testHighlightsAreTheMarksOnTheText() {
        let filter = NotesKindFilter.highlights
        XCTAssertTrue(filter.shows(mark("a", page: 0)))
        XCTAssertTrue(filter.shows(mark("b", page: 0, kind: .underline)))
        XCTAssertTrue(filter.shows(mark("c", page: 0, kind: .strikethrough, note: "why")))
        XCTAssertFalse(filter.shows(mark("d", page: 0, kind: .note, note: "a note")))
        XCTAssertFalse(filter.showsInk)
    }

    func testNotesAreMarksWithANoteAndNotesOnTheirOwn() {
        let filter = NotesKindFilter.notes
        XCTAssertFalse(filter.shows(mark("a", page: 0)))
        XCTAssertFalse(filter.shows(mark("b", page: 0, note: "  \n")))
        XCTAssertTrue(filter.shows(mark("c", page: 0, note: "Check this")))
        XCTAssertTrue(filter.shows(mark("d", page: 0, kind: .note)))
        XCTAssertFalse(filter.showsInk)
    }

    func testEachKindListsOnlyItsPages() {
        let marks = [mark("a", page: 4), mark("b", page: 1, note: "n"), mark("c", page: 7, kind: .note)]
        let inked: Set<Int> = [2, 4]
        XCTAssertEqual(NotesKindFilter.all.pages(highlights: marks, inkedPages: inked), [1, 2, 4, 7])
        XCTAssertEqual(NotesKindFilter.highlights.pages(highlights: marks, inkedPages: inked), [1, 4])
        XCTAssertEqual(NotesKindFilter.notes.pages(highlights: marks, inkedPages: inked), [1, 7])
        XCTAssertEqual(NotesKindFilter.ink.pages(highlights: marks, inkedPages: inked), [2, 4])
        XCTAssertTrue(NotesKindFilter.all.showsInk)
        XCTAssertTrue(NotesKindFilter.ink.showsInk)
        XCTAssertEqual(NotesKindFilter.allCases, [.all, .highlights, .notes, .ink])
    }

    // MARK: Search: This section

    private let outline = [
        DocOutlineItem(index: 0, title: "4  Oscillations", level: 0, page: 100),
        DocOutlineItem(index: 1, title: "4.1  The simple pendulum", level: 1, page: 101),
        DocOutlineItem(index: 2, title: "4.2  Damped oscillations", level: 1, page: 108),
        DocOutlineItem(index: 3, title: "Worked example", level: 2, page: 110),
        DocOutlineItem(index: 4, title: "5  Waves", level: 0, page: 120),
    ]

    func testASectionRunsToTheNextEntryAtItsLevelOrAbove() {
        XCTAssertEqual(ReaderPanels.pages(of: outline[1], in: outline, pageCount: 486), 101..<108)
        // Its subsection belongs to it; the next chapter ends it.
        XCTAssertEqual(ReaderPanels.pages(of: outline[2], in: outline, pageCount: 486), 108..<120)
        XCTAssertEqual(ReaderPanels.pages(of: outline[0], in: outline, pageCount: 486), 100..<120)
        // The last chapter runs to the end of the book.
        XCTAssertEqual(ReaderPanels.pages(of: outline[4], in: outline, pageCount: 486), 120..<486)
    }

    func testASectionIsNamedByItsNumber() {
        XCTAssertEqual(ReaderPanels.sectionLabel("4.2  Damped oscillations"), "4.2")
        XCTAssertEqual(ReaderPanels.sectionLabel("4. Oscillations"), "4")
        XCTAssertEqual(ReaderPanels.sectionLabel("Worked example"), "Worked example")
    }

    // MARK: Pages under their chapter

    func testPagesRunUnderTheirChapterWithInsertedPagesBesideTheirPage() {
        let entries: [ReaderPageEntry] = [.pdf(0), .pdf(1), .inserted(id: "x", after: 1, number: 1), .pdf(2), .pdf(3)]
        let groups = ReaderPanels.chapterGroups(entries) { page in page < 2 ? nil : "Chapter 1" }
        XCTAssertEqual(groups.map { $0.heading }, [nil, "Chapter 1"])
        XCTAssertEqual(groups[0].entries, [.pdf(0), .pdf(1), .inserted(id: "x", after: 1, number: 1)])
        XCTAssertEqual(groups[1].entries, [.pdf(2), .pdf(3)])
    }

    // MARK: Did you mean

    func testTheCloseSpellingIsAWordTheBookHas() {
        let text = "A simple pendulum is a point mass hung from a light string."
        XCTAssertEqual(ReaderPanels.closeSpelling(for: "pendulm", guesses: ["pendula", "pendulum"], in: text), "pendulum")
        // A guess only inside another word does not count.
        XCTAssertNil(ReaderPanels.closeSpelling(for: "mas", guesses: ["ma"], in: "mass"))
        // A scan without text: the first guess.
        XCTAssertEqual(ReaderPanels.closeSpelling(for: "pendulm", guesses: ["pendulum"], in: nil), "pendulum")
        // Not for a phrase, nor the word itself.
        XCTAssertNil(ReaderPanels.closeSpelling(for: "simple pendulm", guesses: ["pendulum"], in: text))
        XCTAssertNil(ReaderPanels.closeSpelling(for: "Pendulum", guesses: ["pendulum"], in: text))
    }

    func testTheSpellCheckerOffersPendulum() throws {
        try XCTSkipUnless(AppSettings.shared.locale.language.languageCode?.identifier == "en", "the in-app language is not English")
        let guesses = ReaderPanels.spellingGuesses(for: "pendulm")
        try XCTSkipIf(guesses.isEmpty, "no spell checker language on this device")
        XCTAssertTrue(guesses.contains("pendulum"), "guesses: \(guesses)")
    }
}
