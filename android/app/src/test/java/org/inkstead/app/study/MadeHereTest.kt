// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.junit.Assert.assertEquals
import org.junit.Test

class MadeHereTest {
    private fun card(id: String, block: String, path: String = "Flashcards/The heart.md") =
        Flashcard(id, block, path, 0, "The heart", "occlusion", 0, "", "")

    @Test
    fun onlyTheCardsOfTheMadeBlockAreStudied() {
        val queue = listOf(card("c_a.1", "c_a"), card("c_b", "c_b"), card("c_a.2", "c_a"), card("c_a.3", "c_a", "Flashcards/Other.md"))
        val made = MadeCards("Flashcards/The heart.md", "c_a", 2)
        assertEquals(listOf("c_a.1", "c_a.2"), OnlyMade.filter(queue, made).map { it.id })
        // Without a file the block alone decides.
        assertEquals(3, OnlyMade.filter(queue, made.copy(deckFile = "")).size)
        assertEquals(emptyList<Flashcard>(), OnlyMade.filter(queue, made.copy(block = "c_z")))
    }

    @Test
    fun deckNameDropsFolderAndExtension() {
        assertEquals("The heart", OnlyMade.deckName("Flashcards/The heart.md"))
        assertEquals("Lab", OnlyMade.deckName("Lab.md"))
    }

    @Test
    fun quickModeWaitsForQuestionThenAnswer() {
        assertEquals(QuickSteps.Step.Question, QuickSteps.step(null))
        assertEquals(QuickSteps.Step.Question, QuickSteps.step(CardDraft(quick = true)))
        val side = LassoSide(InkSelectionInfo("n", "p", listOf("s"), org.inkstead.app.ink.InkRect(0f, 0f, 1f, 1f)), null)
        assertEquals(QuickSteps.Step.Answer, QuickSteps.step(CardDraft(question = side, quick = true)))
    }

    @Test
    fun madeHereKeepsTheNewestFirst() {
        var list = emptyList<Int>()
        for (i in 1..4) list = QuickSteps.add(list, i, keep = 3)
        assertEquals(listOf(4, 3, 2), list)
    }
}
