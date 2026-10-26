// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.inkstead.app.ink.Affine
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PageChange
import org.inkstead.app.ink.PageSummary
import org.inkstead.app.ink.StrokeStyle
import org.inkstead.app.ink.StrokeView

/**
 * A PDF seen as a notebook, so the notebook editor's controller, pens, eraser, lasso, undo and
 * saving work on PDF pages unchanged (DOC-02). Each PDF page is one ink page in
 * `File.pdf.ink/`; the page is as wide as the PDF page plus its extra margin (DOC-05), with the
 * PDF at the left edge, so ink coordinates stay PDF points.
 *
 * PDF pages cannot be added, moved or deleted here; those calls do nothing. The paper is
 * "blank" because the PDF is drawn under the ink instead.
 */
class DocumentNotebook(private val doc: DocumentHandle) : InkNotebookHandle {
    override val id: String = "doc:" + doc.path
    override val title: String = doc.title()

    private val count = doc.pageCount()
    private val sizes = HashMap<Int, DocSize>()
    private val margins = HashMap<Int, Float>()

    @Synchronized
    fun pageSize(page: Int): DocSize = sizes.getOrPut(page) { runCatching { doc.pageSize(page) }.getOrDefault(DEFAULT_SIZE) }

    @Synchronized
    fun margin(page: Int): Float = margins.getOrPut(page) { runCatching { doc.margin(page) }.getOrDefault(0f).coerceAtLeast(0f) }

    /** Sets the margin of [pages] to [fraction] of each page's width, capped at 2,000 points. */
    @Synchronized
    fun setMargin(pages: Iterable<Int>, fraction: Float) {
        for (p in pages) {
            val width = Margins.widthFor(pageSize(p).width, fraction)
            doc.setMargin(p, width)
            margins[p] = width
        }
    }

    fun summary(page: Int): PageSummary {
        val size = pageSize(page)
        return PageSummary(
            id = pageId(page),
            index = page,
            template = "blank",
            width = size.width + margin(page),
            height = size.height,
            bookmarked = false,
            modifiedMs = 0L,
        )
    }

    override fun pages(): List<PageSummary> = (0 until count).map(::summary)

    override fun addPage(at: Int, template: String): PageSummary = summary(at.coerceIn(0, count - 1))

    override fun movePage(from: Int, to: Int) = Unit

    override fun duplicatePage(pageId: String): PageSummary = summary(pageOf(pageId))

    override fun deletePage(pageId: String) = Unit

    override fun setTemplate(pageId: String, template: String) = Unit

    override fun setBookmark(pageId: String, bookmarked: Boolean) = Unit

    override fun openPage(pageId: String): InkPageHandle {
        val page = pageOf(pageId)
        return DocInkPage(doc.openInkPage(page)) { summary(page) }
    }

    override fun pageSvg(pageId: String): String = ""

    companion object {
        /** A4 in points, for a page whose size cannot be read. */
        val DEFAULT_SIZE = DocSize(595f, 842f)

        fun pageId(page: Int): String = "p%04d".format(page + 1)

        /** The page index of an id from [pageId]. */
        fun pageOf(pageId: String): Int = pageId.removePrefix("p").toIntOrNull()?.minus(1)?.coerceAtLeast(0) ?: 0
    }
}

/** An ink page whose size is the PDF page plus its margin, whatever the ink file says. */
private class DocInkPage(private val inner: InkPageHandle, private val size: () -> PageSummary) : InkPageHandle {
    override fun summary(): PageSummary = size()
    override fun strokes(): List<StrokeView> = inner.strokes()
    override fun addStroke(style: StrokeStyle, points: List<InkPoint>): StrokeView = inner.addStroke(style, points)
    override fun eraseStrokesAt(path: List<InkPoint>, radius: Float): PageChange = inner.eraseStrokesAt(path, radius)
    override fun erasePartial(path: List<InkPoint>, radius: Float): PageChange = inner.erasePartial(path, radius)
    override fun selectLasso(polygon: FloatArray): List<String> = inner.selectLasso(polygon)
    override fun transform(ids: List<String>, m: Affine): PageChange = inner.transform(ids, m)
    override fun delete(ids: List<String>): PageChange = inner.delete(ids)
    override fun undo(): PageChange = inner.undo()
    override fun redo(): PageChange = inner.redo()
    override fun canUndo(): Boolean = inner.canUndo()
    override fun canRedo(): Boolean = inner.canRedo()
    override fun takeRemoteChange(): PageChange = inner.takeRemoteChange()
    override fun save() = inner.save()
}

/** Extra margin sizes (DOC-05). */
object Margins {
    /** The choices in the margin sheet, as a fraction of the page width. */
    val fractions = listOf(0.2f, 0.35f, 0.5f)

    const val DEFAULT_FRACTION = 0.4f
    const val MIN_FRACTION = 0.1f
    const val MAX_FRACTION = 1f
    const val MAX_WIDTH_PT = 2000f

    fun widthFor(pageWidth: Float, fraction: Float): Float =
        if (fraction <= 0f) 0f else (pageWidth * fraction.coerceIn(MIN_FRACTION, MAX_FRACTION)).coerceAtMost(MAX_WIDTH_PT)
}
