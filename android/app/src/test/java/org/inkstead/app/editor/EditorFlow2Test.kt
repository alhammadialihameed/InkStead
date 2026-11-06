// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.ink.OutlineItem
import org.inkstead.app.ink.PageSummary
import org.inkstead.app.ink.PenPreset
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeStyle
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

/** Flow 2 recheck: page groups, the context line, pen reorder, paper sizes and notebook facts. */
class EditorFlow2Test {
    private fun pages(n: Int, modified: Long = 0) = (0 until n).map { PageSummary("p$it", it, "lined", 595.28f, 841.89f, false, modified + it) }
    private fun heading(title: String, page: Int, y: Float = 50f, parent: String = "", deleted: Boolean = false) =
        OutlineItem("o-$title", title, "p$page", y, parent, "a", deleted)

    @Test
    fun pagesGroupUnderTheirHeadings() {
        val ps = pages(6)
        val outline = listOf(
            heading("Lab 4: the pendulum", 4),
            heading("Goal", 4, y = 120f, parent = "o-Lab 4: the pendulum"),
            heading("Lab 3: springs", 1),
        )
        val groups = PageGroups.group(ps, outline)!!
        assertEquals(listOf(null, "Lab 3: springs", "Lab 4: the pendulum"), groups.map { it.title })
        assertEquals(listOf(0), groups[0].indices)
        assertEquals(listOf(1, 2, 3), groups[1].indices)
        assertEquals(listOf(4, 5), groups[2].indices)
        assertEquals(4, groups[2].firstIndex)
        assertEquals("Lab 3: springs", PageGroups.headingOf(3, ps, outline))
        assertNull(PageGroups.headingOf(0, ps, outline))
    }

    @Test
    fun withoutHeadingsThePanelKeepsThePlainGrid() {
        assertNull(PageGroups.group(pages(3), emptyList()))
        // Subheadings, blank titles and headings on deleted pages do not group.
        assertNull(PageGroups.group(pages(3), listOf(heading("Goal", 1, parent = "x"), heading(" ", 1), heading("Old", 2, deleted = true))))
        // Two headings on one page: the first one on the page names the group.
        val two = PageGroups.group(pages(2), listOf(heading("Second", 0, y = 300f), heading("First", 0, y = 20f)))!!
        assertEquals(listOf("First"), two.map { it.title })
    }

    @Test
    fun contextLineNamesTheFolder() {
        assertEquals("School", EditorContextLine.folderName("School/Physics lab.inkstead"))
        assertEquals("Physics", EditorContextLine.folderName("School/Physics/Lab.inkstead"))
        assertNull(EditorContextLine.folderName("Lab.inkstead"))
    }

    @Test
    fun savedPensReorderAndRename() {
        val ps = listOf("a", "b", "c", "d").map { PenPreset(it, it, StrokeStyle(PenTool.Ballpoint, "#000000FF", 1f)) }
        assertEquals(listOf("b", "c", "a", "d"), PresetOrder.move(ps, 0, 2).map { it.id })
        assertEquals(listOf("d", "a", "b", "c"), PresetOrder.move(ps, 3, -5).map { it.id })
        assertSame(ps, PresetOrder.move(ps, 1, 1))
        assertSame(ps, PresetOrder.move(ps, 9, 0))
        // A drag of a little more than one and a half tiles lands two slots on.
        assertEquals(2, PresetOrder.slot(0, 120f, 76f, 4))
        assertEquals(0, PresetOrder.slot(1, -300f, 76f, 4))
        assertEquals(1, PresetOrder.slot(1, 20f, 76f, 4))
        assertEquals("Ink", PresetOrder.cleanName("  Ink "))
        assertNull(PresetOrder.cleanName("   "))
        assertEquals(24, PresetOrder.cleanName("x".repeat(40))!!.length)
    }

    @Test
    fun paperSizesAreNamedWithTheirOrientation() {
        assertEquals(PaperSize.A4 to true, PaperSize.of(595.28f, 841.89f))
        assertEquals(PaperSize.A4 to false, PaperSize.of(841.89f, 595.28f))
        assertEquals(PaperSize.Letter to true, PaperSize.of(612f, 792f))
        assertEquals(PaperSize.A5 to true, PaperSize.of(420f, 595f))
        assertEquals(null to true, PaperSize.of(500f, 900f))
    }

    @Test
    fun notebookInfoTakesTheLatestChange() {
        assertEquals(1005L, NotebookFacts.modified(900L, pages(6, modified = 1000)))
        assertEquals(5000L, NotebookFacts.modified(5000L, pages(2, modified = 1000)))
        assertNull(NotebookFacts.modified(null, pages(2, modified = -5)))
    }

    @Test
    fun papersFollowThePrototypesOrder() {
        assertEquals(listOf("blank", "lined", "grid", "dotted", "music"), TemplateOrder.sort(listOf("dotted", "music", "grid", "lined", "blank")))
        assertTrue(TemplateOrder.sort(emptyList()).isEmpty())
    }
}
