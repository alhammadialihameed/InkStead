// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.slides

import org.inkstead.app.knowledge.StubSlides
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.StubMarkdown
import org.junit.Assert.*
import org.junit.Test

class SlideSessionTest {
    @Test fun splitInsideSpeakerCommentFallsBackBeforeRendering() {
        val text = "Visible\n\n%%private\n# Hidden\nsecret%%"
        val deck = StubSlides.deck(text)
        val split = PresentationSplit.H1.apply(deck, text, MarkdownEditing.outline(text, StubMarkdown.spans(text)), StubSlides::deck)
        assertTrue(split.slides.size > 1)
        assertSame(deck, deck.safeSplit(split))
        assertFalse(SlideHtml.page(deck.safeSplit(split), 0, "", null).contains("secret"))
    }

    @Test fun manualSelectionAndHotPlugNeverGiveTheAudienceNotes() {
        val deck = StubSlides.deck("Visible\n\n%%secret%%\n\n---\n\nNext\n\nnote: private")
        val local = SlideRoute(presenter = true)
        val picked = SlideRoute(5, true)
        val added = picked.refreshed(setOf(5, 6))
        val removed = added.refreshed(setOf(6))
        assertEquals(SlideRoute(), local.refreshed(setOf(5)))
        assertEquals(picked, added)
        assertEquals(SlideRoute(), removed)
        assertFalse(removed.refreshed(setOf(5, 6)).presenter)
        assertTrue(picked.privateView(true, 5, false))
        assertFalse(picked.privateView(true, 6, false))
        assertFalse(picked.privateView(true, 5, true))
        for (route in listOf(local, picked, added, removed, picked.copy(presenter = false))) {
            assertFalse(route.privateView(false, route.audience, false))
            val audience = deck.audienceDeck()
            audience.slides.forEachIndexed { i, slide ->
                assertEquals("", slide.notes)
                val page = SlideHtml.page(audience, i, "", null)
                assertFalse("secret" in page || "private" in page)
            }
        }
        val progress = mutableListOf<Int>()
        val pdf = SlideHtml.document(deck, "", null) { progress.add(it) }
        assertEquals(listOf(1, 2), progress)
        assertFalse("secret" in pdf || "private" in pdf)
    }

    @Test fun clockPausesAndResetsWithoutCountingPausedTime() {
        val paused = TalkClock(50).toggle(80)
        assertEquals(30L, paused.elapsed(120))
        assertEquals(0L, paused.reset(130).elapsed(140))
        val resumed = paused.toggle(150)
        assertEquals(40L, resumed.elapsed(160))
        assertEquals(10L, resumed.reset(170).elapsed(180))
    }
}
