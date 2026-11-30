// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.inkstead.app.a11y.PageDescription
import org.inkstead.app.document.ReaderSettings
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.knowledge.NaturalDate
import org.inkstead.app.library.TextEdit
import org.inkstead.app.tasks.applyNaturalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Flow 8's owner-kept rows (docs/release/owner-kept-rows.md): the settings they add and what each one decides. */
class OwnerKeptSettingsTest {

    @Test
    fun increaseContrastIsSystemOnOrOff() {
        val settings = AppSettings.inMemory()
        assertEquals(0, settings.contrastChoice)
        // System: more contrast only while the system asks for it.
        assertTrue(settings.contrastWith(system = true))
        assertFalse(settings.contrastWith(system = false))
        settings.updateContrastChoice(1)
        assertEquals(1, settings.contrastChoice)
        assertTrue(settings.contrastWith(system = false))
        settings.updateContrastChoice(2)
        assertEquals(2, settings.contrastChoice)
        assertFalse(settings.contrast)
        assertFalse(settings.contrastWith(system = true))
        assertTrue(settings.restoreDefaults(SettingsGroup.Accessibility))
        assertEquals(0, settings.contrastChoice)
    }

    @Test
    fun readRecognizedHandwritingAloudIsOnUntilTurnedOff() {
        val settings = AppSettings.inMemory()
        assertTrue(settings.readHandwritingAloud)
        settings.updateReadHandwritingAloud(false)
        assertFalse(settings.readHandwritingAloud)
        settings.restoreDefaults(SettingsGroup.Accessibility)
        assertTrue(settings.readHandwritingAloud)
    }

    @Test
    fun aPlainDateStaysWhereItWasTyped() {
        val line = "- [ ] Hand in the lab report next friday"
        val phrase = line.indexOf("next friday")
        val date = NaturalDate(phrase, line.length, "2026-12-04")
        val edit = TextEdit(line, line.length)
        assertEquals("- [ ] Hand in the lab report 2026-12-04", applyNaturalDate(edit, date, dataview = false, plain = true).text)
        // Tasks plugin, as before: the phrase leaves the text and becomes the due date.
        assertEquals("- [ ] Hand in the lab report 📅 2026-12-04", applyNaturalDate(edit, date, dataview = false).text)
    }

    @Test
    fun documentsRowsAndTheirDefaults() {
        val settings = AppSettings.inMemory()
        assertEquals(100, settings.newBookTextPercent)
        assertTrue(settings.pdfPageStrip)
        assertTrue(settings.offerScanText)
        assertEquals(PdfTwoFingerTap.Undo, settings.pdfTwoFingerTap)
        settings.updateNewBookTextPercent(115)
        settings.updatePdfPageStrip(false)
        settings.updateOfferScanText(false)
        settings.updatePdfTwoFingerTap(PdfTwoFingerTap.PageStrip)
        assertEquals(115, settings.newBookTextPercent)
        // A size the row doesn't offer falls back to 100 %.
        settings.updateNewBookTextPercent(117)
        assertEquals(100, settings.newBookTextPercent)
        assertEquals(PdfTwoFingerTap.PageStrip, PdfTwoFingerTap.fromStored("strip"))
        assertEquals(PdfTwoFingerTap.Undo, PdfTwoFingerTap.fromStored(null))
        assertTrue(settings.restoreDefaults(SettingsGroup.Documents))
        assertTrue(settings.pdfPageStrip)
        assertTrue(settings.offerScanText)
        assertEquals(PdfTwoFingerTap.Undo, settings.pdfTwoFingerTap)
    }

    @Test
    fun aNewBookOpensAtTheChosenSizeAndKeepsIt() {
        val book = ReaderSettings.forNewBook(115)
        assertEquals(115, book.fontPercent)
        // Saved and opened again it stays 115 %, not rounded to 110.
        assertEquals(115, ReaderSettings.decode(book.encode()).fontPercent)
        // Sizes saved before stay as they were.
        assertEquals(120, ReaderSettings.decode("v2;120;Sepia;Serif;;0").fontPercent)
    }

    @Test
    fun recognitionLanguagesAreKeptInTheirOrderAndAutomaticIsEmpty() {
        val settings = AppSettings.inMemory()
        assertTrue(settings.ocrLanguages.isEmpty())
        settings.updateOcrLanguages(listOf("en", " ar", "en", ""))
        assertEquals(listOf("en", "ar"), settings.ocrLanguages)
        settings.restoreDefaults(SettingsGroup.Documents)
        assertTrue(settings.ocrLanguages.isEmpty())
    }

    @Test
    fun colorsForColorBlindnessSwapThePensOffered() {
        val settings = AppSettings.inMemory()
        assertFalse(settings.colorBlindPalette)
        settings.updateColorBlindPalette(true)
        assertTrue(settings.colorBlindPalette)
        try {
            PenDefaults.colorBlind = true
            assertEquals(PenDefaults.colorBlindPalette, PenDefaults.paletteFor(PenTool.Ballpoint).take(8))
            assertEquals(PenDefaults.colorBlindHighlighters, PenDefaults.paletteFor(PenTool.Highlighter).take(4))
            assertEquals(PenDefaults.colorBlindPalette.take(3), PenDefaults.trayColors(PenTool.Fountain))
        } finally {
            PenDefaults.colorBlind = false
        }
        assertEquals(PenDefaults.palette.take(8), PenDefaults.paletteFor(PenTool.Ballpoint).take(8))
        settings.restoreDefaults(SettingsGroup.Accessibility)
        assertFalse(settings.colorBlindPalette)
    }

    @Test
    fun recognizedHandwritingLeavesThePagesDescriptionWhenOff() {
        try {
            PageDescription.readHandwriting = true
            assertEquals("Pendulum", PageDescription.heard("Pendulum"))
            PageDescription.readHandwriting = false
            assertNull(PageDescription.heard("Pendulum"))
        } finally {
            PageDescription.readHandwriting = true
        }
    }
}
