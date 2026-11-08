// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.core.CoreBridge
import kotlin.math.ceil
import kotlin.math.pow

// Paper options (flow 2, Templates A1), the notebook settings (paper for new pages, reading
// direction) and headings found in the handwriting (flow 2, Pages A4). The core decides
// (`paper.rs`, `outline/handwriting.rs`); NativePaper adapts the bindings and the stub follows
// the same rules without them.

/** The paper of a page, or the paper a new page gets. */
data class PagePaper(
    /** `blank`, `lined`, `dotted` or `grid`. */
    val template: String = "lined",
    /** `A4`, `Letter`, `A5` or `endless-v`. */
    val size: String = "A4",
    /** `portrait` or `landscape`. */
    val orientation: String = PORTRAIT,
    /** `#RRGGBBAA`, empty for white. */
    val color: String = "",
) {
    val isEndless: Boolean get() = size == ENDLESS
    val isLandscape: Boolean get() = orientation == LANDSCAPE

    /** The size of a new page of this paper, pt (an endless page starts as A4). */
    val pointSize: Pair<Float, Float>
        get() {
            if (isEndless) return PenDefaults.A4_WIDTH to PenDefaults.A4_HEIGHT
            val (w, h) = when (size) {
                "Letter" -> 612f to 792f
                "A5" -> 419.53f to 595.28f
                else -> PenDefaults.A4_WIDTH to PenDefaults.A4_HEIGHT
            }
            return if (isLandscape) h to w else w to h
        }

    companion object {
        const val ENDLESS = "endless-v"
        const val PORTRAIT = "portrait"
        const val LANDSCAPE = "landscape"

        /** The sizes of the Add page sheet, in its order. */
        val SIZES = listOf("A4", "Letter", "A5", ENDLESS)
    }
}

/** A heading found in the recognized handwriting of a page. */
data class HandwritingHeading(
    val pageId: String,
    val pageIndex: Int,
    /** Top of the line, pt. */
    val y: Float,
    val title: String,
    /** 0 for the largest headings, 1 for the others. */
    val level: Int,
)

/** The paper colors of the Add page sheet (the core's `PAPER_COLORS`), white first. */
object PaperColors {
    val PRESETS: List<Pair<String, String>> = listOf(
        "white" to "#FFFFFFFF",
        "cream" to "#FBF6EAFF",
        "gray" to "#EEF1F1FF",
        "dark" to "#1E2526FF",
    )

    /** Template lines on dark paper (the core's `DARK_LINE_COLOR`). */
    const val DARK_LINE = "#46575A"

    /** The stored form: `#RRGGBBAA`, empty for white. */
    fun normalized(color: String): String {
        val c = color.trim()
        PRESETS.firstOrNull { it.first.equals(c, ignoreCase = true) }?.let { return if (it.second == PRESETS[0].second) "" else it.second }
        var hex = c.uppercase()
        if (!hex.startsWith("#")) hex = "#$hex"
        if (hex.length == 7) hex += "FF"
        return if (hex.length != 9 || hex == PRESETS[0].second || !hex.drop(1).all { it.isDigit() || it in 'A'..'F' }) "" else hex
    }

    /** `white`, `cream`, `gray` or `dark`; null for another color. */
    fun name(color: String): String? {
        val hex = normalized(color).ifEmpty { PRESETS[0].second }
        return PRESETS.firstOrNull { it.second == hex }?.first
    }

    /** Relative luminance under 0.25, as the core decides. */
    fun isDark(color: String): Boolean {
        val hex = normalized(color)
        if (hex.length != 9) return false
        fun channel(i: Int): Double {
            val v = hex.substring(i, i + 2).toInt(16) / 255.0
            return if (v <= 0.04045) v / 12.92 else ((v + 0.055) / 1.055).pow(2.4)
        }
        return 0.2126 * channel(1) + 0.7152 * channel(3) + 0.0722 * channel(5) < 0.25
    }

    /** `#RRGGBBAA` (or `#RRGGBB`) as an ARGB int. */
    fun argb(color: String): Int {
        val hex = normalized(color).ifEmpty { PRESETS[0].second }.drop(1)
        val v = hex.toLong(16)
        val rgba = if (hex.length == 6) (v shl 8) or 0xFF else v
        return (((rgba and 0xFF) shl 24) or ((rgba ushr 8) and 0xFFFFFF)).toInt()
    }

    fun lineArgb(): Int = (0xFF000000 or DARK_LINE.drop(1).toLong(16)).toInt()
}

/** What the editor asks of a notebook for paper options, notebook settings and headings. */
interface NotebookPaper {
    /** Page id to its paper. */
    fun pagePapers(): Map<String, PagePaper>

    /** The notebook's paper for new pages ("Use for new pages"), if set. */
    fun pageDefaults(): PagePaper?
    fun setPageDefaults(paper: PagePaper?)

    /** The paper a page added at [at] gets without choosing. */
    fun newPagePaper(at: Int): PagePaper
    fun addPage(at: Int, paper: PagePaper): PageSummary

    /** "Change paper": the template and color of a page. */
    fun setPagePaper(pageId: String, template: String, color: String)

    /** `ltr` or `rtl`. */
    fun direction(): String
    fun setDirection(direction: String)

    /** Fits an endless page to its ink; the new summary when its height changed. */
    fun fitEndlessPage(pageId: String, trim: Boolean): PageSummary?
    fun handwritingHeadings(): List<HandwritingHeading>
}

interface PaperFactory {
    fun forNotebook(notebook: InkNotebookHandle): NotebookPaper?
}

object PaperBridge {
    internal const val NATIVE_CLASS = "org.inkstead.app.ink.NativePaper"

    private val factory: PaperFactory? by lazy { load() }

    /** The notebook's paper options; the stub's for the stub, a plain stand-in otherwise. */
    fun of(notebook: InkNotebookHandle): NotebookPaper =
        (notebook as? StubNotebook)?.let { StubNotebookPaper(it) }
            ?: factory?.forNotebook(notebook)
            ?: PlainNotebookPaper(notebook)

    internal fun load(className: String = NATIVE_CLASS, coreIsNative: Boolean = CoreBridge.core.isNative): PaperFactory? {
        if (!coreIsNative) return null
        return try {
            Class.forName(className).getField("INSTANCE").get(null) as PaperFactory
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: ClassCastException) {
            null
        }
    }
}

/** Older bindings: templates only, the page before for new pages, no headings. */
internal class PlainNotebookPaper(private val nb: InkNotebookHandle) : NotebookPaper {
    override fun pagePapers(): Map<String, PagePaper> = nb.pages().associate { it.id to PagePaper(template = it.template) }
    override fun pageDefaults(): PagePaper? = null
    override fun setPageDefaults(paper: PagePaper?) = Unit
    override fun newPagePaper(at: Int): PagePaper {
        val pages = nb.pages()
        val near = pages.getOrNull(at - 1) ?: pages.firstOrNull()
        return PagePaper(template = near?.template ?: "lined")
    }
    override fun addPage(at: Int, paper: PagePaper): PageSummary = nb.addPage(at, paper.template)
    override fun setPagePaper(pageId: String, template: String, color: String) = nb.setTemplate(pageId, template)
    override fun direction(): String = "ltr"
    override fun setDirection(direction: String) = Unit
    override fun fitEndlessPage(pageId: String, trim: Boolean): PageSummary? = null
    override fun handwritingHeadings(): List<HandwritingHeading> = emptyList()
}

/** The stub's paper options, with the core's rules. */
internal class StubNotebookPaper(private val nb: StubNotebook) : NotebookPaper {
    private fun paperOf(p: StubPage) = PagePaper(p.template, p.sizeName, p.orientation, p.paperColor)

    override fun pagePapers(): Map<String, PagePaper> = synchronized(nb) { nb.pages.associate { it.id to paperOf(it) } }

    override fun pageDefaults(): PagePaper? = synchronized(nb) { nb.paperDefaults }

    override fun setPageDefaults(paper: PagePaper?) {
        synchronized(nb) {
            nb.paperDefaults = paper?.let {
                it.copy(color = PaperColors.normalized(it.color), orientation = if (it.isEndless) PagePaper.PORTRAIT else it.orientation)
            }
        }
    }

    override fun newPagePaper(at: Int): PagePaper = synchronized(nb) {
        nb.paperDefaults ?: run {
            val i = at.coerceIn(0, nb.pages.size)
            (nb.pages.getOrNull(i - 1) ?: nb.pages.firstOrNull())?.let(::paperOf) ?: PagePaper()
        }
    }

    override fun addPage(at: Int, paper: PagePaper): PageSummary {
        require(paper.size in PagePaper.SIZES) { "unknown paper size ${paper.size}" }
        val added = nb.addPage(at, paper.template)
        synchronized(nb) {
            val page = nb.find(added.id)
            page.sizeName = paper.size
            page.orientation = if (paper.isEndless) PagePaper.PORTRAIT else paper.orientation
            page.paperColor = PaperColors.normalized(paper.color)
            val (w, h) = paper.pointSize
            page.width = w
            page.height = h
            return page.summary(nb.indexOf(page))
        }
    }

    override fun setPagePaper(pageId: String, template: String, color: String) {
        synchronized(nb) {
            val page = nb.find(pageId)
            page.template = template
            page.paperColor = PaperColors.normalized(color)
            nb.touch()
        }
    }

    override fun direction(): String = synchronized(nb) { nb.direction }

    override fun setDirection(direction: String) {
        require(direction == "ltr" || direction == "rtl") { "unknown direction $direction" }
        synchronized(nb) { nb.direction = direction }
    }

    override fun fitEndlessPage(pageId: String, trim: Boolean): PageSummary? = synchronized(nb) {
        val page = nb.find(pageId)
        if (page.sizeName != PagePaper.ENDLESS) return null
        val bottom = page.strokes.values.maxOfOrNull { it.view.bbox.y + it.view.bbox.height } ?: 0f
        val want = maxOf(PenDefaults.A4_HEIGHT, bottom + ENDLESS_ROOM)
        val height = page.height
        page.height = when {
            want > height + 0.5f -> height + maxOf(1f, ceil((want - height) / ENDLESS_ROOM)) * ENDLESS_ROOM
            trim && want < height - 0.5f -> want
            else -> return null
        }
        page.summary(nb.indexOf(page))
    }

    override fun handwritingHeadings(): List<HandwritingHeading> = synchronized(nb) {
        nb.headings.mapNotNull { h ->
            val at = nb.pages.indexOfFirst { it.id == h.pageId }
            if (at < 0) null else h.copy(pageIndex = at)
        }
    }

    companion object {
        const val ENDLESS_ROOM = 841.89f / 2
    }
}
