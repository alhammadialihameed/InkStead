// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.PageChange
import org.inkstead.app.ink.PageScene
import org.inkstead.app.ink.PageSummary
import org.inkstead.app.ink.PaperColors
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeView
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The highlighter on Android (docs/spec/tools/highlighter.md): under the ink (T1) and screened on dark pages (T3). */
class HighlighterTest {

    private fun stroke(id: String, tool: PenTool, z: String, x: Float) =
        StrokeView(id, PenDefaults.defaultStyle(tool), InkRect(x, 100f, 40f, 10f), FloatArray(0), 1f, layer = "", z = z)

    private fun ids(order: List<Any>) = order.map { (it as StrokeView).id }

    /** T1: a highlight added after the ink, and moved later with the lasso, is still drawn first. */
    @Test
    fun aHighlightAddedAfterTheInkIsDrawnUnderIt() {
        val scene = PageScene()
        scene.reset(PageSummary("p", 0, "blank", 595f, 842f, false, 0L), listOf(stroke("ink", PenTool.Ballpoint, "a0", 100f)))
        scene.apply(PageChange(added = listOf(stroke("pencil", PenTool.Pencil, "a1", 100f), stroke("hl", PenTool.Highlighter, "a2", 90f)), removed = emptyList()))
        assertEquals("hl", scene.renderOrder().first().id)
        assertEquals(listOf("hl", "ink", "pencil"), ids(scene.renderItems().single().order))

        // A lasso move gives the highlight a new place and a z above everything.
        scene.apply(PageChange(added = listOf(stroke("hl", PenTool.Highlighter, "a9", 300f)), removed = listOf("hl")))
        assertEquals("hl", scene.renderOrder().first().id)
        assertEquals(listOf("hl", "ink", "pencil"), ids(scene.renderItems().single().order))
    }

    /** T3: highlights are multiplied on light pages and screened on dark ones. */
    @Test
    fun aHighlightIsScreenedOnADarkPageOnly() {
        assertFalse(HighlightBlend.screens(0xFFFFFFFF.toInt()))
        assertFalse(HighlightBlend.screens(PaperColors.argb("#FBF6EAFF")))
        assertFalse(HighlightBlend.screens(PaperColors.argb("#EEF1F1FF")))
        assertTrue(HighlightBlend.screens(PaperColors.argb("#1E2526FF")))
        assertTrue(HighlightBlend.screens(0xFF000000.toInt()))
        // Every paper the core calls dark is screened.
        for ((_, hex) in PaperColors.PRESETS) {
            if (PaperColors.isDark(hex)) assertTrue(hex, HighlightBlend.screens(PaperColors.argb(hex)))
        }
    }
}
