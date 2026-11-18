// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The New flashcard sheet's model (#185): Simple and Advanced, Add card, Return and Undo.
@MainActor
final class NewCardTests: XCTestCase {
    /// A deck file in memory: makes and removes cards and counts the calls.
    final class FakeDecks {
        var cards: [String: [String]] = [:]
        var made: [NewInkCardInfo] = []
        var removed: [MadeCardInfo] = []

        var maker: NewCardMaker {
            NewCardMaker(
                make: { card in
                    self.made.append(card)
                    let block = "c\(self.made.count)"
                    self.cards[card.deckFile, default: []].append(block)
                    if card.bothWays { self.cards[card.deckFile, default: []].append(block + "r") }
                    return MadeCardInfo(deckFile: card.deckFile, block: block, line: self.made.count)
                },
                remove: { made in
                    self.removed.append(made)
                    let before = self.cards[made.deckFile]?.count ?? 0
                    self.cards[made.deckFile]?.removeAll { $0 == made.block || $0 == made.block + "r" }
                    return (self.cards[made.deckFile]?.count ?? 0) < before
                },
                count: { self.cards[$0]?.count ?? 0 }
            )
        }
    }

    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "NewCardTests")
        defaults.removePersistentDomain(forName: "NewCardTests")
    }

    func testSimpleIsTheDefaultAndTheModeIsRemembered() {
        let decks = FakeDecks()
        let model = NewCardModel(maker: decks.maker, deckFiles: [], defaults: defaults)
        XCTAssertEqual(model.mode, .simple)
        model.mode = .advanced
        let again = NewCardModel(maker: decks.maker, deckFiles: [], defaults: defaults)
        XCTAssertEqual(again.mode, .advanced)
    }

    func testANewLibraryGetsTheCardsDeckAndTheDeckIsRemembered() {
        let decks = FakeDecks()
        let empty = NewCardModel(maker: decks.maker, deckFiles: [], defaults: defaults)
        XCTAssertEqual(empty.deckFile, "Flashcards/Cards.md")
        XCTAssertEqual(empty.deckName, "Cards")

        let files = ["Flashcards/Cell biology.md", "Flashcards/Genetics.md"]
        let model = NewCardModel(maker: decks.maker, deckFiles: files, defaults: defaults)
        XCTAssertEqual(model.deckFile, "Flashcards/Cell biology.md")
        model.deckFile = "Flashcards/Genetics.md"
        XCTAssertEqual(NewCardModel(maker: decks.maker, deckFiles: files, defaults: defaults).deckFile, "Flashcards/Genetics.md")
        // A remembered deck that is gone falls back to the first.
        XCTAssertEqual(NewCardModel(maker: decks.maker, deckFiles: ["Flashcards/Other.md"], defaults: defaults).deckFile, "Flashcards/Other.md")
    }

    func testAddNeedsBothSides() {
        let model = NewCardModel(maker: FakeDecks().maker, deckFiles: [], defaults: defaults)
        XCTAssertFalse(model.canAdd)
        model.front = "Mitochondria"
        XCTAssertFalse(model.canAdd)
        model.back = "   "
        XCTAssertFalse(model.canAdd)
        model.back = "Makes energy"
        XCTAssertTrue(model.canAdd)
        XCTAssertTrue(model.hasDraft)
    }

    func testAddClearsTheSidesAndCounts() throws {
        let decks = FakeDecks()
        let model = NewCardModel(maker: decks.maker, deckFiles: ["Flashcards/Cell biology.md"], defaults: defaults)
        XCTAssertEqual(model.deckCards, 0)
        model.front = " Mitochondria "
        model.back = "Makes energy"
        model.focus = .back
        let made = try XCTUnwrap(model.add())
        XCTAssertEqual(made.deckFile, "Flashcards/Cell biology.md")
        XCTAssertEqual(decks.made.first?.question, .text("Mitochondria"))
        XCTAssertEqual(decks.made.first?.answer, .text("Makes energy"))
        XCTAssertEqual(decks.made.first?.bothWays, false)
        XCTAssertEqual(decks.made.first?.includeBackground, false)
        XCTAssertEqual(model.front, "")
        XCTAssertEqual(model.back, "")
        XCTAssertEqual(model.focus, .front)
        XCTAssertEqual(model.added, 1)
        XCTAssertEqual(model.deckCards, 1)
        XCTAssertEqual(model.lastMade, made)
        XCTAssertFalse(model.hasDraft)
    }

    func testReturnOnFrontMovesToBackAndOnBackAdds() {
        let decks = FakeDecks()
        let model = NewCardModel(maker: decks.maker, deckFiles: [], defaults: defaults)
        model.front = "Nucleus"
        model.submitFront()
        XCTAssertEqual(model.focus, .back)
        XCTAssertNil(model.submitBack(), "an empty back adds nothing")
        XCTAssertTrue(decks.made.isEmpty)
        model.back = "Holds the DNA"
        XCTAssertNotNil(model.submitBack())
        XCTAssertEqual(decks.made.count, 1)
        XCTAssertEqual(model.focus, .front)
    }

    func testUndoRemovesTheLastCardAndLowersTheCount() {
        let decks = FakeDecks()
        let model = NewCardModel(maker: decks.maker, deckFiles: [], defaults: defaults)
        for (q, a) in [("A", "1"), ("B", "2")] {
            model.front = q
            model.back = a
            model.add()
        }
        XCTAssertEqual(model.added, 2)
        model.undo()
        XCTAssertEqual(decks.removed.map(\.block), ["c2"])
        XCTAssertEqual(model.added, 1)
        XCTAssertEqual(model.deckCards, 1)
        XCTAssertNil(model.lastMade)
        model.undo()
        XCTAssertEqual(decks.removed.count, 1, "Undo only takes back the card of the toast")
    }

    func testAdvancedBothWaysMakesTwoCards() {
        let decks = FakeDecks()
        let model = NewCardModel(maker: decks.maker, deckFiles: [], defaults: defaults)
        model.mode = .advanced
        model.type = .bothWays
        model.front = "Hund"
        model.back = "Dog"
        model.add()
        XCTAssertEqual(decks.made.first?.bothWays, true)
        XCTAssertEqual(model.added, 2)
        model.undo()
        XCTAssertEqual(model.added, 0)
    }

    func testOnlyTheTwoTextTypesAreBuilt() {
        XCTAssertEqual(NewCardType.allCases.filter(\.isBuilt), [.questionAnswer, .bothWays])
        let model = NewCardModel(maker: FakeDecks().maker, deckFiles: [], defaults: defaults)
        model.mode = .advanced
        model.type = .typeAnswer
        model.front = "x"
        model.back = "y"
        XCTAssertFalse(model.canAdd)
    }

    func testAFailedAddKeepsTheSides() {
        var maker = FakeDecks().maker
        maker.make = { _ in throw StubError.invalid("no core") }
        let model = NewCardModel(maker: maker, deckFiles: [], defaults: defaults)
        model.front = "Q"
        model.back = "A"
        XCTAssertNil(model.add())
        XCTAssertEqual(model.front, "Q")
        XCTAssertEqual(model.added, 0)
        XCTAssertNotNil(model.errorMessage)
    }
}
