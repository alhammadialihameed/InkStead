// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

/**
 * The kinds of marks (flow 4, Mark A1 and A2): a highlight is a marker over the words, an
 * underline or a strikethrough a line in its own color.
 */
object MarkKinds {
    const val HIGHLIGHT = "highlight"
    const val UNDERLINE = "underline"
    const val STRIKETHROUGH = "strikethrough"

    /** The kinds a mark can be switched between in its menu (Mark A2), in the board's order. */
    val switchable = listOf(HIGHLIGHT, UNDERLINE, STRIKETHROUGH)

    /** The line colors of the board: an underline in the blue highlighter's ink, a strikethrough in red. */
    const val UNDERLINE_HEX = "#3B7DD8FF"
    const val STRIKETHROUGH_HEX = "#C2412DFF"

    fun colorOf(kind: String): String = if (kind == STRIKETHROUGH) STRIKETHROUGH_HEX else UNDERLINE_HEX

    /**
     * The color a mark takes when it becomes [kind] (Mark A2): a line keeps its own red or blue,
     * a highlight the yellow marker unless it was one already.
     */
    fun colorFor(kind: String, current: String): String = when (kind) {
        UNDERLINE, STRIKETHROUGH -> colorOf(kind)
        else -> if (current == UNDERLINE_HEX || current == STRIKETHROUGH_HEX) HighlightColor.Default.hex else current
    }

    /**
     * The line drawn for a mark on one line of text, in page points: under the words a little
     * above the bottom of the line, or through its middle.
     */
    fun line(rect: DocRect, kind: String): DocRect = if (kind == STRIKETHROUGH) {
        val t = maxOf(1f, rect.height * 0.08f)
        DocRect(rect.x, rect.centerY - t / 2, rect.width, t)
    } else {
        val t = maxOf(1.2f, rect.height * 0.1f)
        DocRect(rect.x, rect.bottom - rect.height * 0.08f - t / 2, rect.width, t)
    }
}

/**
 * The page strip and page grid in reading order (flow 4, Main and Nav A2): the PDF pages, with the
 * pages inserted after one of them right after it, labelled "112 +1", "112 +2".
 */
object ReaderPages {
    /** The paper of an inserted page: lined, as on the board. */
    const val PAPER = "lined"

    /** [pdfPage] from 0; an inserted page has [inserted], the PDF page it follows and its place after it (1, 2 …). */
    data class Entry(val pdfPage: Int?, val inserted: String?, val after: Int?, val nth: Int) {
        /** "112" or "112 +1" (pages counted from 1). */
        val label: String get() = if (inserted == null) "${(pdfPage ?: 0) + 1}" else "${(after ?: 0) + 1} +$nth"
    }

    fun entries(order: List<ReadingPage>, pageCount: Int): List<Entry> {
        if (order.isEmpty()) return (0 until pageCount).map { Entry(it, null, null, 0) }
        val out = ArrayList<Entry>(order.size)
        var last: Int? = null
        var nth = 0
        for (p in order) {
            if (p.pdfPage != null) {
                last = p.pdfPage
                nth = 0
                out += Entry(p.pdfPage, null, null, 0)
            } else if (p.inkPage != null) {
                nth++
                // A page before the first PDF page cannot be: the core inserts after one.
                out += Entry(null, p.inkPage, last ?: 0, nth)
            }
        }
        return out
    }

    /** The PDF page an inserted page follows; null when it is not in [order]. */
    fun after(order: List<ReadingPage>, inkPage: String): Int? =
        entries(order, 0).firstOrNull { it.inserted == inkPage }?.after
}
