// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.collab

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import org.inkstead.app.design.InkTokens
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The words on a collaborator's color are readable: dark on a light color, light on a deep one (4.5:1). */
class PeerColorContrastTest {
    private fun ratio(a: Color, b: Color): Float {
        val (hi, lo) = listOf(a.luminance(), b.luminance()).sortedDescending()
        return (hi + 0.05f) / (lo + 0.05f)
    }

    @Test
    fun aLightColorGetsDarkWordsAndADeepOneLightWords() {
        assertEquals(InkTokens.Ink.inkBlack, onPeerColor(Color(0xFFFFE14D)))
        assertEquals(InkTokens.Ink.inkBlack, onPeerColor(Color(0xFF8FD694)))
        assertEquals(InkTokens.Theme.LIGHT.colors.page, onPeerColor(Color(0xFF1F5FBF)))
        assertEquals(InkTokens.Theme.LIGHT.colors.page, onPeerColor(Color(0xFF7B3FB8)))
    }

    @Test
    fun theWordsReachFourAndAHalfToOneOnEveryPaletteColor() {
        val palette = InkTokens.Ink.run { listOf(inkBlack, inkBlue, inkRed, inkGray, inkGreen, inkOrange, inkPurple, inkLightBlue, hlYellow, hlGreen, hlPink) }
        for (c in palette) assertTrue("$c: ${ratio(c, onPeerColor(c))}", ratio(c, onPeerColor(c)) >= 4.5f)
    }
}
