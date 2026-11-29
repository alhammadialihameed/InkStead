// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** PDF reader › More › Make cards from this note (Apple #873, HarmonyOS #929): the PDF is the note, drafts first. */
class PdfCardsTest {
    @Test
    fun aPdfMakesCardsIntoTheDeckNamedLikeItsFolder() {
        val pdf = LibraryItem("School/Optics/Lenses.pdf", "Lenses.pdf", ItemKind.File, "School/Optics", 0, 0, 0)
        assertTrue(CardDraftText.canMakeCards(pdf))
        val decks = listOf("Flashcards/Physics.md" to "Physics", "Flashcards/Optics.md" to "Optics")
        assertEquals("Flashcards/Optics.md", CardDraftText.deckForNote(pdf.path, decks))
        assertEquals("the first deck otherwise", "Flashcards/Physics.md", CardDraftText.deckForNote("Lenses.pdf", decks))
    }
}
