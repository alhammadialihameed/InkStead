// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * Paper templates (PAG-03). The core stores only the template name per page; each platform draws
 * the pattern from the name with the `template-line` token. All sizes are in pt.
 */
object Templates {

    enum class LineKind { Rule, Margin }

    data class Line(val x1: Float, val y1: Float, val x2: Float, val y2: Float, val kind: LineKind)

    data class Pattern(val lines: List<Line>, val dots: List<Pair<Float, Float>>, val dotRadius: Float) {
        val isEmpty: Boolean get() = lines.isEmpty() && dots.isEmpty()
    }

    private val Empty = Pattern(emptyList(), emptyList(), 0f)

    /** Templates offered in the Add page sheet, in this order, when the core knows them. */
    val preferredOrder = listOf("blank", "lined", "dotted", "grid")

    /** Builds the list shown in the picker from what the core supports. */
    fun pickerList(fromCore: List<String>): List<String> {
        val known = fromCore.toSet()
        val ordered = preferredOrder.filter { it in known }
        return ordered + fromCore.filter { it !in ordered }
    }

    /*
     * The numbers below are pinned in docs/formats/library-format.md (Templates), so a page looks
     * the same on every platform and in the core's SVG preview.
     */

    /** Line width of every pattern line in pt. */
    const val LINE_WIDTH = 0.5f
    const val LINED_SPACING = 20.13f
    const val LINED_FIRST = 60.38f
    const val LINED_MARGIN = 70.87f
    const val GRID_SPACING = 14.17f
    const val DOT_DIAMETER = 1.2f

    /**
     * The pattern for a template name. A name not in the format's table (for example one written
     * by a newer version) is drawn blank. [rtl] puts the margin of lined paper on the right.
     */
    fun pattern(name: String, width: Float, height: Float, rtl: Boolean = false): Pattern = when {
        // Whiteboard dimensions are bounds for navigation. The renderer draws dots
        // only in the viewport, even if a synced board has a paper template.
        width >= 1_000_000f || height >= 1_000_000f -> Empty
        name == "lined" -> lined(width, height, rtl)
        name == "dotted" -> dots(width, height)
        name == "grid" -> grid(width, height)
        else -> Empty
    }

    private fun lined(width: Float, height: Float, rtl: Boolean): Pattern {
        val lines = ArrayList<Line>()
        var y = LINED_FIRST
        while (y < height) {
            lines += Line(0f, y, width, y, LineKind.Rule)
            y += LINED_SPACING
        }
        val x = if (rtl) width - LINED_MARGIN else LINED_MARGIN
        lines += Line(x, 0f, x, height, LineKind.Margin)
        return Pattern(lines, emptyList(), 0f)
    }

    /** Multiples of [step] strictly inside 0..[limit]. */
    private fun inside(limit: Float, step: Float): List<Float> {
        val out = ArrayList<Float>()
        var k = 1
        while (k * step < limit) {
            out += k * step
            k++
        }
        return out
    }

    private fun dots(width: Float, height: Float): Pattern {
        val ys = inside(height, GRID_SPACING)
        val dots = inside(width, GRID_SPACING).flatMap { x -> ys.map { y -> x to y } }
        return Pattern(emptyList(), dots, DOT_DIAMETER / 2)
    }

    private fun grid(width: Float, height: Float): Pattern {
        val lines = inside(width, GRID_SPACING).map { Line(it, 0f, it, height, LineKind.Rule) } +
            inside(height, GRID_SPACING).map { Line(0f, it, width, it, LineKind.Rule) }
        return Pattern(lines, emptyList(), 0f)
    }
}
