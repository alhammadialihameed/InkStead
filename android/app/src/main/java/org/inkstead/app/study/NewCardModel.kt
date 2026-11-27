// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/*
 * The New flashcard sheet of flow 6 (#185, owner decision 11A): Simple is a front and a back in
 * seconds, Advanced picks the card type first. Each side is text for now. The model holds what the
 * sheet needs and is tested without a screen; the sheet makes the library calls off the main
 * thread and tells the model what happened.
 */

/** Simple or Advanced; the last choice is remembered. */
enum class NewCardMode { Simple, Advanced }

/** The card types of the Advanced tiles. Only the first two are made here. */
enum class NewCardType {
    // The design's order (`f6_card_advanced`).
    QuestionAnswer, BothWays, TypeAnswer, FillBlank, PictureCovers, Handwriting;

    /** The core can make it from two text sides. */
    val isBuilt: Boolean get() = this == QuestionAnswer || this == BothWays
}

/** The two sides, for the focus. */
enum class NewCardField { Front, Back }

/** Where the sheet remembers the mode and the deck. */
interface NewCardPrefs {
    var mode: String?
    var deckFile: String?

    companion object {
        private const val PREFS = "study"
        private const val MODE = "newCardMode"
        private const val DECK = "newCardDeck"

        fun of(context: Context): NewCardPrefs = object : NewCardPrefs {
            private val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            override var mode: String?
                get() = p.getString(MODE, null)
                set(value) = p.edit().putString(MODE, value).apply()
            override var deckFile: String?
                get() = p.getString(DECK, null)
                set(value) = p.edit().putString(DECK, value).apply()
        }
    }
}

class NewCardModel(
    /** The deck files to offer: the shelf decks' files first, then the `.md` files of `Flashcards/`. */
    deckFiles: List<String>,
    private val prefs: NewCardPrefs,
    /** The deck to start on (a deck just made); else the last one used. */
    initialDeck: String? = null,
    /** How many cards a deck file holds now (0 when it doesn't exist yet). */
    private val count: (String) -> Int,
) {
    /** Shelf decks' names by their file, for decks kept in notes outside `Flashcards/` (F8). */
    var names: Map<String, String> = emptyMap()

    /** A deck file's name: its shelf deck's name, else the file's name. */
    fun nameOf(file: String): String = names[file] ?: deckName(file)

    var mode by mutableStateOf(NewCardMode.entries.firstOrNull { it.name == prefs.mode } ?: NewCardMode.Simple)
        private set
    var type by mutableStateOf(NewCardType.QuestionAnswer)
        private set
    var front by mutableStateOf("")
    var back by mutableStateOf("")
    var focus by mutableStateOf<NewCardField?>(NewCardField.Front)

    /** Deck files to choose from, the chosen one among them. */
    val decks: List<String> = deckFiles.ifEmpty { listOf(FIRST_DECK) }
    var deckFile by mutableStateOf(initialDeck?.takeIf { it in decks } ?: prefs.deckFile?.takeIf { it in decks } ?: decks.first())
        private set

    /** Cards added to the chosen deck since the sheet opened. */
    var added by mutableIntStateOf(0)
        private set

    /** Cards in the chosen deck now. */
    var deckCards by mutableIntStateOf(count(deckFile))
        private set

    /** The card added last, for Undo, and how many cards it made (two for Both ways). */
    var lastMade by mutableStateOf<MadeCardInfo?>(null)
        private set
    private var lastMadeCount = 0

    /** Counts of decks chosen before, with the cards added and undone here. */
    private val known = mutableMapOf<String, Int>()

    /** The deck's name from its file: `Flashcards/Cell biology.md` is "Cell biology". */
    val deckName: String get() = nameOf(deckFile)

    /** Both sides have words, and the type can be made here. */
    val canAdd: Boolean
        get() = front.isNotBlank() && back.isNotBlank() && (mode == NewCardMode.Simple || type.isBuilt)

    /** Something typed that closing would lose. */
    val hasDraft: Boolean get() = front.isNotBlank() || back.isNotBlank()

    fun selectMode(m: NewCardMode) {
        mode = m
        prefs.mode = m.name
    }

    /** Only the types that can be made here can be picked. */
    fun selectType(t: NewCardType) {
        if (t.isBuilt) type = t
    }

    fun selectDeck(file: String) {
        if (file == deckFile) return
        known[deckFile] = deckCards
        deckFile = file
        prefs.deckFile = file
        added = 0
        deckCards = known[file] ?: count(file)
    }

    /** Return in Front moves to Back. */
    fun submitFront() {
        focus = NewCardField.Back
    }

    /** The card Add card (or Return in Back) makes, or null while a side is empty. */
    fun cardToAdd(): NewInkCardInfo? {
        if (!canAdd) return null
        return NewInkCardInfo(
            question = InkCardSide.Text(front.trim()),
            answer = InkCardSide.Text(back.trim()),
            deckFile = deckFile,
            bothWays = mode == NewCardMode.Advanced && type == NewCardType.BothWays,
            includeBackground = false,
        )
    }

    /** The card was added: the sides clear and the focus goes back to Front for the next one. */
    fun onAdded(card: NewInkCardInfo, made: MadeCardInfo) {
        val n = if (card.bothWays) 2 else 1
        added += n
        deckCards += n
        lastMade = made
        lastMadeCount = n
        front = ""
        back = ""
        focus = NewCardField.Front
    }

    /** Undo on the snackbar: [removed] is what the core's removeCard said. */
    fun onUndone(removed: Boolean) {
        if (removed) {
            added = (added - lastMadeCount).coerceAtLeast(0)
            deckCards = (deckCards - lastMadeCount).coerceAtLeast(0)
        }
        forgetLast()
    }

    /** The snackbar went: Undo is no longer offered. */
    fun forgetLast() {
        lastMade = null
        lastMadeCount = 0
    }

    /** Makes the card with [study] at once; for tests and callers already off the main thread. */
    fun add(study: StudyLibrary): MadeCardInfo? {
        val card = cardToAdd() ?: return null
        val made = study.makeInkCard(card)
        onAdded(card, made)
        return made
    }

    /** Undo with [study] at once. */
    fun undo(study: StudyLibrary) {
        val made = lastMade ?: return
        onUndone(study.removeCard(made.deckFile, made.block))
    }

    companion object {
        /** The deck a library without one gets. */
        const val FIRST_DECK = "Flashcards/Cards.md"

        fun deckName(file: String): String = file.substringAfterLast('/').removeSuffix(".md")

        /** Cards in a deck file, from its card marks. */
        fun countIn(study: StudyLibrary, file: String): Int =
            runCatching { study.cardMarks(file).sumOf { it.sides.coerceAtLeast(1) } }.getOrDefault(0)
    }
}
