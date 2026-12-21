// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.inkstead.app.reader.PdfPageTurn
import org.inkstead.app.reader.PdfTwoFingerTap
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Flow 8 (Accessibility & Documents): 3-way Increase contrast, Read handwriting aloud, and restore defaults. */
class Flow8AccessibilitySettingsTest {

    @Test
    fun increaseContrastIsThreeWayAndMigratesLegacyBooleans() {
        assertEquals(ContrastChoice.System, ContrastChoice.fromStored(null))
        assertEquals(ContrastChoice.System, ContrastChoice.fromStored("system"))
        assertEquals(ContrastChoice.System, ContrastChoice.fromStored("false"))
        assertEquals(ContrastChoice.On, ContrastChoice.fromStored("true"))
        assertEquals(ContrastChoice.On, ContrastChoice.fromStored("on"))
        assertEquals(ContrastChoice.Off, ContrastChoice.fromStored("off"))

        val settings = AppSettings.inMemory()
        assertEquals(ContrastChoice.System, settings.contrastChoice)
        assertTrue(settings.effectiveContrast(systemHighContrast = true))
        assertFalse(settings.effectiveContrast(systemHighContrast = false))

        settings.updateContrastChoice(ContrastChoice.On)
        assertTrue(settings.contrast)
        assertTrue(settings.effectiveContrast(systemHighContrast = false))

        settings.updateContrastChoice(ContrastChoice.Off)
        assertFalse(settings.contrast)
        assertFalse(settings.effectiveContrast(systemHighContrast = true))

        assertTrue(settings.restoreDefaults(SettingsGroup.Accessibility))
        assertEquals(ContrastChoice.System, settings.contrastChoice)
    }

    @Test
    fun readHandwritingAloudDefaultsOnSyncsAndRestores() {
        val settings = AppSettings.inMemory()
        val written = HashMap<String, String>()
        settings.syncWriter = { k, v -> written[k] = v }

        assertTrue(settings.readHandwritingAloud)
        settings.updateReadHandwritingAloud(false)
        assertFalse(settings.readHandwritingAloud)
        assertEquals("false", written[AppSettings.KEY_READ_HANDWRITING_SYNCED])

        // Synced from another device.
        settings.applySyncedChoices { k -> if (k == AppSettings.KEY_READ_HANDWRITING_SYNCED) "true" else null }
        assertTrue(settings.readHandwritingAloud)

        settings.updateReadHandwritingAloud(false)
        assertTrue(settings.restoreDefaults(SettingsGroup.Accessibility))
        assertTrue(settings.readHandwritingAloud)
    }

    @Test
    fun restoreDefaultsForDocumentsResetsAllFiveSettings() {
        val settings = AppSettings.inMemory()
        settings.documents.updateBookText(115)
        settings.documents.updatePageTurn(PdfPageTurn.Pages)
        settings.documents.updateShowPageStrip(false)
        settings.documents.updateOfferScanOcr(false)
        settings.documents.updateTwoFingerTap(PdfTwoFingerTap.Nothing)

        assertTrue(settings.restoreDefaults(SettingsGroup.Documents))
        assertEquals(100, settings.documents.bookText)
        assertEquals(PdfPageTurn.Scroll, settings.documents.pageTurn)
        assertTrue(settings.documents.showPageStrip)
        assertTrue(settings.documents.offerScanOcr)
        assertEquals(PdfTwoFingerTap.Undo, settings.documents.twoFingerTap)
    }
}
