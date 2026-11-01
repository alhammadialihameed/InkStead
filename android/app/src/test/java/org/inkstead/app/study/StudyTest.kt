// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.ui.graphics.Color
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class StudyTest {
    @Test
    fun bridgeFallsBackToTheStub() {
        assertSame(StubStudy, StudyBridge.load(coreIsNative = false))
        assertSame(StubStudy, StudyBridge.load(className = "org.inkstead.app.study.Missing", coreIsNative = true))
    }

    @Test
    fun cardSidesSplitIntoTextAndImages() {
        val pieces = CardPiece.parse("What is this?\n![[Biology/q-1.svg|300]]\nsecond line\n![](Pictures/cell%20wall.png)")
        assertEquals(
            listOf(
                CardPiece.Text("What is this?"),
                CardPiece.Image("Biology/q-1.svg"),
                CardPiece.Text("second line"),
                CardPiece.Image("Pictures/cell wall.png"),
            ),
            pieces,
        )
        assertEquals("Handwriting", CardPiece.firstLine("![[a.svg]]", "Handwriting"))
        assertEquals("The cell's … keeps it apart.", CardPiece.firstLine("The cell's [...] keeps it apart.\nmore", "Handwriting"))
    }

    @Test
    fun inlineMarkdownDropsMarksAndBoxesGaps() {
        val gap = Color.Yellow
        val plain = inlineMarkdown("**ATP** is *made* in snake_case `code`", cloze = false, gap = gap, onGap = Color.Black)
        assertEquals("ATP is made in snake_case code", plain.text)
        val bold = plain.spanStyles.first { it.item.fontWeight != null }
        assertEquals("ATP", plain.text.substring(bold.start, bold.end))

        val front = inlineMarkdown("The cell's [...] keeps it apart.", cloze = true, gap = gap, onGap = Color.Black)
        assertEquals("The cell's  …  keeps it apart.", front.text)
        val back = inlineMarkdown("The cell's ==membrane== keeps it apart.", cloze = true, gap = gap, onGap = Color.Black)
        assertEquals("The cell's membrane keeps it apart.", back.text)
        val boxed = back.spanStyles.first { it.item.background == gap }
        assertEquals("membrane", back.text.substring(boxed.start, boxed.end))
    }

    @Test
    fun overviewCountsTopDecksAndShelvesLeaves() {
        val o = StudyOverviewInfo(
            decks = listOf(
                DeckInfo("biology", "biology", 0, 2, 1, 3, 10, "Default"),
                DeckInfo("biology/cell", "cell", 1, 2, 1, 3, 10, "Default"),
                DeckInfo("dutch", "dutch", 0, 1, 0, 0, 4, "Default"),
            ),
        )
        assertEquals(7, o.waiting)
        assertEquals(listOf("biology/cell", "dutch"), o.shelf.map { it.deck })
        assertEquals("biology", o.decks[1].parent)
        assertNull(o.decks[0].parent)
    }

    @Test
    fun stubReviewsMoveCardsOutOfTheQueue() {
        val study = StubStudyLibrary()
        val now = 1_000_000L
        val queue = study.queue("biology", 0, now)
        assertEquals(3, queue.cards.size)
        study.rate(queue.cards[0].id, 3, 5_000, now)
        study.rate(queue.cards[1].id, 1, 5_000, now + 1)
        assertEquals(1, study.queue("biology", 0, now).cards.size)
        val summary = study.summary("", now)
        assertEquals(2, summary.ratings)
        assertEquals(listOf(1, 0, 1, 0), summary.byRating)
        assertEquals(50, summary.rightPercent)
        assertEquals(queue.cards[1].id, study.undo(now))
        assertEquals(2, study.queue("biology", 0, now).cards.size)
        assertTrue(study.overview(now).streak > 0)
    }

    @Test
    fun newDecksGetATagAndAFirstCard() {
        assertEquals("#flashcards/Cell-biology\n\nQuestion::Answer\n", newDeckText(" Cell  biology "))
    }

    @Test
    fun lineStartsFollowNewlines() {
        assertEquals(listOf(0, 2, 3, 7), lineStarts("a\n\nbcd\n"))
        assertFalse(lineStarts("").isEmpty())
    }

    @Test
    fun cardDraftsAreReadyWhenBothSidesAreThere() {
        val side = LassoSide(InkSelectionInfo("nb", "p1", listOf("s1"), org.inkstead.app.ink.InkRect(0f, 0f, 10f, 10f)), null)
        assertFalse(CardDraft().ready(written = false))
        assertFalse(CardDraft(question = side, answerMode = CardDraft.AnswerMode.Type, answerText = "  ").ready(false))
        assertTrue(CardDraft(question = side, answerMode = CardDraft.AnswerMode.Type, answerText = "ATP").ready(false))
        assertFalse(CardDraft(question = side, answerMode = CardDraft.AnswerMode.Select).ready(false))
        assertTrue(CardDraft(question = side, answerMode = CardDraft.AnswerMode.Select, answer = side).ready(false))
        assertTrue(CardDraft(question = side, answerMode = CardDraft.AnswerMode.Write).ready(written = true))
    }

    @Test
    fun cardsFromHandwritingMarkTheirPage() {
        val study = StubStudyLibrary()
        val box = org.inkstead.app.ink.InkRect(10f, 20f, 30f, 40f)
        val sel = InkSelectionInfo("Biology", "p1", listOf("s1"), box)
        val made = study.makeInkCard(NewInkCardInfo(InkCardSide.Selection(sel), InkCardSide.Text("ATP")))
        assertEquals("Flashcards/Biology.md", made.deckFile)
        assertEquals(listOf(box), study.pageCardMarks("Biology", "p1").map { it.bbox })
    }

    @Test
    fun writtenInkKeepsItsStrokesInPoints() {
        val ink = writtenInk(listOf(listOf(androidx.compose.ui.geometry.Offset(20f, 40f), androidx.compose.ui.geometry.Offset(40f, 40f)), emptyList()), density = 2f)
        assertEquals(1, ink.size)
        assertEquals(10f, ink[0].points[0].x)
        assertEquals(20f, ink[0].points[1].x)
    }
}
