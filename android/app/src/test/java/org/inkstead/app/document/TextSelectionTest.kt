// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TextSelectionTest {
    /** One rect per character, 10 points wide, lines 20 points apart. */
    private fun line(text: String, y: Float) =
        TextRun(text, text.indices.map { DocRect(10f + it * 10f, y, 10f, 12f) })

    private val page = PageText(listOf(line("The quick fox-", 100f), line("trot ends", 120f)))

    @Test
    fun findsTheNearestGlyph() {
        assertEquals(0, page.glyphAt(12f, 105f))
        assertEquals(14, page.glyphAt(12f, 125f))
        assertNull(page.glyphAt(500f, 500f))
    }

    @Test
    fun selectsAWord() {
        val w = page.wordAt(page.glyphAt(55f, 105f)!!)
        assertEquals("quick", page.textOf(w))
    }

    @Test
    fun joinsLinesAndDropsBreakHyphens() {
        val all = page.range(page.glyphs.lastIndex, 0)
        assertEquals("The quick foxtrot ends", page.textOf(all))
    }

    @Test
    fun oneRectanglePerLine() {
        val rects = page.rectsOf(page.range(4, 16))
        assertEquals(2, rects.size)
        assertEquals(DocRect(50f, 100f, 100f, 12f), rects[0])
    }

    @Test
    fun spreadsLineRectsOverCharacters() {
        val p = PageText(listOf(TextRun("abcd", listOf(DocRect(0f, 0f, 40f, 10f)))))
        assertEquals(4, p.glyphs.size)
        assertEquals(DocRect(20f, 0f, 10f, 10f), p.glyphs[2].box)
    }

    @Test
    fun expandsLigatures() {
        val p = PageText(listOf(TextRun("ﬁne", listOf(DocRect(0f, 0f, 30f, 10f)))))
        assertEquals("fine", p.textOf(0..2))
    }

    @Test
    fun hitTestsHighlights() {
        val h = Highlight("h1", 0, listOf(DocRect(10f, 10f, 50f, 10f)), null, "q", HighlightColor.Yellow.hex, "", 0)
        val list = listOf(h)
        assertEquals(h, list.hitTest(0, 20f, 15f))
        assertNull(list.hitTest(1, 20f, 15f))
        assertTrue(page.rectsOf(IntRange.EMPTY).isEmpty())
    }
}
