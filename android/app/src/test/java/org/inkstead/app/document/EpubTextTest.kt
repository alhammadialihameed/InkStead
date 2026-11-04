// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class EpubTextTest {
    @Test
    fun cfiRoundTrip() {
        assertEquals("epubcfi(/6/14!)", EpubCfi.forSpine(6))
        assertEquals("epubcfi(/6/2!/4/2/1:0)", EpubCfi.forSpine(0, "/4/2/1:0"))
        assertEquals("epubcfi(/6/2!/4/2)", EpubCfi.forSpine(0, "epubcfi(4/2)"))
        assertEquals(6, EpubCfi.spineIndex("epubcfi(/6/14!/4/2/1:0)"))
        assertNull(EpubCfi.spineIndex("epubcfi(/6/3!)"))
        assertNull(EpubCfi.spineIndex(null))
    }

    @Test
    fun progress() {
        assertEquals(33, EpubProgress.percent(0.33f))
        assertEquals(100, EpubProgress.percent(1.4f))
        assertEquals(340, EpubProgress.page(400, 340))
        assertNull(EpubProgress.page(5, 0))
        // 175 positions left at three quarters of a minute each: 2 h 11 min.
        assertEquals(131, EpubProgress.minutesLeft(166, 340))
        assertEquals(2 to 11, EpubProgress.hoursAndMinutes(131))
        assertNull(EpubProgress.minutesLeft(null, 340))
        assertEquals(15, EpubProgress.minutesFor(20))
    }

    @Test
    fun settingsKeepTheDisplayChoices() {
        val custom = ReaderSettings(font = ReaderFont.Dyslexia, margins = 2, justify = false, hyphenate = false, twoColumns = false)
        assertEquals(custom, ReaderSettings.decode(custom.encode()))
        // Older values keep the defaults for what they did not store.
        val old = ReaderSettings.decode("v2;120;Sepia;Serif;;0")
        assertEquals(1, old.margins)
        assertTrue(old.justify && old.hyphenate && old.twoColumns)
    }

    @Test
    fun settingsStepAndRoundTrip() {
        val s = ReaderSettings()
        assertEquals(ReaderTheme.Auto, s.theme)
        assertEquals(110, s.withFontStep(1).fontPercent)
        assertEquals(50, s.withFontStep(-20).fontPercent)
        assertEquals(300, s.withFontStep(40).fontPercent)
        val custom = ReaderSettings(1.3f, ReaderTheme.Sepia, ReaderFont.Serif, 1.5f, scroll = true)
        assertEquals(custom, ReaderSettings.decode(custom.encode()))
        assertEquals(ReaderTheme.Light, ReaderSettings.decode(ReaderSettings(theme = ReaderTheme.Light).encode()).theme)
        assertEquals(ReaderTheme.Dark, ReaderSettings.decode(ReaderSettings(theme = ReaderTheme.Dark).encode()).theme)
        assertEquals(ReaderTheme.Black, ReaderSettings.decode(ReaderSettings(theme = ReaderTheme.Black).encode()).theme)
        assertEquals(ReaderSettings(), ReaderSettings.decode("garbage"))
        assertEquals(ReaderSettings(), ReaderSettings.decode(null))
    }

    @Test
    fun olderStoredThemesFollowTheAppAgain() {
        // Builds before v2 stored the derived default on every open: never a real choice.
        assertEquals(ReaderTheme.Auto, ReaderSettings.decode("v1;120;Light;Serif;;0").theme)
        assertEquals(ReaderTheme.Auto, ReaderSettings.decode("v1;100;Dark;Publisher;;0").theme)
        assertEquals(120, ReaderSettings.decode("v1;120;Light;Serif;;0").fontPercent)
        assertEquals(ReaderFont.Serif, ReaderSettings.decode("v1;120;Light;Serif;;0").font)
        assertEquals(ReaderTheme.Sepia, ReaderSettings.decode("v1;100;Sepia;Publisher;;0").theme)
    }

    @Test
    fun pageFollowsAppThemeAndDarkPages() {
        // Like the app: white in the light theme, white with Paper, tinted with Tinted.
        assertEquals(EpubPage.Light, EpubPage.resolve(ReaderTheme.Auto, appDark = false, darkPages = DarkPages.Tinted))
        assertEquals(EpubPage.Light, EpubPage.resolve(ReaderTheme.Auto, appDark = true, darkPages = DarkPages.Paper))
        assertEquals(EpubPage.Tinted, EpubPage.resolve(ReaderTheme.Auto, appDark = true, darkPages = DarkPages.Tinted))
        // A picked theme always wins.
        // Dark is the tinted page; Black is pure black, the same values as on iOS and HarmonyOS.
        assertEquals(EpubPage.Tinted, EpubPage.resolve(ReaderTheme.Dark, appDark = false, darkPages = DarkPages.Paper))
        assertEquals(EpubPage.Black, EpubPage.resolve(ReaderTheme.Black, appDark = false, darkPages = DarkPages.Paper))
        assertEquals(0xFF25292A, EpubPage.Tinted.background)
        assertEquals(0xFFECECEC, EpubPage.Tinted.text)
        assertEquals(0xFF000000, EpubPage.Black.background)
        assertEquals(0xFFFEFEFE, EpubPage.Black.text)
        assertNull(EpubPage.Light.background)
        assertEquals(0.38, EpubPage.highlightAlpha(EpubPage.Black), 1e-9)
        assertEquals(EpubPage.Light, EpubPage.resolve(ReaderTheme.Light, appDark = true, darkPages = DarkPages.Tinted))
        assertEquals(EpubPage.Sepia, EpubPage.resolve(ReaderTheme.Sepia, appDark = true, darkPages = DarkPages.Tinted))
        assertEquals(DarkPages.Paper, DarkPages.fromStored(null))
        assertEquals(DarkPages.Tinted, DarkPages.fromStored("tinted"))
        assertEquals(0.38 * 0.62, EpubPage.highlightAlpha(EpubPage.Tinted), 1e-9)
        assertEquals(0.38, EpubPage.highlightAlpha(EpubPage.Light), 1e-9)
    }

    @Test
    fun bidiCssLetsEachParagraphPickItsDirection() {
        val css = EpubBidi.css
        assertTrue(css.contains("unicode-bidi: plaintext"))
        assertTrue(css.startsWith("p, div, li"))
        // The root keeps the book's direction, so a right-to-left book still pages right to left.
        assertFalse(css.contains("html"))
        assertFalse(css.contains("direction:"))
    }
}
