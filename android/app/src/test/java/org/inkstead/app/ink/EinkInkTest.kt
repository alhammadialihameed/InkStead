// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertEquals
import org.junit.Test

/** E-ink mode (UI-10): ink shows black on white, highlights gray, and each keeps its alpha. */
class EinkInkTest {
    private val blue = InkColor.toArgb("#1F6FEBFF")
    private val teal = InkColor.toArgb("#00687AFF")
    private val yellowHighlight = InkColor.toArgb("#FFD60A59")

    @Test
    fun colouredPenInkDrawsBlack() {
        assertEquals(0xFF000000.toInt(), EinkInk.stroke(blue, PenTool.Ballpoint))
        assertEquals(0xFF000000.toInt(), EinkInk.stroke(teal, PenTool.Fountain))
        for (tool in listOf(PenTool.Pencil, PenTool.Calligraphy, PenTool.Brush, PenTool.SoftPaint, PenTool.Watercolor)) {
            assertEquals(tool.name, 0xFF000000.toInt(), EinkInk.stroke(blue, tool))
        }
    }

    @Test
    fun highlightsTapeAndFillsDrawGraySoInkUnderThemStaysReadable() {
        assertEquals(0x598C8C8C, EinkInk.stroke(yellowHighlight, PenTool.Highlighter))
        assertEquals(0xFF8C8C8C.toInt(), EinkInk.stroke(blue, PenTool.Tape))
        assertEquals(0xFF8C8C8C.toInt(), EinkInk.tint(teal))
    }

    @Test
    fun alphaStaysSoFadedAndTranslucentInkStaysSo() {
        val faded = (0x40 shl 24) or (blue and 0xFFFFFF)
        assertEquals(0x40000000, EinkInk.stroke(faded, PenTool.Ballpoint))
        assertEquals(0, EinkInk.stroke(0, PenTool.Ballpoint) ushr 24)
    }
}
