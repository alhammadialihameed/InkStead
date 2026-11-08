// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.display.PlainDisplayRules
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.SETTINGS_INDEX
import org.inkstead.app.ui.SettingsGroup
import org.inkstead.app.ui.SettingsTarget
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Before 1.0: the pressure curve (PEN-03) and dragging an image out of a note (M9). */
class EditorExtrasTest {
    private val rules = PlainDisplayRules

    @After
    fun resetCurve() = PenPressure.use("default", rules)

    @Test
    fun presetsShapeThePressure() {
        val light = PenPressure.table("light", rules)
        val standard = PenPressure.table("default", rules)
        val firm = PenPressure.table("firm", rules)
        assertEquals(0.25f, PenPressure.map(standard, 0.25f), 0.001f)
        assertEquals(0.5f, PenPressure.map(light, 0.25f), 0.01f)
        assertEquals(0.25f, PenPressure.map(firm, 0.5f), 0.01f)
        listOf(light, standard, firm).forEach {
            assertEquals(0f, it.first(), 0.0001f)
            assertEquals(1f, it.last(), 0.0001f)
        }
        // Over the top is the maximum; unknown stays unknown.
        assertEquals(1f, PenPressure.map(firm, 1.4f), 0.0001f)
        assertEquals(-1f, PenPressure.map(firm, -1f), 0f)
        assertTrue(PenPressure.map(firm, Float.NaN).isNaN())
    }

    @Test
    fun theStylusMapsThroughTheCurrentCurve() {
        PenPressure.use("firm", rules)
        assertEquals(0.25f, PenPressure.map(0.5f), 0.01f)
        PenPressure.use("light", rules)
        assertEquals(0.5f, PenPressure.map(0.25f), 0.01f)
        PenPressure.use(null, rules)
        assertEquals(0.4f, PenPressure.map(0.4f), 0.001f)
    }

    @Test
    fun choicesAndOlderNamesReadAsTheCoreSays() {
        assertEquals(PressureCurveChoice.Light, PenPressure.choice("soft", rules))
        assertEquals(PressureCurveChoice.Default, PenPressure.choice("normal", rules))
        assertEquals(PressureCurveChoice.Default, PenPressure.choice(null, rules))
        assertEquals(PressureCurveChoice.Firm, PenPressure.choice("FIRM", rules))
        // A custom curve selects no card.
        assertNull(PenPressure.choice("custom:0,0.6,0.4,1", rules))
    }

    @Test
    fun theSettingIsKeptAndResetWithThePenGroup() {
        val settings = AppSettings.inMemory()
        assertEquals("default", settings.pressureCurve)
        settings.updatePressureCurve(PressureCurveChoice.Firm)
        assertEquals("firm", settings.pressureCurve)
        settings.restoreDefaults(SettingsGroup.Pen)
        assertEquals("default", settings.pressureCurve)
    }

    @Test
    fun settingsSearchFindsThePressureCurve() {
        assertTrue(SETTINGS_INDEX.any { it.target == SettingsTarget.Pressure })
        assertEquals(SettingsGroup.Pen, SettingsTarget.Pressure.group)
    }

    @Test
    fun theImageEmbedAtTheCaretIsFound() {
        val text = "Intro\n\n![[photo.png|300]]\n\nSee ![sketch](img/Sketch.JPG) and [[Other note]].\n![[notes.pdf]]"
        val wiki = text.indexOf("![[photo.png|300]]")
        assertEquals(ImageEmbed("photo.png", wiki, wiki + 18), NoteImages.embedAt(text, wiki + 3))
        assertEquals("photo.png", NoteImages.embedAt(text, wiki + 18)?.target)
        assertEquals("img/Sketch.JPG", NoteImages.embedAt(text, text.indexOf("sketch]") + 2)?.target)
        assertNull(NoteImages.embedAt(text, 2))
        assertNull(NoteImages.embedAt(text, text.indexOf("notes.pdf")))
        assertNull(NoteImages.embedAt(text, text.indexOf("Other note")))
    }

    @Test
    fun imageTypesComeFromTheName() {
        assertEquals("image/png", NoteImages.mimeType("A.PNG"))
        assertEquals("image/jpeg", NoteImages.mimeType("b.jpeg"))
        assertEquals("image/svg+xml", NoteImages.mimeType("c.svg"))
        assertNull(NoteImages.mimeType("d.pdf"))
    }
}
