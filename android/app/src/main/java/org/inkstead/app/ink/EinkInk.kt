// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * How ink shows in e-ink mode (UI-10): black on white, with at most a few grays. Writing tools
 * draw black; a highlighter, tape and the fill of a closed shape draw a light gray, so the ink
 * under them stays readable. Only what is drawn changes: the notebook keeps its colors, and they
 * come back when e-ink mode is off. Each color keeps its own alpha (opacity, a faded preview).
 * No Android imports: tested on the JVM.
 */
object EinkInk {
    /** Writing: pens, pencil, brushes and watercolor. */
    const val INK_RGB = 0x000000

    /** Highlights, tape and shape fills: the e-ink palette's template line gray. */
    const val TINT_RGB = 0x8C8C8C

    /** [argb] of a stroke drawn with [tool], as e-ink mode shows it. */
    fun stroke(argb: Int, tool: PenTool): Int = when (tool) {
        PenTool.Highlighter, PenTool.Tape -> tint(argb)
        else -> keepAlpha(argb, INK_RGB)
    }

    /** The fill under a closed shape's outline (PEN-19), as e-ink mode shows it. */
    fun tint(argb: Int): Int = keepAlpha(argb, TINT_RGB)

    private fun keepAlpha(argb: Int, rgb: Int): Int = (argb and 0xFF000000.toInt()) or rgb
}
