// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The New flashcard sheet of flow 6 (#185, owner decision 11A): Simple is a front and a back in
// seconds, Advanced picks the card type first. Each side is text for now. The model holds what
// the sheet needs and is tested without a screen.

/// Simple or Advanced; the last choice is remembered.
enum NewCardMode: String, CaseIterable, Hashable {
    case simple, advanced
}

/// The card types of the Advanced tiles. Only the first two are made here.
enum NewCardType: String, CaseIterable, Hashable, Identifiable {
    case questionAnswer, bothWays, fillBlank, typeAnswer, pictureCovers, handwriting

    var id: String { rawValue }

    /// The core can make it from two text sides.
    var isBuilt: Bool { self == .questionAnswer || self == .bothWays }
}

/// The two sides, for the focus.
enum NewCardField: Hashable {
    case front, back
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

    private let maker: NewCardMaker
    private let defaults: UserDefaults

    var mode: NewCardMode {
        didSet { defaults.set(mode.rawValue, forKey: Self.modeKey) }
    }
    var type: NewCardType = .questionAnswer
    var front = ""
    var back = ""
    var focus: NewCardField? = .front
    /// Deck files to choose from, the chosen one among them.
    private(set) var decks: [String]
    var deckFile: String {
        didSet {
            guard deckFile != oldValue else { return }
            defaults.set(deckFile, forKey: Self.deckKey)
            added = 0
            deckCards = maker.count(deckFile)
        }
    }
    /// Cards added to the chosen deck since the sheet opened.
    private(set) var added = 0
    /// Cards in the chosen deck now.
    private(set) var deckCards = 0
    /// The card added last, for Undo, and how many cards it made (two for Both ways).
    private(set) var lastMade: MadeCardInfo?
    private(set) var lastMadeCount = 0
    var errorMessage: String?

    /// `deckFiles` are the `.md` files of `Flashcards/`.
    init(maker: NewCardMaker, deckFiles: [String], defaults: UserDefaults = .standard) {
        self.maker = maker
        self.defaults = defaults
        mode = defaults.string(forKey: Self.modeKey).flatMap(NewCardMode.init(rawValue:)) ?? .simple
        let remembered = defaults.string(forKey: Self.deckKey)
        let files = deckFiles.isEmpty ? [Self.firstDeck] : deckFiles
        decks = files
        deckFile = remembered.flatMap { files.contains($0) ? $0 : nil } ?? files[0]
        deckCards = maker.count(deckFile)
    }

    /// The deck's name from its file: `Flashcards/Cell biology.md` is "Cell biology".
    var deckName: String { OnlyMade.deckName(deckFile) }

    /// Both sides have words, and the type can be made here.
    var canAdd: Bool {
        !front.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !back.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (mode == .simple || type.isBuilt)
    }

    /// Something typed that closing would lose; swipe down asks nothing only without it.
    var hasDraft: Bool {
        !front.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !back.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Return in Front moves to Back.
    func submitFront() {
        focus = .back
    }

    /// Return in Back adds the card (when both sides have words).
    @discardableResult
    func submitBack() -> MadeCardInfo? {
        canAdd ? add() : nil
    }

    /// Adds the card to the deck. The sides clear and the focus goes back to Front, so the next
    /// card can be typed at once.
    @discardableResult
    func add() -> MadeCardInfo? {
        guard canAdd else { return nil }
        let bothWays = mode == .advanced && type == .bothWays
        let card = NewInkCardInfo(
            question: .text(front.trimmingCharacters(in: .whitespacesAndNewlines)),
            answer: .text(back.trimmingCharacters(in: .whitespacesAndNewlines)),
            deckFile: deckFile, bothWays: bothWays, includeBackground: false
        )
        do {
            let made = try maker.make(card)
            let n = bothWays ? 2 : 1
            added += n
            deckCards += n
            lastMade = made
            lastMadeCount = n
            front = ""
            back = ""
            focus = .front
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
        lastMade = nil
        lastMadeCount = 0
    }

    /// The toast went: Undo is no longer offered.
    func forgetLast() {
        lastMade = nil
        lastMadeCount = 0
    }
}
