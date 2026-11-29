// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.inkstead.app.R
import org.inkstead.app.ai.CardDraft
import org.inkstead.app.ai.CardsSettings
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** LRN-16: cards from a whole note, as Apple's CardsFromNoteTests (#867) and HarmonyOS's CardsFromNote.test (#884). */
class CardsFromNoteTest {
    private fun draft(question: String, cloze: Boolean = false, already: Boolean = false, source: String = "Pendulum › Period") =
        CardDraft(cloze, question, "2π √(L/g)", "Physics/Pendulum#Period", source, already, keep = true)

    private fun item(path: String, kind: ItemKind) = LibraryItem(path, path.substringAfterLast('/'), kind, path.substringBeforeLast('/', ""), 0, 0, 0)

    @Test
    fun aClozeGapShowsAsAnEllipsis() {
        assertEquals("T = 2π √(L / …)", CardDraftText.question(draft("T = 2π √(L / {{g}})", cloze = true)))
        assertEquals("… and … are noble gases", CardDraftText.question(draft("{{Neon}} and {{argon}} are noble gases", cloze = true)))
        assertEquals("What is {{this}}?", CardDraftText.question(draft("What is {{this}}?")))
    }

    @Test
    fun theLineUnderACardSaysWhatItIsAndWhereFrom() {
        assertEquals("2π √(L/g) · Pendulum › Period", CardDraftText.detail(draft("Q"), "Cloze", "Already in Physics"))
        assertEquals(
            "2π √(L/g) · Cloze · Already in Physics · Pendulum › Period",
            CardDraftText.detail(draft("Q", cloze = true, already = true), "Cloze", "Already in Physics"),
        )
        assertEquals("2π √(L/g)", CardDraftText.detail(draft("Q", source = ""), "Cloze", "Already in Physics"))
    }

    @Test
    fun theAmountNamesTheKindsOfCards() {
        assertEquals(R.string.cfn_types_both, CardDraftText.typesLabel(CardsSettings()))
        assertEquals(R.string.cfn_types_questions, CardDraftText.typesLabel(CardsSettings(types = "questions")))
        assertEquals(R.string.cfn_types_cloze, CardDraftText.typesLabel(CardsSettings(types = "cloze")))
    }

    @Test
    fun cardsComeFromNotebooksNotesAndPdfs() {
        assertTrue(CardDraftText.canMakeCards(item("Physics/Pendulum", ItemKind.Notebook)))
        assertTrue(CardDraftText.canMakeCards(item("Physics/Waves.md", ItemKind.Note)))
        assertTrue(CardDraftText.canMakeCards(item("Papers/Optics.PDF", ItemKind.File)))
        assertFalse(CardDraftText.canMakeCards(item("Papers/photo.jpg", ItemKind.File)))
        assertFalse(CardDraftText.canMakeCards(item("Physics", ItemKind.Folder)))
    }

    @Test
    fun cardsFromThisNoteTakeTheDeckNamedLikeItsFolder() {
        val decks = listOf("Flashcards/Biology.md" to "Biology", "Flashcards/Physics.md" to "Physics")
        assertEquals("Flashcards/Physics.md", CardDraftText.deckForNote("School/Physics/Pendulum.ink", decks))
        assertEquals("Flashcards/Physics.md", CardDraftText.deckForNote("physics/Waves.md", decks))
        assertEquals("the first deck otherwise", "Flashcards/Biology.md", CardDraftText.deckForNote("Pendulum.ink", decks))
        assertEquals(null, CardDraftText.deckForNote("Physics/Waves.md", emptyList()))
    }

    @Test
    fun recentNotesComeFirstOnce() {
        val a = item("A.md", ItemKind.Note)
        val b = item("B", ItemKind.Notebook)
        val folder = item("F", ItemKind.Folder)
        assertEquals(listOf("B", "A.md"), CardDraftText.recentsFirst(listOf(b, folder), listOf(a, b), 60).map { it.path })
        assertEquals(1, CardDraftText.recentsFirst(listOf(b), listOf(a), 1).size)
    }

    @Test
    fun aNoteViewMakesCardsFromItsFileIntoTheNotesDeck() {
        // LRN-16 from a note view, as HarmonyOS #930: the view's file is a Markdown note, drafts first; the deck follows
        // the note's own folder, not its views folder.
        val view = CardDraftText.viewItem("Physics/Pendulum lab.views/Key points.md", "Key points")
        assertEquals(ItemKind.Note, view.kind)
        assertTrue(CardDraftText.canMakeCards(view))
        assertEquals("Physics/Pendulum lab", CardDraftText.ownerOf(view.path))
        assertEquals("Pendulum lab", CardDraftText.ownerOf("Pendulum lab.views/Key points.md"))
        assertEquals("Physics/Waves.md", CardDraftText.ownerOf("Physics/Waves.md"))
        assertEquals("Physics/.views/A.md", CardDraftText.ownerOf("Physics/.views/A.md"))
        val decks = listOf("Flashcards/Cards.md" to "Cards", "Physics/Deck.md" to "Physics", "Pendulum lab.views/X.md" to "Pendulum lab.views")
        assertEquals("Physics/Deck.md", CardDraftText.deckForNote(view.path, decks))
    }
}
