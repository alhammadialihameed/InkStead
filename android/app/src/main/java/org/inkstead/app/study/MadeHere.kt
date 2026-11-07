// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.ui.graphics.ImageBitmap

/*
 * Flow 6, Make A2 and Tape A3: the cards quick mode made on this page ("Made here"), and the
 * session of just the cards tape made ("Study them now").
 */

/** A card quick mode saved, drawn in the "Made here" strip: its question over its answer. */
class MadeHere(val question: ImageBitmap?, val answer: ImageBitmap?)

/** What the quick mode pill says: the step it waits for and how many cards it made. */
object QuickSteps {
    enum class Step { Question, Answer }

    fun step(draft: CardDraft?): Step = if (draft?.question == null) Step.Question else Step.Answer

    /** The newest card first, as the strip shows them, keeping at most [keep]. */
    fun <T> add(list: List<T>, card: T, keep: Int = 30): List<T> = (listOf(card) + list).take(keep)
}

/** The cards one call made: the deck's file and the card block in it. */
data class MadeCards(val deckFile: String, val block: String, val count: Int)

/** A session of only [made]'s cards, rated as usual (flow 6, Tape A3 "Study them now"). */
object OnlyMade {
    /** As many new cards as the session needs past the day's limit. */
    const val EXTRA_NEW = 500

    /** The cards of the queue that belong to [made]'s block (and its file, when the card says). */
    fun filter(cards: List<Flashcard>, made: MadeCards): List<Flashcard> =
        cards.filter { it.block == made.block && (made.deckFile.isEmpty() || it.path.isEmpty() || it.path == made.deckFile) }

    /** The deck's name from its file, `Flashcards/The heart.md` as "The heart". */
    fun deckName(file: String): String = file.substringAfterLast('/').removeSuffix(".md")
}
