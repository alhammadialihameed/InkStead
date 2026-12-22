// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.editor.CanvasColors
import org.inkstead.app.editor.PageGroups
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** Paper options, notebook settings and handwriting headings (flow 2) with the stub core. */
class PaperTest {
    private class NowSaver : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
        override fun flush() = Unit
        override fun shutdown() = Unit
    }

    private lateinit var nb: StubNotebook
    private lateinit var controller: EditorController

    private fun line(y: Float) = (0..10).map { InkPoint(100f + it * 10, y, 0.5f, Float.NaN, Float.NaN, it * 4) }

    @Before
    fun setUp() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        nb = lib.openNotebook(lib.createNotebook("Physics lab").id) as StubNotebook
        controller = EditorController(core, lib, nb, NowSaver(), { it.run() })
    }

    @Test
    fun colorsFollowTheCoresTable() {
        assertEquals("", PaperColors.normalized("white"))
        assertEquals("#FBF6EAFF", PaperColors.normalized("Cream"))
        assertEquals("#EEF1F1FF", PaperColors.normalized("#eef1f1"))
        assertEquals("", PaperColors.normalized("#12345"))
        assertEquals("dark", PaperColors.name("#1E2526FF"))
        assertEquals("white", PaperColors.name(""))
        assertTrue(PaperColors.isDark("dark"))
        assertFalse(PaperColors.isDark("cream"))
        assertEquals(0xFFFBF6EA.toInt(), PaperColors.argb("#FBF6EAFF"))
        assertEquals(792f to 612f, PagePaper(size = "Letter", orientation = PagePaper.LANDSCAPE).pointSize)
    }

    @Test
    fun addPageTakesColorSizeAndOrientation() {
        controller.addPage(PagePaper("dotted", "Letter", PagePaper.LANDSCAPE, "cream"), AddPosition.AtEnd)
        val page = controller.state.currentPage
        assertEquals(1, controller.state.currentIndex)
        assertEquals(792f, page.width)
        assertEquals(612f, page.height)
        assertEquals(PagePaper("dotted", "Letter", PagePaper.LANDSCAPE, "#FBF6EAFF"), controller.state.papers[page.id])
        assertNull("without Use for new pages nothing is kept", controller.pageDefaults())
    }

    @Test
    fun aNewPageTakesThePageBeforeUnlessTheNotebookHasAPaper() {
        controller.setPaper(0, "grid", "gray")
        assertEquals(PagePaper("grid", "A4", PagePaper.PORTRAIT, "#EEF1F1FF"), controller.newPagePaper())
        val chosen = PagePaper("blank", "A5", PagePaper.PORTRAIT, "#1E2526FF")
        controller.addPage(chosen, AddPosition.AtEnd, useForNewPages = true)
        assertEquals(chosen, controller.pageDefaults())
        controller.goToPage(0)
        assertEquals(chosen, controller.newPagePaper())
        controller.setPageDefaults(null)
        assertEquals("grid", controller.newPagePaper().template)
    }

    @Test
    fun changePaperColorsTheCanvas() {
        val base = CanvasColors(0, 0xFFFFFFFF.toInt(), 0, 0xFFDCE6E8.toInt(), 0, 0, 0)
        assertSame(base, base.onPaper(""))
        controller.setPaper(0, "lined", "cream")
        val id = controller.state.currentPage.id
        assertEquals("#FBF6EAFF", controller.paperOf(id).color)
        assertEquals(0xFFFBF6EA.toInt(), base.onPaper(controller.paperOf(id).color).page)
        assertEquals(base.templateLine, base.onPaper("cream").templateLine)
        // E-ink mode draws every ink black, so dark paper has to be white there (UI-10).
        assertSame(base, base.onPaper("dark", eInk = true))
        val dark = base.onPaper("dark")
        assertEquals(0xFF1E2526.toInt(), dark.page)
        assertEquals(PaperColors.lineArgb(), dark.templateLine)
        // A dark theme's page keeps its color for light paper.
        val night = base.copy(page = 0xFF25292A.toInt())
        assertEquals(night.page, night.onPaper("cream").page)
    }

    @Test
    fun readingDirection() {
        assertFalse(controller.isRightToLeft)
        controller.setRightToLeft(true)
        assertTrue(controller.isRightToLeft)
        assertEquals("rtl", nb.direction)
        controller.setRightToLeft(false)
        assertEquals("ltr", controller.state.direction)
    }

    @Test
    fun thePageFlowIsANotebookSettingThatFollowsAnotherDevice() {
        assertEquals(org.inkstead.app.editor.FlowDirection.Vertical, controller.state.flowDirection)
        controller.setFlowDirection(org.inkstead.app.editor.FlowDirection.Horizontal)
        assertEquals(org.inkstead.app.editor.FlowDirection.Horizontal, controller.state.flowDirection)
        assertEquals(org.inkstead.app.editor.FlowDirection.Horizontal, nb.pageFlow)
        // Another device turned it back.
        nb.pageFlow = org.inkstead.app.editor.FlowDirection.Vertical
        controller.remoteChanged()
        assertEquals(org.inkstead.app.editor.FlowDirection.Vertical, controller.state.flowDirection)
    }

    @Test
    fun anEndlessPageGrowsUnderTheInkAndTrimsWhenLeft() {
        controller.addPage(PagePaper("lined", PagePaper.ENDLESS), AddPosition.AtEnd)
        assertEquals(PenDefaults.A4_HEIGHT, controller.state.currentPage.height)
        controller.commitStroke(line(800f))
        assertEquals(PenDefaults.A4_HEIGHT + 841.89f / 2, controller.state.currentPage.height, 0.01f)
        val ids = controller.scene.renderOrder().map { it.id }
        controller.applyChange(controller.pageHandle.delete(ids))
        controller.goToPage(0)
        assertEquals(PenDefaults.A4_HEIGHT, controller.state.pages[1].height, 0.01f)
    }

    @Test
    fun handwrittenHeadingsGroupThePagesWithoutAnOutline() {
        controller.addPage("lined", AddPosition.AtEnd)
        controller.addPage("lined", AddPosition.AtEnd)
        val ids = controller.state.pages.map { it.id }
        nb.headings = listOf(
            HandwritingHeading(ids[0], 0, 60f, "Lab 3: springs", 0),
            HandwritingHeading(ids[0], 0, 200f, "Results", 1),
            HandwritingHeading(ids[2], 2, 60f, "Lab 4: the pendulum", 0),
        )
        controller.refreshHeadings()
        assertEquals(listOf("Lab 3: springs", "Results", "Lab 4: the pendulum"), controller.state.headings.map { it.title })
        val heads = PageGroups.withHandwriting(emptyList(), controller.state.headings)
        val groups = PageGroups.group(controller.state.pages, heads)!!
        assertEquals(listOf("Lab 3: springs", "Lab 4: the pendulum"), groups.map { it.title })
        assertEquals(listOf(2, 1), groups.map { it.indices.size })
        // The outline's own headings win.
        val own = listOf(OutlineItem("u-1", "Chapter", ids[1], 0f, "", "a0", false))
        assertEquals(own, PageGroups.withHandwriting(own, controller.state.headings))
    }
}
