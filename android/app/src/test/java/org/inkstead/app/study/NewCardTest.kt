// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The New flashcard sheet's model (#185): Simple and Advanced, Add card, Return and Undo. */
class NewCardTest {
    private class MemoryPrefs : NewCardPrefs {
        override var mode: String? = null
        override var deckFile: String? = null
    }

    /** The stub library, counting what was made and taken back. */
    private class CountingStudy(private val inner: StubStudyLibrary = StubStudyLibrary()) : StudyLibrary by inner {
        val made = mutableListOf<NewInkCardInfo>()
        val removed = mutableListOf<String>()

        override fun makeInkCard(card: NewInkCardInfo): MadeCardInfo {
            made += card
            return inner.makeInkCard(card)
        }

        override fun removeCard(deckFile: String, block: String): Boolean {
            removed += block
            return inner.removeCard(deckFile, block)
        }
    }

    private fun model(files: List<String> = emptyList(), prefs: NewCardPrefs = MemoryPrefs(), counts: Map<String, Int> = emptyMap()) =
        NewCardModel(files, prefs) { counts[it] ?: 0 }

    @Test
    fun simpleIsTheDefaultAndTheModeIsRemembered() {
        val prefs = MemoryPrefs()
        val m = model(prefs = prefs)
        assertEquals(NewCardMode.Simple, m.mode)
        m.selectMode(NewCardMode.Advanced)
        assertEquals(NewCardMode.Advanced, model(prefs = prefs).mode)
    }

    @Test
    fun aNewLibraryGetsTheCardsDeckAndTheDeckIsRemembered() {
        val empty = model()
        assertEquals("Flashcards/Cards.md", empty.deckFile)
        assertEquals("Cards", empty.deckName)

        val prefs = MemoryPrefs()
        val files = listOf("Flashcards/Cell biology.md", "Flashcards/Genetics.md")
        val m = model(files, prefs, mapOf("Flashcards/Genetics.md" to 4))
        assertEquals("Flashcards/Cell biology.md", m.deckFile)
        assertEquals(0, m.deckCards)
        m.selectDeck("Flashcards/Genetics.md")
        assertEquals(4, m.deckCards)
        assertEquals("Flashcards/Genetics.md", model(files, prefs).deckFile)
        // A remembered deck that is gone falls back to the first.
        assertEquals("Flashcards/Other.md", model(listOf("Flashcards/Other.md"), prefs).deckFile)
    }

    @Test
    fun addNeedsBothSides() {
        val m = model()
        assertFalse(m.canAdd)
        m.front = "Mitochondria"
        assertFalse(m.canAdd)
        m.back = "   "
        assertFalse(m.canAdd)
        assertNull(m.cardToAdd())
        m.back = "Makes energy"
        assertTrue(m.canAdd)
        assertTrue(m.hasDraft)
    }

    @Test
    fun addClearsTheSidesAndCounts() {
        val study = CountingStudy()
        val m = model(listOf("Flashcards/Cell biology.md"))
        m.front = " Mitochondria "
        m.back = "Makes energy"
        m.focus = NewCardField.Back
        val made = m.add(study)
        assertNotNull(made)
        assertEquals(
            NewInkCardInfo(InkCardSide.Text("Mitochondria"), InkCardSide.Text("Makes energy"), "Flashcards/Cell biology.md", bothWays = false, includeBackground = false),
            study.made.single(),
        )
        assertEquals("Flashcards/Cell biology.md", made!!.deckFile)
        assertEquals("", m.front)
        assertEquals("", m.back)
        assertEquals(NewCardField.Front, m.focus)
        assertEquals(1, m.added)
        assertEquals(1, m.deckCards)
        assertEquals(made, m.lastMade)
        assertFalse(m.hasDraft)
    }

    @Test
    fun returnOnFrontMovesToBackAndOnBackAdds() {
        val study = CountingStudy()
        val m = model()
        m.front = "Nucleus"
        m.submitFront()
        assertEquals(NewCardField.Back, m.focus)
        assertNull("an empty back adds nothing", m.add(study))
        assertTrue(study.made.isEmpty())
        m.back = "Holds the DNA"
        assertNotNull(m.add(study))
        assertEquals(NewCardField.Front, m.focus)
    }

    @Test
    fun undoRemovesTheLastCardAndLowersTheCount() {
        val study = CountingStudy()
        val m = model()
        for ((q, a) in listOf("A" to "1", "B" to "2")) {
            m.front = q
            m.back = a
            m.add(study)
        }
        assertEquals(2, m.added)
        val last = m.lastMade!!
        m.undo(study)
        assertEquals(listOf(last.block), study.removed)
        assertEquals(1, m.added)
        assertEquals(1, m.deckCards)
        assertNull(m.lastMade)
        m.undo(study)
        assertEquals("Undo only takes back the card of the snackbar", 1, study.removed.size)
    }

    @Test
    fun aCardThatIsAlreadyGoneLeavesTheCount() {
        val m = model()
        m.front = "Q"
        m.back = "A"
        val card = m.cardToAdd()!!
        m.onAdded(card, MadeCardInfo(card.deckFile, "c_1", 3))
        m.onUndone(removed = false)
        assertEquals(1, m.added)
        assertNull(m.lastMade)
    }

    @Test
    fun advancedBothWaysMakesTwoCards() {
        val study = CountingStudy()
        val m = model()
        m.selectMode(NewCardMode.Advanced)
        m.selectType(NewCardType.BothWays)
        m.front = "Hund"
        m.back = "Dog"
        m.add(study)
        assertTrue(study.made.single().bothWays)
        assertEquals(2, m.added)
        m.undo(study)
        assertEquals(0, m.added)
    }

    @Test
    fun onlyTheTwoTextTypesCanBePicked() {
        assertEquals(listOf(NewCardType.QuestionAnswer, NewCardType.BothWays), NewCardType.entries.filter { it.isBuilt })
        val m = model()
        m.selectMode(NewCardMode.Advanced)
        m.selectType(NewCardType.TypeAnswer)
        assertEquals(NewCardType.QuestionAnswer, m.type)
    }

    @Test
    fun switchingDecksKeepsWhatWasAdded() {
        val study = CountingStudy()
        val files = listOf("Flashcards/A.md", "Flashcards/B.md")
        val m = model(files, counts = mapOf("Flashcards/A.md" to 2))
        m.front = "Q"
        m.back = "A"
        m.add(study)
        assertEquals(3, m.deckCards)
        m.selectDeck("Flashcards/B.md")
        assertEquals(0, m.added)
        assertEquals(0, m.deckCards)
        m.selectDeck("Flashcards/A.md")
        assertEquals(3, m.deckCards)
    }
}
