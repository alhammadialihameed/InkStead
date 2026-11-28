// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.canvas.CanvasPrefs
import org.inkstead.app.canvas.TextBoxFonts
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** UI-27: older built-in font names read as today's; menus write only today's. */
class FontNamesTest {

    @Test
    fun theStubMapsTheOlderNamesLikeTheCore() {
        assertEquals("monospace", StubCore().fontName("mono"))
        assertEquals("handwriting", StubCore().fontName("caveat"))
        assertEquals("system", StubCore().fontName("system"))
        assertEquals("lora", StubCore().fontName("lora"))
    }

    @Test
    fun namesAreReadThroughTheCore() {
        val core = StubCore()
        var asked = 0
        val counting = object : InkCore by core {
            override fun fontName(name: String): String = "core-${asked++}-$name"
        }
        val first = FontNames.of("test-only-family", { counting })
        assertEquals("core-0-test-only-family", first)
        assertEquals(first, FontNames.of("test-only-family", { counting }))
        assertEquals("kept, not asked again", 1, asked)
    }

    @Test
    fun theFontMenuWritesTodaysNames() {
        val ids = TextBoxFonts.map { it.first }
        assertTrue("monospace" in ids)
        assertTrue("handwriting" in ids)
        assertFalse("mono" in ids)
        assertFalse("caveat" in ids)
    }

    @Test
    fun anOlderTextFontSettingReadsAsTodays() {
        assertEquals("monospace", CanvasPrefs.fromMap(mapOf("textFont" to "mono")).textFont)
        assertEquals("handwriting", CanvasPrefs.fromMap(mapOf("textFont" to "caveat")).textFont)
        assertEquals("serif", CanvasPrefs.fromMap(mapOf("textFont" to "serif")).textFont)
        assertEquals(CanvasPrefs().textFont, CanvasPrefs.fromMap(mapOf("textFont" to "comic")).textFont)
    }
}
