// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import kotlin.math.hypot

/**
 * Text selection on a PDF page from the core's text runs (DOC-03). A run is one line in reading
 * order; its rectangles are either one per character (the usual case) or one for the whole
 * line, in which case character positions are spread evenly over the line. Selection follows
 * reading order, so a drag over two columns selects what lies between in the text layer.
 */
class PageText(val runs: List<TextRun>) {

    /** One character with its box. [run] and [index] locate it in [runs]. */
    data class Glyph(val run: Int, val index: Int, val char: Char, val box: DocRect)

    val glyphs: List<Glyph> = buildList {
        runs.forEachIndexed { r, run ->
            val text = run.text
            if (text.isEmpty() || run.rects.isEmpty()) return@forEachIndexed
            if (run.rects.size == text.length) {
                text.forEachIndexed { i, c -> add(Glyph(r, i, c, run.rects[i])) }
            } else {
                val line = DocRect.unionOf(run.rects)!!
                val w = line.width / text.length
                text.forEachIndexed { i, c -> add(Glyph(r, i, c, DocRect(line.x + i * w, line.y, w, line.height))) }
            }
        }
    }

    val isEmpty: Boolean get() = glyphs.isEmpty()

    /**
     * The glyph nearest to the point, by distance to its box; null when nothing is within
     * [maxDistance] points.
     */
    fun glyphAt(x: Float, y: Float, maxDistance: Float = 24f): Int? {
        var best = -1
        var bestD = Float.MAX_VALUE
        glyphs.forEachIndexed { i, g ->
            val dx = when {
                x < g.box.x -> g.box.x - x
                x > g.box.right -> x - g.box.right
                else -> 0f
            }
            val dy = when {
                y < g.box.y -> g.box.y - y
                y > g.box.bottom -> y - g.box.bottom
                else -> 0f
            }
            // Being on the line matters more than being near a character on another line.
            val d = hypot(dx, dy * 2f)
            if (d < bestD) {
                bestD = d
                best = i
            }
        }
        return best.takeIf { it >= 0 && bestD <= maxDistance }
    }

    /** The word around glyph [i]: what a long press selects. */
    fun wordAt(i: Int): IntRange {
        if (i !in glyphs.indices) return IntRange.EMPTY
        if (!glyphs[i].char.isLetterOrDigit()) return i..i
        var start = i
        while (start > 0 && glyphs[start - 1].run == glyphs[i].run && glyphs[start - 1].char.isLetterOrDigit()) start--
        var end = i
        while (end < glyphs.lastIndex && glyphs[end + 1].run == glyphs[i].run && glyphs[end + 1].char.isLetterOrDigit()) end++
        return start..end
    }

    /** Selection between two glyphs, in reading order whichever way the drag went. */
    fun range(a: Int, b: Int): IntRange = minOf(a, b)..maxOf(a, b)

    /** One rectangle per line of the selection, as highlights store them. */
    fun rectsOf(range: IntRange): List<DocRect> {
        if (range.isEmpty()) return emptyList()
        val out = ArrayList<DocRect>()
        var current: DocRect? = null
        var currentRun = -1
        for (i in range) {
            val g = glyphs.getOrNull(i) ?: continue
            if (g.run != currentRun) {
                current?.let(out::add)
                current = g.box
                currentRun = g.run
            } else {
                current = current!!.union(g.box)
            }
        }
        current?.let(out::add)
        return out
    }

    /**
     * The selected text. Lines are joined with a space, and a hyphen that breaks a word at the
     * end of a line is dropped. Ligatures such as "ﬁ" are expanded (DOC-03).
     */
    fun textOf(range: IntRange): String {
        if (range.isEmpty()) return ""
        val sb = StringBuilder()
        var lastRun = -1
        for (i in range) {
            val g = glyphs.getOrNull(i) ?: continue
            if (lastRun != -1 && g.run != lastRun) {
                if (sb.endsWith("-") && sb.length >= 2 && sb[sb.length - 2].isLetter()) {
                    sb.setLength(sb.length - 1)
                } else if (sb.isNotEmpty() && !sb.last().isWhitespace()) {
                    sb.append(' ')
                }
            }
            sb.append(expandLigature(g.char))
            lastRun = g.run
        }
        return sb.toString().trim()
    }

    companion object {
        private val ligatures = mapOf(
            'ﬀ' to "ff", 'ﬁ' to "fi", 'ﬂ' to "fl", 'ﬃ' to "ffi", 'ﬄ' to "ffl",
            'ﬅ' to "st", 'ﬆ' to "st",
        )

        fun expandLigature(c: Char): String = ligatures[c] ?: c.toString()
    }
}

/** The highlight under a point on a page, the topmost (newest) first. */
fun List<Highlight>.hitTest(page: Int, x: Float, y: Float, slop: Float = 2f): Highlight? =
    asReversed().firstOrNull { h ->
        h.page == page && h.rects.any { r -> x >= r.x - slop && x <= r.right + slop && y >= r.y - slop && y <= r.bottom + slop }
    }

/**
 * The highlight a tap on a page means (DOC-03): one under the point, or one whose note mark (the
 * small square in the right margin, see PageLook.drawNoteMark) is under it. [slop] is in page
 * points; fingers are wider than the 9 pt mark.
 */
fun List<Highlight>.hitTestTap(page: Int, x: Float, y: Float, pageWidth: Float, slop: Float = 6f): Highlight? {
    hitTest(page, x, y, slop)?.let { return it }
    val markLeft = pageWidth - NOTE_MARK_SIZE - NOTE_MARK_INSET
    return asReversed().firstOrNull { h ->
        if (h.page != page || h.note.isBlank()) return@firstOrNull false
        val top = h.rects.minOfOrNull { it.y } ?: return@firstOrNull false
        x >= markLeft - slop && x <= markLeft + NOTE_MARK_SIZE + slop &&
            y >= top - slop && y <= top + NOTE_MARK_SIZE + slop
    }
}

/** The note mark's size and its distance from the page's right edge, in page points. */
const val NOTE_MARK_SIZE = 9f
const val NOTE_MARK_INSET = 4f
