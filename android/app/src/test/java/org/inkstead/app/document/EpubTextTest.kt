// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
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
    }

    @Test
    fun settingsStepAndRoundTrip() {
        val s = ReaderSettings.default(dark = true)
        assertEquals(ReaderTheme.Dark, s.theme)
        assertEquals(110, s.withFontStep(1).fontPercent)
        assertEquals(50, s.withFontStep(-20).fontPercent)
        assertEquals(300, s.withFontStep(40).fontPercent)
        val custom = ReaderSettings(1.3f, ReaderTheme.Sepia, ReaderFont.Serif, 1.5f, scroll = true)
        assertEquals(custom, ReaderSettings.decode(custom.encode(), dark = false))
        assertEquals(ReaderSettings.default(false), ReaderSettings.decode("garbage", dark = false))
    }
}
