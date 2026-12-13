// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.design

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import org.inkstead.app.display.EyeComfort
import org.inkstead.app.display.PlainDisplayRules
import org.inkstead.app.display.color
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** Sheets, dialogs and menus: one set of colors and the eye comfort tint (InkWindows). */
class WindowTintTest {
    private val defaultTint = PlainDisplayRules.tint(EyeComfort(on = true), 0).color()

    @Test
    fun sheetTextMeetsAaInEveryThemeWithAndWithoutTheDefaultTint() {
        for (theme in InkTokens.Theme.entries) {
            val ink = theme.colors
            val sheet = ink.sheetColors(eink = theme == InkTokens.Theme.EINK)
            val texts = mapOf("content" to sheet.content, "muted" to sheet.muted, "accent" to ink.accent, "danger" to ink.danger)
            for (tint in listOf(Color.Transparent, defaultTint)) {
                for ((name, text) in texts) {
                    val ratio = contrast(tinted(text, tint), tinted(sheet.container, tint))
                    assertTrue("${theme.id} $name on a sheet under $tint is ${"%.2f".format(ratio)}:1", ratio >= 4.5)
                }
            }
        }
    }

    @Test
    fun sheetsUseTheRaisedSurfaceAndTheTokenScrim() {
        for (theme in InkTokens.Theme.entries) {
            val sheet = theme.colors.sheetColors(eink = false)
            assertEquals(theme.colors.surfaceRaised, sheet.container)
            assertEquals(theme.colors.scrim, sheet.scrim)
        }
    }

    @Test
    fun aSheetWithCardsStaysVisibleInTheDarkTheme() {
        assertEquals(InkTokens.light.surfaceGrouped, InkTokens.light.sheetSurface)
        assertEquals(InkTokens.dark.surfaceRaised, InkTokens.dark.sheetSurface)
        for (theme in InkTokens.Theme.entries) {
            val ink = theme.colors
            for ((name, text) in mapOf("content" to ink.onSurface, "muted" to ink.onSurfaceMuted, "accent" to ink.accent)) {
                assertTrue("${theme.id} $name on a sheet with cards", contrast(text, ink.sheetSurface) >= 4.5)
            }
        }
    }

    @Test
    fun mutedTextOnEveryGreyMeetsAaUnderTheDefaultTint() {
        for (theme in InkTokens.Theme.entries) {
            val ink = theme.colors
            for ((name, grey) in mapOf("grouped" to ink.surfaceGrouped, "sunken" to ink.surfaceSunken,
                "raised" to ink.surfaceRaised, "surface" to ink.surface, "accent container" to ink.accentContainer)) {
                val ratio = contrast(tinted(ink.onSurfaceMuted, defaultTint), tinted(grey, defaultTint))
                assertTrue("${theme.id} muted on $grey ($name) under the tint is ${"%.2f".format(ratio)}:1", ratio >= 4.5)
            }
        }
    }

    @Test
    fun onlyEinkDrawsAnEdgeInsteadOfAShadow() {
        val eink = InkTokens.eink.sheetColors(eink = true)
        assertNotNull(eink.border)
        assertTrue(contrast(eink.border!!, eink.container) >= 3.0)
        assertNull(InkTokens.light.sheetColors(eink = false).border)
    }

    @Test
    fun theTintBlendsLikeTheOverlayOnTheAppWindow() {
        assertEquals(Color.Transparent, PlainDisplayRules.tint(EyeComfort(on = false), 0).color())
        // White under the strongest tint (alpha 0.4 of 1, 0.58, 0.16).
        val strongest = PlainDisplayRules.tint(EyeComfort(on = true, strength = 1.0), 0).color()
        val white = tinted(Color.White, strongest)
        assertEquals(1f, white.red, 0.01f)
        assertEquals(0.832f, white.green, 0.01f)
        assertEquals(0.664f, white.blue, 0.01f)
        assertEquals(Color.Red, tinted(Color.Red, Color.Transparent))
    }

    @Test
    fun theAppOpensSheetsDialogsAndMenusOnlyThroughInkWindows() {
        // Material's and Compose's own windows would miss the tint and the token colors.
        val direct = Regex("""(?<![\w.])(?:androidx\.compose\.(?:material3|ui\.window)\.)?(AlertDialog|BasicAlertDialog|ModalBottomSheet|DropdownMenu|Dialog)\(""")
        val offenders = File("src").walkTopDown()
            .filter { it.isFile && it.extension == "kt" && it.name != "InkWindows.kt" && "/test/" !in it.path && "/androidTest/" !in it.path }
            .flatMap { file -> file.readLines().mapIndexedNotNull { i, line -> if (direct.containsMatchIn(line)) "${file.path}:${i + 1}" else null } }
            .toList()
        assertTrue("Use InkAlertDialog, InkDialog, InkBottomSheet or InkDropdownMenu: $offenders", offenders.isEmpty())
    }

    private fun contrast(a: Color, b: Color): Double {
        val (hi, lo) = listOf(a.luminance().toDouble(), b.luminance().toDouble()).sortedDescending()
        return (hi + 0.05) / (lo + 0.05)
    }
}
