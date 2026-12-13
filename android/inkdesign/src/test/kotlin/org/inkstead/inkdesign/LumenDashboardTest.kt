// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.graphics.Color
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.contrastRatio
import org.junit.Assert.*
import org.junit.Test

class LumenDashboardTest {
    @Test fun boardColorsAndContrastHoldAcrossThemes() {
        assertEquals(Color(0xFFE2E5F5), InkTokens.light.navigationFill)
        assertEquals(Color(0xFF2D3146), InkTokens.dark.navigationFill)
        assertEquals(Color(0xFFDCE3FF), InkTokens.light.newFill)
        assertEquals(InkTokens.eink.onSurface, InkTokens.eink.navigationFill)
        for (theme in InkTokens.Theme.entries) {
            val ink = theme.colors
            assertTrue(theme.name, contrastRatio(ink.navigationInk, ink.navigationFill) >= 4.5f)
            assertTrue(theme.name, contrastRatio(ink.onDueContainer, ink.dueContainer) >= 4.5f)
            assertTrue(theme.name, contrastRatio(ink.onAccentContainer, ink.newFill) >= 4.5f)
        }
    }

    @Test fun chooseTheLargestSizeThatFitsTheWholeLabel() {
        assertEquals(14f, labelSize(14f) { true }, 0f)
        assertEquals(10.5f, labelSize(14f) { it <= 10.6f }, 0f)
        assertEquals(9f, labelSize(14f) { false }, 0f)
    }
}
