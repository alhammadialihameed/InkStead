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
}
