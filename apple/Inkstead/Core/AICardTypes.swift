// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// LRN-16: cards from a whole note. The core writes the prompt, checks each
// answer against the note and writes kept cards into the deck file like
// hand-made cards; the draft list is native (Phase 4). Nothing joins a deck
// before the person keeps it, and drafts are not stored.
//
// Privacy: made by the engine chosen for cards (the local model by
// default); an external engine only after the consent sheet (AUD-20).

struct AICardDraft: Hashable {
    var cloze: Bool
    /// The question, or the cloze sentence with `{{gap}}`.
    var question: String
    var answer: String
    /// The link back: `Biology/Cells#Nucleus`.
    var source: String
    var sourceLabel: String
    var alreadyInDeck: Bool
    var keep: Bool
}

struct AICardDrafts: Equatable {
    var cards: [AICardDraft] = []
    /// Dropped because their answer is not in the note.
    var dropped: UInt32 = 0
}

struct AICardsSettings: Equatable {
    var perThousandWords: UInt32 = 8
    /// `both`, `questions` or `cloze`.
    var types = "both"
}

protocol AICardsService: AnyObject {
    /// Blocking: gathers the note's sources. Run the plan, then `cardDrafts`.
    func prepareCards(path: String, key: String?) throws -> AIPlanBackend
    func cardDrafts(_ plan: AIPlanBackend, deckFile: String?) throws -> AICardDrafts
    /// Writes the ticked cards; returns how many were added.
    func keepCards(deckFile: String, deckName: String, cards: [AICardDraft]) throws -> UInt32
    /// True when ticked cards come from an encrypted note or a locked notebook and the deck is not
    /// encrypted: `keepCards` refuses them, and the draft list offers "Keep in this deck anyway".
    func cardsLeaveEncryption(deckFile: String, cards: [AICardDraft]) -> Bool
    /// "Keep in this deck anyway", after the person chose it.
    func keepCardsFromPrivate(deckFile: String, deckName: String, cards: [AICardDraft]) throws -> UInt32
    var cardsSettings: AICardsSettings { get }
    func setCardsSettings(_ settings: AICardsSettings) throws
}
