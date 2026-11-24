// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

// LRN-16: cards from a whole note. The core writes the prompt, checks each answer against the
// note and writes kept cards into the deck file like hand-made cards; the draft list is native
// (Phase 4). Nothing joins a deck before the person keeps it, and drafts are not stored.
//
// Privacy: made by the engine chosen for cards (the local model by default); an external engine
// only after the consent sheet (AUD-20).

data class CardDraft(
    val cloze: Boolean,
    /** The question, or the cloze sentence with `{{gap}}`. */
    val question: String,
    val answer: String,
    /** The link back: `Biology/Cells#Nucleus`. */
    val source: String,
    val sourceLabel: String,
    val alreadyInDeck: Boolean,
    val keep: Boolean,
)

data class CardDrafts(val cards: List<CardDraft> = emptyList(), val dropped: Int = 0)

data class CardsSettings(val perThousandWords: Int = 8, val types: String = "both")

interface AiCardsService {
    /** Blocking: gathers the note's sources. Run the plan, then [cardDrafts]. */
    fun prepareCards(path: String, key: String?): AiPlan
    fun cardDrafts(plan: AiPlan, deckFile: String?): CardDrafts

    /** Writes the ticked cards; returns how many were added. */
    fun keepCards(deckFile: String, deckName: String, cards: List<CardDraft>): Int

    /**
     * True when ticked cards come from an encrypted note or a locked notebook and the deck is not
     * encrypted: [keepCards] refuses them, and the draft list offers "Keep in this deck anyway".
     */
    fun cardsLeaveEncryption(deckFile: String, cards: List<CardDraft>): Boolean

    /** "Keep in this deck anyway", after the person chose it. */
    fun keepCardsFromPrivate(deckFile: String, deckName: String, cards: List<CardDraft>): Int
    val cardsSettings: CardsSettings
    fun setCardsSettings(settings: CardsSettings)
}
