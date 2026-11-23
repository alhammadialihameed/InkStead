// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * More fonts on Android (docs/spec/tools/fonts.md): a kept family is known by its id and its typeface is made
 * once from its file (T3); bold falls back to the regular file; a name that isn't kept has none.
 */
class CatalogFontsTest {
    private val family = KeptFont(
        id = "test-garamond", name = "Test Garamond", size = 3,
        files = listOf(KeptFontFile("regular", "/fonts/test-garamond/Regular.ttf"), KeptFontFile("bold", "/fonts/test-garamond/Bold.ttf")),
        used = true,
    )

    @Test
    fun aKeptFamilyIsFoundByItsIdAndMadeOnce() {
        assertEquals(listOf("test-garamond"), CatalogFonts.keep(listOf(family)))
        assertEquals(emptyList<String>(), CatalogFonts.keep(listOf(family)))
        assertTrue(CatalogFonts.isKept("test-garamond"))
        assertEquals("/fonts/test-garamond/Regular.ttf", CatalogFonts.fileFor("test-garamond"))
        assertEquals("/fonts/test-garamond/Bold.ttf", CatalogFonts.fileFor("test-garamond", bold = true))
        var made = 0
        val first = CatalogFonts.typeface("test-garamond") { path -> made++; "typeface:$path" }
        val again = CatalogFonts.typeface("test-garamond") { path -> made++; "typeface:$path" }
        assertEquals("typeface:/fonts/test-garamond/Regular.ttf", first)
        assertEquals(first, again)
        assertEquals(1, made)
    }

    @Test
    fun boldFallsBackAndUnknownNamesHaveNone() {
        CatalogFonts.keep(listOf(KeptFont("test-only-regular", "Only", 1, listOf(KeptFontFile("regular", "/r.ttf")), false)))
        assertEquals("/r.ttf", CatalogFonts.fileFor("test-only-regular", bold = true))
        assertFalse(CatalogFonts.isKept("not-kept"))
        assertNull(CatalogFonts.fileFor("not-kept"))
        assertNull(CatalogFonts.typeface<String>("not-kept") { "x" })
    }
}
