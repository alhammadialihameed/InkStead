// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.slides

import org.inkstead.app.knowledge.StubSlides
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.StubMarkdown
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PresentationSplitTest {
    private val source = "Opening\n\n# First\n\n## Detail\n\n```\n## Code\n```\n\n# Last"
    private val headings = MarkdownEditing.outline(source, StubMarkdown.spans(source))

    @Test
    fun splitsAtTheSelectedLevelAndKeepsThePreamble() {
        val deck = StubSlides.deck(source)
        fun split(mode: PresentationSplit) = mode.apply(deck, source, headings, StubSlides::deck)
        assertEquals(listOf(0, source.indexOf("# First"), source.indexOf("# Last")), split(PresentationSplit.H1).slides.map { it.start })
        val h2 = split(PresentationSplit.H2)
        assertEquals(listOf(0, source.indexOf("## Detail")), h2.slides.map { it.start })
        assertTrue(h2.slides.last().html.contains("## Code"))
    }

    @Test
    fun scrollingSlideKeepsContentAndSpeakerNotesAcrossManualBreaks() {
        val text = "First\n\n%%Private one%%\n\n---\n\nSecond\n\n%%Private two%%"
        val original = StubSlides.deck(text)
        val deck = PresentationSplit.Scrolling.apply(original, text, emptyList(), StubSlides::deck)
        val slide = deck.slides.single()
        assertTrue(slide.html.contains("First") && slide.html.contains("Second"))
        assertEquals("Private one\n\nPrivate two", slide.notes)
        assertTrue(SlideHtml.page(deck, 0, "", null, scrolling = true).contains("overflow-y: auto"))
    }
}
