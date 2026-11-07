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
import java.util.concurrent.ConcurrentHashMap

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

    // Filled from any thread. Core calls happen outside any lock: the core holds PDFium's own lock
    // while it renders, and the main thread must never wait on that behind a Kotlin monitor.
    private val sizes = ConcurrentHashMap<Int, DocSize>()
    private val margins = ConcurrentHashMap<Int, Float>()

    /** Ink pages opened ahead of time off the main thread ([prefetchPage]), taken by [openPage]. */
    private val prefetched = ConcurrentHashMap<Int, InkPageHandle>()

    val pageCount: Int get() = count

    /** The size of [page]; asks the core (PDFium) the first time. Not for the main thread then. */
    fun pageSize(page: Int): DocSize =
        sizes[page] ?: (runCatching { doc.pageSize(page) }.getOrNull()?.also { sizes[page] = it } ?: DEFAULT_SIZE)

    /** The size of [page] when it is known, without asking the core. */
    fun knownSize(page: Int): DocSize? = sizes[page]

    /** For layout on the main thread: the size when known, else the first page's or A4. */
    fun sizeOrGuess(page: Int): DocSize = sizes[page] ?: sizes[0] ?: DEFAULT_SIZE

    fun margin(page: Int): Float =
        margins[page] ?: runCatching { doc.margin(page) }.getOrDefault(0f).coerceAtLeast(0f).also { margins[page] = it }

    /** True when every page size is known (from the core or from [preloadSizes]). */
    val allSizesKnown: Boolean get() = sizes.size >= count

    /** All page sizes in order, once they are all known; for the size cache. */
    fun sizesInOrder(): List<DocSize>? = if (!allSizesKnown) null else (0 until count).map { sizes.getValue(it) }

    /** Page sizes read earlier (the app's size cache), so a long PDF opens without reading every page. */
    fun preloadSizes(known: List<DocSize>) {
        if (known.size != count) return
        known.forEachIndexed { i, s -> sizes.putIfAbsent(i, s) }
    }

    /**
     * Reads every page size that is not known yet, a page at a time, until [stop] says so. Off
     * the main thread: on a long PDF this takes seconds (PDFium loads each page).
     */
    fun fillAll(stop: () -> Boolean = { false }) {
        for (p in 0 until count) {
            if (stop()) return
            if (!sizes.containsKey(p)) pageSize(p)
        }
    }

    /**
     * Opens the ink page of [page] ahead of time, with its size and margin, so turning to it
     * does no core call on the main thread. Off the main thread.
     */
    fun prefetchPage(page: Int) {
        if (page !in 0 until count || prefetched.containsKey(page)) return
        pageSize(page)
        margin(page)
        val handle = runCatching { doc.openInkPage(page) }.getOrNull() ?: return
        prefetched.putIfAbsent(page, DocInkPage(handle) { summary(page) })
    }

    /**
     * The page as a notebook page. [pages] builds these for every page, so it does not ask the
     * core: an unknown size is guessed from the first page and corrected once it is read.
     */
    fun summary(page: Int, guess: Boolean = false): PageSummary {
        val size = if (guess) sizes[page] ?: firstSize() else pageSize(page)
        val extra = if (guess) margins[page] ?: 0f else margin(page)
        return PageSummary(
            id = pageId(page),
            index = page,
            template = "blank",
            width = size.width + extra,
            height = size.height,
            bookmarked = false,
            modifiedMs = 0L,
        )
    }

    private fun firstSize(): DocSize = sizes[0] ?: pageSize(0)

    /** Margins for [pages] at [fraction] of each page's width, capped at 2,000 points. */
    fun setMargin(pages: Iterable<Int>, fraction: Float) {
        for (p in pages) {
            val width = Margins.widthFor(pageSize(p).width, fraction)
            doc.setMargin(p, width)
            margins[p] = width
        }
    }

    override fun pages(): List<PageSummary> = (0 until count).map { summary(it, guess = true) }

    override fun addPage(at: Int, template: String): PageSummary = summary(at.coerceIn(0, count - 1))

    override fun movePage(from: Int, to: Int) = Unit

    override fun duplicatePage(pageId: String): PageSummary = summary(pageOf(pageId))

    override fun deletePage(pageId: String) = Unit

    override fun setTemplate(pageId: String, template: String) = Unit

    override fun setBookmark(pageId: String, bookmarked: Boolean) = Unit

    override fun openPage(pageId: String): InkPageHandle {
        val page = pageOf(pageId)
        prefetched.remove(page)?.let { return it }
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

/** Page sizes as bytes, for the app's cache of them: a count, then width and height per page. */
object PageSizes {
    private const val MAGIC = 0x50534331 // "PSC1"

    fun encode(sizes: List<DocSize>): ByteArray {
        val buf = java.nio.ByteBuffer.allocate(8 + sizes.size * 8)
        buf.putInt(MAGIC).putInt(sizes.size)
        for (s in sizes) buf.putFloat(s.width).putFloat(s.height)
        return buf.array()
    }

    /** The sizes in [bytes], or null when they are not [count] valid sizes. */
    fun decode(bytes: ByteArray, count: Int): List<DocSize>? {
        if (bytes.size != 8 + count * 8) return null
        val buf = java.nio.ByteBuffer.wrap(bytes)
        if (buf.int != MAGIC || buf.int != count) return null
        val out = ArrayList<DocSize>(count)
        repeat(count) {
            val w = buf.float
            val h = buf.float
            if (!(w > 0f && h > 0f && w.isFinite() && h.isFinite())) return null
            out += DocSize(w, h)
        }
        return out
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
    override fun recognizedText(): String? = inner.recognizedText()
    override val canRecognize: Boolean get() = inner.canRecognize
    override fun recognizePage(): String? = inner.recognizePage()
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

/**
 * A page inserted after a PDF page ("Insert page after", flow 4) as a notebook of one page, so the
 * reader writes on it with the same editor as on a PDF page. Its ink lives in the companion
 * notebook; its paper is lined and as large as the PDF page it follows. Pages cannot be added,
 * moved or deleted through it.
 */
class InsertedPageNotebook(
    private val doc: DocumentHandle,
    /** The inserted page's ink page id. */
    val inkPage: String,
    private val size: DocSize,
    paper: String = ReaderPages.PAPER,
) : InkNotebookHandle {
    override val id: String = "doc:" + doc.path + "#" + inkPage
    override val title: String = doc.title()

    private val summary = PageSummary(
        id = inkPage,
        index = 0,
        template = paper,
        width = size.width,
        height = size.height,
        bookmarked = false,
        modifiedMs = 0L,
    )

    override fun pages(): List<PageSummary> = listOf(summary)

    override fun addPage(at: Int, template: String): PageSummary = summary

    override fun movePage(from: Int, to: Int) = Unit

    override fun duplicatePage(pageId: String): PageSummary = summary

    override fun deletePage(pageId: String) = Unit

    override fun setTemplate(pageId: String, template: String) = Unit

    override fun setBookmark(pageId: String, bookmarked: Boolean) = Unit

    override fun openPage(pageId: String): InkPageHandle = DocInkPage(doc.openInsertedPage(inkPage)) { summary }

    override fun pageSvg(pageId: String): String = ""
}
