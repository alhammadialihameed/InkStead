// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import org.inkstead.app.document.DocRect
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ReaderFlow4bTest {
    // --- Margin A2: pulling the page edge ---

    @Test
    fun theMarginFollowsTheFingerAsAShareOfThePageWidth() {
        // A page 600 px wide on screen: 240 px of pull is 40 %.
        assertEquals(0.4f, MarginPull.fraction(0f, 240f, 600f), 1e-4f)
        // Pulling back in from 40 % by 120 px leaves 20 %.
        assertEquals(0.2f, MarginPull.fraction(0.4f, -120f, 600f), 1e-4f)
    }

    @Test
    fun theMarginStaysBetweenNoneAndTheWidestThePanelAllows() {
        assertEquals(0f, MarginPull.fraction(0.2f, -900f, 600f), 0f)
        assertEquals(1f, MarginPull.fraction(0.5f, 5000f, 600f), 0f)
        assertEquals(0.3f, MarginPull.fraction(0.3f, 50f, 0f), 0f)
    }

    @Test
    fun aPageThatFillsTheWidthHasItsMarginPulledInOverIt() {
        // The page from 0 to 1000 px: the finger at 700 leaves 300 px of margin for 700 of page.
        assertEquals(300f / 700f, MarginPull.inward(0f, 1000f, 700f), 1e-4f)
        // Where the page now ends, the margin it has stays as it is: 40 % is 1000 / 1.4.
        assertEquals(0.4f, MarginPull.inward(0f, 1000f, 1000f / 1.4f), 1e-4f)
        assertEquals(0f, MarginPull.inward(0f, 1000f, 1100f), 0f)
        assertEquals(1f, MarginPull.inward(0f, 1000f, 200f), 0f)
    }

    @Test
    fun lettingGoSnapsToFivePercentAndAddsFromTenPercent() {
        assertEquals(MarginPull.Outcome.Add(0.45f), MarginPull.outcome(0.44f, hadMargin = false))
        assertEquals(45, MarginPull.percent(0.44f))
        assertTrue(MarginPull.adds(0.1f))
        assertTrue(MarginPull.adds(0.08f)) // rounds to 10 %
        assertFalse(MarginPull.adds(0.07f))
        assertEquals(MarginPull.Outcome.Nothing, MarginPull.outcome(0.05f, hadMargin = false))
    }

    @Test
    fun pullingAMarginBackInRemovesIt() {
        assertEquals(MarginPull.Outcome.Remove, MarginPull.outcome(0.02f, hadMargin = true))
        assertEquals(MarginPull.Outcome.Add(0.3f), MarginPull.outcome(0.3f, hadMargin = true))
    }

    // --- Margin A3: the excerpt loop ---

    @Test
    fun theLoopCatchesTheBoxAroundIt() {
        var loop = listOf(PagePoint(100f, 200f))
        for (p in listOf(PagePoint(180f, 190f), PagePoint(260f, 210f), PagePoint(250f, 260f), PagePoint(120f, 255f))) loop = ExcerptLoop.add(loop, p)
        assertEquals(DocRect(100f, 190f, 160f, 70f), ExcerptLoop.area(loop))
    }

    @Test
    fun pointsTooCloseTogetherAreNotKept() {
        val loop = ExcerptLoop.add(listOf(PagePoint(10f, 10f)), PagePoint(10.5f, 10.5f))
        assertEquals(1, loop.size)
    }

    @Test
    fun aTinyLoopCatchesNothing() {
        assertNull(ExcerptLoop.area(listOf(PagePoint(0f, 0f), PagePoint(2f, 1f))))
        assertNull(ExcerptLoop.area(listOf(PagePoint(0f, 0f), PagePoint(30f, 1f), PagePoint(31f, 2f))))
    }

    // --- Margin A4: the collection ---

    private val note = """
        |# Excerpts - Mechanics
        |
        |![[_excerpts/Mechanics-p112-k01abc.png]]
        |> T = 2π √(L/g)
        |> Source: [[Mechanics.pdf#page=112|Mechanics, p. 112]] ^k01abc
        |
        |My own line in between.
        |
        |![[_excerpts/Mechanics-p113-k02def.png]]
        |> Source: [[Mechanics.pdf#page=113|Mechanics, p. 113]] ^k02def
        |
        |> The period does not depend
        |> on the mass of the bob.
        |> Source: [[Waves.pdf#page=4]] ^k03ghi
        |""".trimMargin()

    @Test
    fun theCollectionReadsEachExcerptWithItsPictureQuoteAndPage() {
        val list = ExcerptCollection.parse(note, "Physics/Excerpts - Mechanics.md")
        assertEquals(3, list.size)
        assertEquals(ExcerptEntry("Physics/_excerpts/Mechanics-p112-k01abc.png", "T = 2π √(L/g)", "Mechanics.pdf", 112, "Mechanics, p. 112"), list[0])
        assertEquals(ExcerptEntry("Physics/_excerpts/Mechanics-p113-k02def.png", "", "Mechanics.pdf", 113, "Mechanics, p. 113"), list[1])
        assertEquals(ExcerptEntry(null, "The period does not depend on the mass of the bob.", "Waves.pdf", 4, "Waves, p. 4"), list[2])
        assertEquals(2, ExcerptCollection.sources(list))
    }

    @Test
    fun aCollectionAtTheLibraryRootKeepsItsPaths() {
        val list = ExcerptCollection.parse(note, "Excerpts - Mechanics.md")
        assertEquals("_excerpts/Mechanics-p112-k01abc.png", list[0].image)
    }

    @Test
    fun onlyExcerptsOfThisPdfTurnItsPages() {
        val list = ExcerptCollection.parse(note, "Excerpts - Mechanics.md")
        assertTrue(ExcerptCollection.isFrom(list[0], "Physics/Mechanics.pdf"))
        assertFalse(ExcerptCollection.isFrom(list[2], "Physics/Mechanics.pdf"))
    }

    @Test
    fun aNoteWithoutExcerptsHasNone() {
        assertEquals(emptyList<ExcerptEntry>(), ExcerptCollection.parse("# Excerpts - Mechanics\n\nNothing yet.\n", "Excerpts - Mechanics.md"))
    }

    // --- Mark A1: flashcards from a selection ---

    @Test
    fun theDeckIsNamedAfterTheDocument() {
        assertEquals("Flashcards/Mechanics 3rd edition.md", SelectionFlashcards.deckPath("Physics/Mechanics 3rd edition.pdf"))
        assertEquals("#flashcards/Mechanics-3rd-edition", SelectionFlashcards.tag("Mechanics 3rd edition"))
        assertEquals("#flashcards", SelectionFlashcards.tag("!!"))
    }

    @Test
    fun aNewDeckStartsWithItsTagThenTheCardAndItsLink() {
        val text = SelectionFlashcards.addition("", "Mechanics", "What is T?", "T = 2π √(L/g)", SelectionFlashcards.sourceLink("Physics/Mechanics.pdf", 111))
        assertEquals("#flashcards/Mechanics\n\nWhat is T?::T = 2π √(L/g)\n[[Mechanics.pdf#page=112]]\n\n", text)
    }

    @Test
    fun aCardGoesOnALineOfItsOwnInAnExistingDeck() {
        val text = SelectionFlashcards.addition("#flashcards/Mechanics\n\nA::B", "Mechanics", "Front\nline", "x::y", "[[Mechanics.pdf#page=2]]")
        assertEquals("\nFront line::x:y\n[[Mechanics.pdf#page=2]]\n\n", text)
    }

    // --- ePub A2: the middle of the page ---

    @Test
    fun onlyTheMiddleThirdShowsAndHidesTheBars() {
        assertTrue(EpubChrome.isMiddle(500f, 1200f))
        assertFalse(EpubChrome.isMiddle(100f, 1200f))
        assertFalse(EpubChrome.isMiddle(1100f, 1200f))
        assertFalse(EpubChrome.isMiddle(10f, 0f))
    }
}
