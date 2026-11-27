// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The New flashcard sheet's model (#185): Simple and Advanced, a handwritten side (F9), the shelf decks first (F8),
/// Add card, Return, Undo, and a card that survives the sheet being swiped away (F11).
@MainActor
final class NewCardTests: XCTestCase {
    /// Deck files in memory: makes and removes cards and counts the calls.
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
        NewCardModel.kept = nil
    }

    override func tearDown() {
        NewCardModel.kept = nil
        super.tearDown()
    }

    private func model(_ decks: FakeDecks, files: [String] = [], names: [String: String] = [:], deck: String? = nil) -> NewCardModel {
        NewCardModel(maker: decks.maker, deckFiles: files, names: names, initialDeck: deck, defaults: defaults)
    }

    /// One short stroke written in a side's area.
    private func write(_ ink: ScratchModel) {
        let points = (0..<4).map { InkSample(x: Float($0) * 5, y: 10, pressure: 0.5, altitude: -1, azimuth: .nan, tMs: UInt32($0) * 8) }
        ink.add(points, outline: [0, 9, 15, 9, 15, 11, 0, 11])
    }

    func testSimpleIsTheDefaultAndTheModeIsRemembered() {
        let decks = FakeDecks()
        let first = model(decks)
        XCTAssertEqual(first.mode, .simple)
        XCTAssertEqual(first.frontFace, .text)
        XCTAssertEqual(first.backFace, .text)
        first.mode = .advanced
        XCTAssertEqual(model(decks).mode, .advanced)
    }

    func testANewLibraryGetsTheCardsDeckAndTheDeckIsRemembered() {
        let decks = FakeDecks()
        let empty = model(decks)
        XCTAssertEqual(empty.deckFile, "Flashcards/Cards.md")
        XCTAssertEqual(empty.deckName, "Cards")

        let files = ["Flashcards/Cell biology.md", "Flashcards/Genetics.md"]
        let m = model(decks, files: files)
        XCTAssertEqual(m.deckFile, "Flashcards/Cell biology.md")
        m.selectDeck("Flashcards/Genetics.md")
        XCTAssertEqual(model(decks, files: files).deckFile, "Flashcards/Genetics.md")
        // A remembered deck that is gone falls back to the first.
        XCTAssertEqual(model(decks, files: ["Flashcards/Other.md"]).deckFile, "Flashcards/Other.md")
    }

    func testShelfDecksComeFirstUnderTheirNamesAndANewDeckIsChosen() {
        let decks = FakeDecks()
        let m = model(decks, files: ["Biology/Cells.md", "Flashcards/Genetics.md", "Biology/Cells.md"],
                      names: ["Biology/Cells.md": "Cell biology"], deck: "Flashcards/Physics.md")
        XCTAssertEqual(m.decks, ["Biology/Cells.md", "Flashcards/Genetics.md", "Flashcards/Physics.md"])
        XCTAssertEqual(m.name(of: "Biology/Cells.md"), "Cell biology")
        XCTAssertEqual(m.name(of: "Flashcards/Genetics.md"), "Genetics")
        // A deck just made is chosen even before its first card.
        XCTAssertEqual(m.deckFile, "Flashcards/Physics.md")
        XCTAssertEqual(m.deckCards, 0)
    }

    func testAddNeedsBothSides() {
        let m = model(FakeDecks())
        XCTAssertFalse(m.canAdd)
        XCTAssertFalse(m.hasDraft)
        m.front = "Mitochondria"
        XCTAssertFalse(m.canAdd)
        m.back = "   "
        XCTAssertFalse(m.canAdd)
        m.back = "Makes energy"
        XCTAssertTrue(m.canAdd)
        XCTAssertTrue(m.hasDraft)
    }

    func testTextFrontAndHandwrittenBack() throws {
        let decks = FakeDecks()
        let m = model(decks)
        m.front = "  What does the mitochondrion make?  "
        m.setFace(.handwriting, of: .back)
        XCTAssertEqual(m.backFace, .handwriting)
        // Typed words on a handwriting side don't count: the side is its ink.
        m.back = "ATP"
        XCTAssertFalse(m.canAdd, "an empty writing area is an empty side")
        write(m.backInk)
        XCTAssertTrue(m.canAdd)

        let made = try XCTUnwrap(m.add())
        XCTAssertEqual(made.deckFile, "Flashcards/Cards.md")
        let card = try XCTUnwrap(decks.made.first)
        XCTAssertEqual(card.question, .text("What does the mitochondrion make?"))
        guard case .written(let strokes) = card.answer else { return XCTFail("the back is not handwriting: \(card.answer)") }
        XCTAssertEqual(strokes.count, 1)
        XCTAssertEqual(strokes.first?.points.count, 4)
        XCTAssertFalse(card.bothWays)
        // Ready for the next card: the sides clear, the faces stay.
        XCTAssertEqual(m.front, "")
        XCTAssertTrue(m.backInk.isEmpty)
        XCTAssertEqual(m.backFace, .handwriting)
        XCTAssertEqual(m.focus, .front)
        XCTAssertEqual(m.added, 1)
    }

    func testHandwrittenFrontAndTypedBack() throws {
        let decks = FakeDecks()
        let m = model(decks)
        m.setFace(.handwriting, of: .front)
        XCTAssertNil(m.focus, "no keyboard for a handwritten side")
        write(m.frontInk)
        m.back = "Ribosome"
        _ = try XCTUnwrap(m.add())
        guard case .written = decks.made.first?.question else { return XCTFail("the front is not handwriting") }
        XCTAssertEqual(decks.made.first?.answer, .text("Ribosome"))
        XCTAssertNil(m.focus, "the focus stays off the keyboard while the front is handwriting")
    }

    func testReturnMovesToTheBackThenAdds() {
        let decks = FakeDecks()
        let m = model(decks)
        m.front = "Osmosis"
        m.submitFront()
        XCTAssertEqual(m.focus, .back)
        XCTAssertNil(m.submitBack(), "an empty back adds nothing")
        m.back = "Water through a membrane"
        XCTAssertNotNil(m.submitBack())
        XCTAssertEqual(decks.made.count, 1)
    }

    func testCountsAndUndo() throws {
        let decks = FakeDecks()
        decks.cards["Flashcards/Cards.md"] = ["old1", "old2"]
        let m = model(decks)
        XCTAssertEqual(m.deckCards, 2)
        m.front = "A"
        m.back = "B"
        let made = try XCTUnwrap(m.add())
        XCTAssertEqual(m.added, 1)
        XCTAssertEqual(m.deckCards, 3)
        XCTAssertEqual(m.lastMade, made)
        m.undo()
        XCTAssertEqual(decks.removed, [made])
        XCTAssertEqual(m.added, 0)
        XCTAssertEqual(m.deckCards, 2)
        XCTAssertNil(m.lastMade)
        // Undo again does nothing.
        m.undo()
        XCTAssertEqual(decks.removed.count, 1)
    }

    func testAdvancedBothWaysMakesTwoAndOnlyBuiltTypesCanBePicked() throws {
        let decks = FakeDecks()
        let m = model(decks)
        m.mode = .advanced
        m.selectType(.typeAnswer)
        XCTAssertEqual(m.type, .questionAnswer, "a type that isn't made yet can't be picked")
        m.selectType(.bothWays)
        m.front = "Hund"
        m.back = "Dog"
        _ = try XCTUnwrap(m.add())
        XCTAssertEqual(decks.made.first?.bothWays, true)
        XCTAssertEqual(m.added, 2)
        XCTAssertTrue(NewCardType.handwriting.isMadeOnPage)
        XCTAssertTrue(NewCardType.pictureCovers.isMadeOnPage)
    }

    func testATypedCardSurvivesSwipingTheSheetAway() {
        let decks = FakeDecks()
        let m = model(decks)
        m.front = "Krebs cycle"
        m.setFace(.handwriting, of: .back)
        write(m.backInk)
        // Swiped away: kept, and the next + opens the same card.
        m.keep()
        XCTAssertTrue(NewCardModel.kept === m)
        var made = 0
        let again = NewCardModel.reopen { made += 1; return self.model(decks) }
        XCTAssertTrue(again === m)
        XCTAssertEqual(made, 0)
        XCTAssertEqual(again?.front, "Krebs cycle")
        XCTAssertFalse(again?.backInk.isEmpty ?? true)

        // Done or Close: nothing is kept, and a later swipe-away of that sheet keeps nothing either.
        m.letGo()
        m.keep()
        XCTAssertNil(NewCardModel.kept)
        let fresh = NewCardModel.reopen { made += 1; return self.model(decks) }
        XCTAssertFalse(fresh === m)
        XCTAssertEqual(made, 1)
        XCTAssertEqual(fresh?.front, "")
    }

    func testAnEmptySheetIsNotKept() {
        let m = model(FakeDecks())
        m.keep()
        XCTAssertNil(NewCardModel.kept)
    }

    func testAKeptCardMovesToANewDeck() {
        let decks = FakeDecks()
        let m = model(decks, files: ["Flashcards/Cell biology.md"])
        m.front = "Cytoplasm"
        m.keep()
        // New deck › Create with a kept card: the card stays and goes to the new deck when that deck is offered.
        let other = NewCardModel.reopen(initialDeck: "Flashcards/Cell biology.md") { self.model(decks) }
        XCTAssertTrue(other === m)
        let genetics = NewCardModel.reopen(initialDeck: "Flashcards/Genetics.md") {
            self.model(decks, files: ["Flashcards/Cell biology.md"], deck: "Flashcards/Genetics.md")
        }
        XCTAssertFalse(genetics === m, "a deck the kept sheet doesn't list opens a new sheet on it")
        XCTAssertEqual(genetics?.deckFile, "Flashcards/Genetics.md")
    }
}
