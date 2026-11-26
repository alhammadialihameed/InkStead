// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.graphics.Color
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.contrastRatio
import org.inkstead.app.design.onSwatch
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** A check mark or symbol on a swatch reads on it: black on a light color, white on a deep one (at least 4.5:1). */
class SwatchContrastTest {
    @Test
    fun yellowGetsBlackAndBlueGetsWhite() {
        assertEquals(InkTokens.Ink.inkBlack, onSwatch(InkTokens.Ink.hlYellow))
        assertEquals(InkTokens.Theme.LIGHT.colors.page, onSwatch(InkTokens.Ink.inkBlue))
    }

    @Test
    fun everyInkAndHighlighterColorReadsItsMark() {
        val palette = InkTokens.Ink.run { listOf(inkBlack, inkBlue, inkRed, inkGray, inkGreen, inkOrange, inkPurple, inkLightBlue, hlYellow, hlGreen, hlPink) }
        for (c in palette) assertTrue("$c: ${contrastRatio(c, onSwatch(c))}", contrastRatio(c, onSwatch(c)) >= 4.5f)
    }

    @Test
    fun aPageColoredSwatchGetsBlack() {
        for (theme in listOf(InkTokens.Theme.LIGHT, InkTokens.Theme.PAPER)) assertEquals(InkTokens.Ink.inkBlack, onSwatch(theme.colors.page))
    }
}
