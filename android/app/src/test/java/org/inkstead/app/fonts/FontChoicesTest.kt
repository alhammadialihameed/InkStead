// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.fonts

import org.inkstead.app.R
import org.inkstead.app.canvas.TextBoxFonts
import org.inkstead.app.ink.CatalogFont
import org.inkstead.app.ink.CatalogFonts
import org.inkstead.app.ink.KeptFont
import org.inkstead.app.ink.KeptFontFile
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** UI-27 (f2/f3/f8-m12): the font menu, the catalog and the fonts in this library, as on Apple (#865). */
class FontChoicesTest {
    private fun font(id: String, group: String = "serif", scripts: List<String> = listOf("latin"), kept: Boolean = false) =
        CatalogFont(id, id.replaceFirstChar { it.uppercase() }, group, "OFL-1.1", scripts, 1000, kept)

    @Test
    fun theMenusBuiltInFontsComeFirstByTheNamesTheStyleKeeps() {
        assertEquals(listOf("system", "serif", "monospace", "handwriting", "naskh", "sans-arabic"), TextBoxFonts.map { it.first })
    }

    @Test
    fun theGroupChipsAreTheCoresIds() {
        assertEquals(listOf("", "serif", "sans", "mono", "arabic", "cjk"), FontChoices.GROUPS)
        assertEquals(R.string.fonts_group_all, FontChoices.groupTitle(""))
        assertEquals(R.string.fonts_group_handwriting, FontChoices.groupTitle("handwriting"))
        assertNull(FontChoices.groupTitle("unknown"))
    }

    @Test
    fun thePreviewIsThePersonsWordsElseALineInTheFontsScript() {
        assertEquals("Simple pendulum", FontChoices.previewLine(font("lora"), "  Simple pendulum "))
        assertEquals("Lora", FontChoices.previewLine(font("lora"), ""))
        assertEquals(FontChoices.ARABIC_SAMPLE, FontChoices.previewLine(font("amiri", "serif", listOf("arabic", "latin")), "Simple pendulum"))
        assertEquals("البندول", FontChoices.previewLine(font("amiri", "serif", listOf("arabic")), "البندول"))
        assertEquals(FontChoices.CJK_SAMPLE, FontChoices.previewLine(font("noto-jp", "cjk"), "Simple pendulum"))
        assertEquals(60, FontChoices.previewLine(font("lora"), "x".repeat(200)).length)
    }

    @Test
    fun downloadsWaitForAConnectionAndOnMobileDataForTheSetting() {
        assertEquals(FontChoices.Blocked.NoConnection, FontChoices.blocked(online = false, cellular = false, overMobileData = true))
        assertEquals(FontChoices.Blocked.NeedsWifi, FontChoices.blocked(online = true, cellular = true, overMobileData = false))
        assertNull(FontChoices.blocked(online = true, cellular = true, overMobileData = true))
        assertNull(FontChoices.blocked(online = true, cellular = false, overMobileData = false))
    }

    @Test
    fun keptFontsAreListedByName() {
        val kept = listOf(
            KeptFont("nunito", "Nunito", 1, emptyList(), used = false),
            KeptFont("fraunces", "Fraunces", 1, emptyList(), used = true, notes = 3),
        )
        assertEquals(listOf("fraunces", "nunito"), FontChoices.keptByName(kept).map { it.id })
        assertEquals(0, kept[0].notes)
        assertEquals(3, kept[1].notes)
    }

    @Test
    fun theButtonNamesAKeptFont() {
        CatalogFonts.keep(listOf(KeptFont("test-ui27-fraunces", "Fraunces", 1, listOf(KeptFontFile("regular", "/f.ttf")), used = true)))
        assertEquals("Fraunces", CatalogFonts.nameOf("test-ui27-fraunces"))
        assertNull(CatalogFonts.nameOf("test-ui27-not-kept"))
    }

    @Test
    fun theCatalogPreviewUsesTheBoxsFirstLine() {
        assertEquals("Cells", FontChoices.firstLine("\nCells\nsecond line"))
        assertEquals("", FontChoices.firstLine(""))
    }
}
