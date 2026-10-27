// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class HighlightTapTest {
    private fun hl(id: String, note: String = "", page: Int = 0) =
        Highlight(id, page, listOf(DocRect(100f, 200f, 150f, 12f)), null, "quote", "#FFE066", note, 0L)

    @Test
    fun aTapOnTheTextFindsTheHighlight() {
        val list = listOf(hl("a"))
        assertEquals("a", list.hitTestTap(0, 120f, 205f, pageWidth = 612f)?.id)
        // Within the finger slop just above the line.
        assertEquals("a", list.hitTestTap(0, 120f, 196f, pageWidth = 612f)?.id)
        assertNull(list.hitTestTap(1, 120f, 205f, pageWidth = 612f))
        assertNull(list.hitTestTap(0, 400f, 205f, pageWidth = 612f))
    }

    @Test
    fun aTapOnTheNoteMarkFindsTheHighlightWithANote() {
        val markX = 612f - NOTE_MARK_SIZE - NOTE_MARK_INSET + 4f
        assertEquals("n", listOf(hl("n", note = "why")).hitTestTap(0, markX, 204f, pageWidth = 612f)?.id)
        // No note, no mark.
        assertNull(listOf(hl("a")).hitTestTap(0, markX, 204f, pageWidth = 612f))
    }

    @Test
    fun theNewestHighlightWins() {
        val list = listOf(hl("old"), hl("new"))
        assertEquals("new", list.hitTestTap(0, 120f, 205f, pageWidth = 612f)?.id)
    }
}
