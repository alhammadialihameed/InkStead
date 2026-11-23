// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.core.NativeNotebook
import org.inkstead.core.InkNotebook
import org.inkstead.core.PagePaper as FfiPagePaper
import org.inkstead.core.PageSummary as FfiPageSummary

/**
 * [NotebookPaper] on top of the UniFFI bindings: paper options, the notebook settings and the
 * headings found in the handwriting. Only translates types. PaperBridge finds this object by
 * name; it is compiled only when the bindings carry the paper calls (see app/build.gradle.kts).
 */
object NativePaper : PaperFactory {
    override fun forNotebook(notebook: InkNotebookHandle): NotebookPaper? = (notebook as? NativeNotebook)?.let { Native(it.nb) }

    private class Native(private val nb: InkNotebook) : NotebookPaper {
        override fun pagePapers(): Map<String, PagePaper> = nb.pagePapers().associate { it.pageId to it.paper.toApp() }

        override fun pageDefaults(): PagePaper? = nb.pageDefaults()?.toApp()

        override fun setPageDefaults(paper: PagePaper?) = nb.setPageDefaults(paper?.toFfi())

        override fun newPagePaper(at: Int): PagePaper = nb.newPagePaper(at.coerceAtLeast(0).toUInt()).toApp()

        override fun addPage(at: Int, paper: PagePaper): PageSummary = nb.addPageWith(at.coerceAtLeast(0).toUInt(), paper.toFfi()).toApp()

        override fun setPagePaper(pageId: String, template: String, color: String) = nb.setPagePaper(pageId, template, color)

        override fun direction(): String = nb.direction()

        override fun setDirection(direction: String) = nb.setDirection(direction)

        override fun fitEndlessPage(pageId: String, trim: Boolean): PageSummary? = nb.fitEndlessPage(pageId, trim)?.toApp()

        override fun handwritingHeadings(): List<HandwritingHeading> = nb.handwritingHeadings().map {
            HandwritingHeading(it.pageId, it.pageIndex.toInt(), it.y.toFloat(), it.title, it.level.toInt())
        }
    }

    private fun FfiPagePaper.toApp() = PagePaper(template, size, orientation, color)

    private fun FfiPageSummary.toApp() = PageSummary(
        id = id,
        index = index.toInt(),
        template = template,
        width = width,
        height = height,
        bookmarked = bookmarked,
        modifiedMs = modifiedMs,
        kind = kind,
        locked = locked,
        plannerDate = plannerDate,
        rotation = rotation.toInt(),
    )

    private fun PagePaper.toFfi() = FfiPagePaper(template, size, orientation, color)
}
