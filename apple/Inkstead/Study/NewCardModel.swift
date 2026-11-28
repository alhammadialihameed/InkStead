// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The New flashcard sheet of flow 6 (#185, owner decision 11A, Ali's beta decision): Simple is a front and a back
// in seconds, and either side may be handwriting (F9); Advanced picks the card type first. The decks are the shelf's
// first, then the files of Flashcards/ (F8). A card typed before the sheet was swiped away comes back until Done or
// Close (F11). The model holds what the sheet needs and is tested without a screen.

/// Simple or Advanced; the last choice is remembered.
enum NewCardMode: String, CaseIterable, Hashable {
    case simple, advanced
}

/// The card types of the Advanced tiles, in the design's order. Only the first two are made in the sheet; From
/// handwriting and Picture with covers are made on a page.
enum NewCardType: String, CaseIterable, Hashable, Identifiable {
    case questionAnswer, bothWays, typeAnswer, fillBlank, pictureCovers, handwriting

    var id: String { rawValue }

    /// The sheet can make it from its two sides.
    var isBuilt: Bool { self == .questionAnswer || self == .bothWays }

    /// Made on a page instead: the sheet closes and the card maker opens there.
    var isMadeOnPage: Bool { self == .pictureCovers || self == .handwriting }
}

/// The two sides, for the focus.
enum NewCardField: Hashable {
    case front, back
}

/// What a side holds: typed words or handwriting (a picture comes later, F9).
enum NewCardFace: String, CaseIterable, Hashable {
    case text, handwriting
}

/// What the sheet calls on the library; a struct of closures so tests can count the calls.
struct NewCardMaker {
    var make: (NewInkCardInfo) throws -> MadeCardInfo
    var remove: (MadeCardInfo) throws -> Bool
    /// How many cards a deck file holds now (0 when it doesn't exist yet).
    var count: (String) -> Int

    static func of(_ study: StudyBackend) -> NewCardMaker {
        NewCardMaker(
            make: { try study.makeInkCard($0) },
            remove: { try study.removeCard(deckFile: $0.deckFile, block: $0.block) },
            count: { file in ((try? study.cardMarks(file)) ?? []).reduce(0) { $0 + max(1, $1.sides) } }
        )
    }
}

@MainActor
@Observable
final class NewCardModel: Identifiable {
    let id = UUID()
    static let modeKey = "study.newCard.mode"
    static let deckKey = "study.newCard.deck"
    /// The deck a library without one gets.
    static let firstDeck = "Flashcards/Cards.md"

    /// The sheet that was swiped away with a card on it (F11): it opens again as it was until Done or Close.
    static var kept: NewCardModel?

    private let maker: NewCardMaker
    private let defaults: UserDefaults

    var mode: NewCardMode {
        didSet { defaults.set(mode.rawValue, forKey: Self.modeKey) }
    }
    private(set) var type: NewCardType = .questionAnswer
    var front = ""
    var back = ""
    var frontFace = NewCardFace.text
    var backFace = NewCardFace.text
    /// The handwriting of each side, kept while its face is Text too, so switching back loses nothing.
    let frontInk: ScratchModel
    let backInk: ScratchModel
    var focus: NewCardField? = .front
    /// Deck files to choose from, the chosen one among them: the shelf decks' files first, then `Flashcards/`.
    private(set) var decks: [String]
    /// Shelf decks' names by their file, for decks kept in notes outside `Flashcards/` (F8).
    private let names: [String: String]
    private(set) var deckFile: String
    /// Cards added to the chosen deck since the sheet opened.
    private(set) var added = 0
    /// Cards in the chosen deck now.
    private(set) var deckCards = 0
    /// The card added last, for Undo, and how many cards it made (two for Both ways).
    private(set) var lastMade: MadeCardInfo?
    private(set) var lastMadeCount = 0
    /// Counts of decks chosen before, with the cards added and undone here.
    @ObservationIgnored private var known: [String: Int] = [:]
    var errorMessage: String?
    /// Done, Cancel or Close was used: the sheet's dismissal keeps nothing.
    private(set) var closed = false

    /// - Parameters:
    ///   - deckFiles: the shelf decks' files, then the `.md` files of `Flashcards/`.
    ///   - names: the shelf decks' names by their file.
    ///   - initialDeck: the deck to start on (a deck just made); else the last one used.
    init(maker: NewCardMaker, deckFiles: [String], names: [String: String] = [:], initialDeck: String? = nil,
         defaults: UserDefaults = .standard) {
        self.maker = maker
        self.defaults = defaults
        self.names = names
        frontInk = ScratchModel()
        backInk = ScratchModel()
        mode = defaults.string(forKey: Self.modeKey).flatMap(NewCardMode.init(rawValue:)) ?? .simple
        var files: [String] = []
        for file in deckFiles where !files.contains(file) { files.append(file) }
        if let initialDeck, !initialDeck.isEmpty, !files.contains(initialDeck) { files.append(initialDeck) }
        if files.isEmpty { files = [Self.firstDeck] }
        decks = files
        let remembered = defaults.string(forKey: Self.deckKey).flatMap { files.contains($0) ? $0 : nil }
        deckFile = initialDeck.flatMap { files.contains($0) ? $0 : nil } ?? remembered ?? files[0]
        deckCards = maker.count(deckFile)
    }

    /// A deck file's name: its shelf deck's name, else the file's name (`Flashcards/Cell biology.md` is "Cell biology").
    func name(of file: String) -> String { names[file] ?? OnlyMade.deckName(file) }

    var deckName: String { name(of: deckFile) }

    func selectDeck(_ file: String) {
        guard file != deckFile, decks.contains(file) else { return }
        known[deckFile] = deckCards
        deckFile = file
        defaults.set(file, forKey: Self.deckKey)
        added = 0
        deckCards = known[file] ?? maker.count(file)
        forgetLast()
    }

    /// Only the types that can be made here can be picked.
    func selectType(_ type: NewCardType) {
        if type.isBuilt { self.type = type }
    }

    func face(_ field: NewCardField) -> NewCardFace {
        field == .front ? frontFace : backFace
    }

    func setFace(_ face: NewCardFace, of field: NewCardField) {
        if field == .front { frontFace = face } else { backFace = face }
        focus = face == .text ? field : nil
    }

    func ink(_ field: NewCardField) -> ScratchModel {
        field == .front ? frontInk : backInk
    }

    /// A side as the core takes it, or nil while it is empty.
    func side(_ field: NewCardField) -> InkCardSide? {
        switch face(field) {
        case .text:
            let words = (field == .front ? front : back).trimmingCharacters(in: .whitespacesAndNewlines)
            return words.isEmpty ? nil : .text(words)
        case .handwriting:
            let ink = ink(field)
            return ink.isEmpty ? nil : .written(ink.strokes)
        }
    }

    /// Both sides hold something, and the type can be made here.
    var canAdd: Bool {
        side(.front) != nil && side(.back) != nil && (mode == .simple || type.isBuilt)
    }

    /// Something typed or written that closing would lose.
    var hasDraft: Bool {
        !front.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !back.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !frontInk.isEmpty || !backInk.isEmpty
    }

    /// Return in Front moves to Back (or ends typing when Back is handwriting).
    func submitFront() {
        focus = backFace == .text ? .back : nil
    }

    /// Return in Back adds the card (when both sides hold something).
    @discardableResult
    func submitBack() -> MadeCardInfo? {
        canAdd ? add() : nil
    }

    /// The card Add card makes, or nil while a side is empty.
    func cardToAdd() -> NewInkCardInfo? {
        guard canAdd, let question = side(.front), let answer = side(.back) else { return nil }
        return NewInkCardInfo(
            question: question, answer: answer, deckFile: deckFile,
            bothWays: mode == .advanced && type == .bothWays, includeBackground: false
        )
    }

    /// Adds the card to the deck. The sides clear and the focus goes back to Front, so the next card can be made
    /// at once; the faces stay as they were.
    @discardableResult
    func add() -> MadeCardInfo? {
        guard let card = cardToAdd() else { return nil }
        do {
            let made = try maker.make(card)
            let n = card.bothWays ? 2 : 1
            added += n
            deckCards += n
            lastMade = made
            lastMadeCount = n
            front = ""
            back = ""
            frontInk.clear()
            backInk.clear()
            focus = frontFace == .text ? .front : nil
            errorMessage = nil
            return made
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Undo on the toast: the card added last goes again.
    func undo() {
        guard let made = lastMade else { return }
        do {
            if try maker.remove(made) {
                added = max(0, added - lastMadeCount)
                deckCards = max(0, deckCards - lastMadeCount)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        forgetLast()
    }

    /// The toast went: Undo is no longer offered.
    func forgetLast() {
        lastMade = nil
        lastMadeCount = 0
    }

    // MARK: Kept card (F11)

    /// The sheet was swiped away or tapped outside: what was typed or written stays for the next time.
    func keep() {
        guard !closed else { return }
        Self.kept = hasDraft ? self : nil
    }

    /// Done, Cancel or Close: nothing is kept.
    func letGo() {
        closed = true
        if Self.kept === self { Self.kept = nil }
    }

    /// The sheet to open: the kept one when there is one (on `initialDeck` when asked for a deck), else `make()`.
    static func reopen(initialDeck: String? = nil, make: () -> NewCardModel?) -> NewCardModel? {
        if let kept, kept.hasDraft {
            if let initialDeck, kept.decks.contains(initialDeck) { kept.selectDeck(initialDeck) }
            if initialDeck == nil || kept.deckFile == initialDeck { return kept }
        }
        kept = nil
        return make()
    }
}
