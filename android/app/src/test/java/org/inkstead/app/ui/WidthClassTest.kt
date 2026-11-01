// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.unit.dp
import org.inkstead.app.display.ToolbarPlacement
import org.inkstead.app.display.ToolbarSetup
import org.inkstead.app.editor.trayToolsFor
import org.inkstead.app.ink.EditorTool
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Phone layouts (M9): the width classes and what a phone's editor shows (design/phone.md). */
class WidthClassTest {
    @Test
    fun boundsAreTheSameAsMaterialAndHarmonyOs() {
        assertEquals(WidthClass.Compact, WidthClass.of(0.dp))
        assertEquals(WidthClass.Compact, WidthClass.of(411.dp))
        assertEquals(WidthClass.Compact, WidthClass.of(599.9.dp))
        assertEquals(WidthClass.Medium, WidthClass.of(600.dp))
        assertEquals(WidthClass.Medium, WidthClass.of(839.dp))
        assertEquals(WidthClass.Expanded, WidthClass.of(840.dp))
        assertEquals(WidthClass.Expanded, WidthClass.of(1280.dp))
    }

    @Test
    fun onlyAPhoneOpensPanelsOverThePage() {
        assertTrue(WidthClass.Compact.isCompact)
        assertFalse(WidthClass.Compact.hasSidePanels)
        assertTrue(WidthClass.Medium.hasSidePanels)
        assertTrue(WidthClass.Expanded.hasSidePanels)
    }

    @Test
    fun aPhoneTrayKeepsTheOrderAndAtMostSevenTools() {
        val ids = listOf("laser", "ballpoint", "fountain", "pencil", "highlighter", "eraser", "lasso", "shapes", "text", "more")
        val setup = ToolbarSetup(ids, ToolbarPlacement.Left)
        val phone = trayToolsFor(setup, hasCanvas = true, compact = true)
        assertEquals(PhoneLayout.MAX_TOOLS, phone.size)
        assertEquals(
            listOf(EditorTool.Laser, EditorTool.Ballpoint, EditorTool.Fountain, EditorTool.Pencil, EditorTool.Highlighter, EditorTool.Eraser, EditorTool.Lasso),
            phone,
        )
        assertEquals(9, trayToolsFor(setup, hasCanvas = true, compact = false).size)
    }

    @Test
    fun theDefaultToolbarFitsAPhone() {
        val defaults = ToolbarSetup(listOf("ballpoint", "fountain", "pencil", "highlighter", "eraser", "lasso", "more"), ToolbarPlacement.Floating)
        assertEquals(EditorTool.basic, trayToolsFor(defaults, hasCanvas = true, compact = true))
    }
}
