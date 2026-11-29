// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The note's side panel (LRN-16, AUD-26): "Make cards from this note" takes the deck named like the note's folder.
@MainActor
final class NoteSidePanelTests: XCTestCase {
    private func entry(_ path: String, parent: String) -> LibraryEntry {
        LibraryEntry(path: path, name: path, kind: .notebook, parent: parent, modifiedMs: 0, createdMs: 0, size: 0, childCount: 0)
    }

    func testTheDeckOfTheNotesFolder() {
        let decks = [(file: "Flashcards/Biology.md", name: "Biology"), (file: "Flashcards/Physics.md", name: "Physics")]
        XCTAssertEqual(CardsFromNoteModel.deck(for: entry("School/Physics/Lab.ink", parent: "School/Physics"), in: decks),
                       "Flashcards/Physics.md")
        XCTAssertEqual(CardsFromNoteModel.deck(for: entry("physics/Lab.ink", parent: "physics"), in: decks), "Flashcards/Physics.md")
        XCTAssertNil(CardsFromNoteModel.deck(for: entry("Lab.ink", parent: ""), in: decks), "a note at the top has no folder deck")
        XCTAssertNil(CardsFromNoteModel.deck(for: entry("Art/Lab.ink", parent: "Art"), in: decks))
    }

    /// "Make cards from this view": the view's file is the source, a Markdown note in the views folder, as private as
    /// its note; the deck still comes from the note's folder (HarmonyOS #930, Android #939).
    func testAViewMakesCardsAsANoteInItsNotesDeck() {
        var note = entry("School/Physics/Lab.ink", parent: "School/Physics")
        note.notebookID = "nb-1"
        note.encrypted = true
        let view = AISavedView(name: "Key points", path: "School/Physics/Lab.views/Key points.md", view: "key-points",
                               made: "", from: "", engine: "", outOfDate: false)
        let source = CardsFromNoteModel.viewEntry(view, of: note)
        XCTAssertEqual(source.path, view.path)
        XCTAssertEqual(source.kind, .note, "a view is read as a Markdown note, not recognized as a notebook")
        XCTAssertNil(source.notebookID)
        XCTAssertEqual(source.parent, "School/Physics/Lab.views")
        XCTAssertTrue(source.encrypted, "a view of an encrypted note is private too")
        let decks = [(file: "Flashcards/Physics.md", name: "Physics")]
        XCTAssertEqual(CardsFromNoteModel.deck(for: note, in: decks), "Flashcards/Physics.md")
        XCTAssertNil(CardsFromNoteModel.deck(for: source, in: decks), "the views folder names no deck: the note's is used")
    }
}
