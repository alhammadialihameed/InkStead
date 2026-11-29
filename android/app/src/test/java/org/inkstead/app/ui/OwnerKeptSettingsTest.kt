// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.inkstead.app.knowledge.NaturalDate
import org.inkstead.app.library.TextEdit
import org.inkstead.app.tasks.applyNaturalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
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
}
