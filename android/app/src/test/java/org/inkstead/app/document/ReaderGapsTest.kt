// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Flow 4: the kinds of marks, inserted pages in reading order and your own outline. */
class ReaderGapsTest {
    @Test
    fun aMarkSwitchesKindWithItsColor() {
        // A line takes its own color; back to a highlight it becomes the yellow marker.
        assertEquals(MarkKinds.UNDERLINE_HEX, MarkKinds.colorFor(MarkKinds.UNDERLINE, HighlightColor.Green.hex))
        assertEquals(MarkKinds.STRIKETHROUGH_HEX, MarkKinds.colorFor(MarkKinds.STRIKETHROUGH, MarkKinds.UNDERLINE_HEX))
        assertEquals(HighlightColor.Default.hex, MarkKinds.colorFor(MarkKinds.HIGHLIGHT, MarkKinds.STRIKETHROUGH_HEX))
        assertEquals(HighlightColor.Green.hex, MarkKinds.colorFor(MarkKinds.HIGHLIGHT, HighlightColor.Green.hex))
        val h = Highlight("a", 0, emptyList(), null, "q", MarkKinds.UNDERLINE_HEX, "", 0, kind = MarkKinds.UNDERLINE)
        assertTrue(h.isLine)
        assertTrue(!h.copy(kind = MarkKinds.HIGHLIGHT).isLine)
    }

    @Test
    fun anUnderlineSitsUnderTheWordsAndAStrikethroughThroughThem() {
        val r = DocRect(10f, 100f, 50f, 20f)
        val under = MarkKinds.line(r, MarkKinds.UNDERLINE)
        val through = MarkKinds.line(r, MarkKinds.STRIKETHROUGH)
        assertTrue(under.y > r.centerY && under.bottom <= r.bottom)
        assertEquals(r.centerY, through.centerY, 0.01f)
        assertEquals(r.width, under.width, 0f)
        assertEquals(MarkKinds.STRIKETHROUGH_HEX, MarkKinds.colorOf(MarkKinds.STRIKETHROUGH))
    }

    @Test
    fun insertedPagesFollowTheirPdfPageInTheStrip() {
        val order = listOf(ReadingPage(0, "i0"), ReadingPage(1, null), ReadingPage(null, "x1"), ReadingPage(null, "x2"), ReadingPage(2, null))
        val entries = ReaderPages.entries(order, 3)
        assertEquals(listOf("1", "2", "2 +1", "2 +2", "3"), entries.map { it.label })
        assertEquals(1, ReaderPages.after(order, "x2"))
        assertNull(ReaderPages.after(order, "gone"))
        // Without a reading order, the PDF pages.
        assertEquals(listOf("1", "2"), ReaderPages.entries(emptyList(), 2).map { it.label })
    }

    @Test
    fun theStubKeepsYourOutlineAndInsertedPages() {
        val doc = StubDocument("Book.pdf")
        val id = doc.setOwnOutlineEntry(null, " Formulas ", 1, 2, null)
        doc.setOwnOutlineEntry(null, "Intro", 1, 0, null)
        assertEquals(listOf("Intro", "Formulas"), doc.ownOutline().map { it.title })
        doc.setOwnOutlineEntry(id, "Formulas for Lab 2", 2, 2, null)
        assertEquals(2, doc.ownOutline().first { it.id == id }.level)
        doc.removeOwnOutlineEntry(id)
        assertEquals(listOf("Intro"), doc.ownOutline().map { it.title })

        val page = doc.insertPageAfter(1, ReaderPages.PAPER)
        val labels = ReaderPages.entries(doc.readingOrder(), doc.pageCount()).map { it.label }
        assertEquals("2 +1", labels[2])
        // Its ink opens like a page of the companion notebook.
        assertTrue(doc.openInsertedPage(page).strokes().isEmpty())
        doc.deleteInsertedPage(page)
        assertTrue(doc.readingOrder().none { it.isInserted })

        val mark = doc.addAnnotation(MarkKinds.UNDERLINE, 0, listOf(DocRect(0f, 0f, 1f, 1f)), null, "q", MarkKinds.UNDERLINE_HEX, "")
        assertEquals(MarkKinds.UNDERLINE, doc.highlights().first { it.id == mark.id }.kind)
        doc.setHighlightKind(mark.id, MarkKinds.STRIKETHROUGH)
        assertEquals(MarkKinds.STRIKETHROUGH, doc.highlights().first { it.id == mark.id }.kind)
    }
}
