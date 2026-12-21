// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SettingsChoicesTest {
    @Test
    fun welcomeShowsTheActiveLanguageWithEnglishAsTheFallback() {
        assertEquals(LanguageChoice.Dutch, LanguageChoice.forWelcome("nl-BE"))
        assertEquals(LanguageChoice.Arabic, LanguageChoice.forWelcome("ar-EG"))
        assertEquals(LanguageChoice.English, LanguageChoice.forWelcome("fr-BE"))
        assertEquals(LanguageChoice.English, LanguageChoice.forWelcome(null))
    }

    @Test
    fun startupFollowsTheChoiceOnlyOncePerProcess() {
        assertEquals(StartupPlan(showTabs = true, keepPages = true, newNote = false), Startup.plan(StartupChoice.LastNotebook, resume = true, firstInProcess = true))
        assertEquals(StartupPlan(showTabs = false, keepPages = true, newNote = false), Startup.plan(StartupChoice.Library, resume = true, firstInProcess = true))
        assertEquals(StartupPlan(showTabs = false, keepPages = true, newNote = true), Startup.plan(StartupChoice.NewNote, resume = true, firstInProcess = true))
        // A rotation or a new theme shows what was open, whatever the choice.
        assertEquals(StartupPlan(showTabs = true, keepPages = true, newNote = false), Startup.plan(StartupChoice.NewNote, resume = false, firstInProcess = false))
    }

    @Test
    fun resumeOffOpensTabsOnTheirFirstPage() {
        assertFalse(Startup.plan(StartupChoice.LastNotebook, resume = false, firstInProcess = true).keepPages)
        assertFalse(Startup.plan(StartupChoice.Library, resume = false, firstInProcess = true).keepPages)
    }

    @Test
    fun syncedValuesRoundTrip() {
        StartupChoice.entries.forEach { assertEquals(it, StartupChoice.fromSynced(it.synced)) }
        TapAction.entries.forEach { assertEquals(it, TapAction.fromSynced(it.synced)) }
        assertEquals(null, StartupChoice.fromSynced("somewhere"))
    }

    @Test
    fun strokePredictionDefaultsOnAndStaysDeviceLocal() {
        val settings = AppSettings.inMemory()
        val synced = HashMap<String, String>()
        settings.syncWriter = { k, v -> synced[k] = v }
        assertTrue(settings.strokePrediction)
        settings.updateStrokePrediction(false)
        assertFalse(settings.strokePrediction)
        assertTrue("PEN-02 stroke prediction must stay device-local", synced.isEmpty())
        assertTrue(settings.restoreDefaults(SettingsGroup.Pen))
        assertTrue(settings.strokePrediction)
    }

    @Test
    fun fingersDrawAsTheSettingSays() {
        assertTrue(FingerDrawing.Automatic.writes(penSeen = false))
        assertFalse(FingerDrawing.Automatic.writes(penSeen = true))
        assertTrue(FingerDrawing.Always.writes(penSeen = true))
        assertFalse(FingerDrawing.Never.writes(penSeen = false))
        assertEquals(FingerDrawing.Automatic, FingerDrawing.fromStored(null))
        assertEquals(FingerDrawing.Never, FingerDrawing.fromStored("never"))
    }

    @Test
    fun aLargerPalmSizeIgnoresOnlyLargerTouchesAndOldValuesStillRead() {
        val radius = org.inkstead.app.editor.PageTouches::stubPalmRadius
        assertTrue(radius(PalmSize.Small) < radius(PalmSize.Medium))
        assertTrue(radius(PalmSize.Medium) < radius(PalmSize.Large))
        assertEquals(PalmSize.Medium, PalmSize.fromStored(null))
        assertEquals(40f, radius(PalmSize.fromStored(null)))
        // Palm sensitivity before #195: high was the small palm.
        assertEquals(PalmSize.Small, PalmSize.fromStored("high"))
        assertEquals(PalmSize.Large, PalmSize.fromStored("low"))
        assertEquals(PalmSize.Medium, PalmSize.fromStored("normal"))
    }

    @Test
    fun restoreDefaultsResetsOnlyItsGroup() {
        val settings = AppSettings.inMemory()
        val written = HashMap<String, String>()
        settings.syncWriter = { k, v -> written[k] = v }
        settings.updateStartup(StartupChoice.NewNote)
        settings.updateResume(false)
        settings.updateFingerDrawing(FingerDrawing.Never)
        settings.updateStrokePrediction(false)
        settings.updateTwoFingerTap(TapAction.Nothing)
        assertEquals("false", written[AppSettings.KEY_TWO_TAP_SYNCED])
        settings.updateContrast(true)

        assertTrue(settings.restoreDefaults(SettingsGroup.General))
        assertEquals(StartupChoice.LastNotebook, settings.startup)
        assertTrue(settings.resume)
        assertEquals("\"lastNotebook\"", written[AppSettings.KEY_STARTUP_SYNCED])
        assertEquals("true", written[AppSettings.KEY_RESUME_SYNCED])
        // Other groups keep their settings.
        assertEquals(FingerDrawing.Never, settings.fingerDrawing)
        assertFalse(settings.strokePrediction)
        assertEquals(TapAction.Nothing, settings.twoFingerTap)
        assertTrue(settings.contrast)

        assertTrue(settings.restoreDefaults(SettingsGroup.Pen))
        assertEquals(FingerDrawing.Automatic, settings.fingerDrawing)
        assertTrue(settings.strokePrediction)
        assertTrue(settings.restoreDefaults(SettingsGroup.Gestures))
        assertEquals(TapAction.Undo, settings.twoFingerTap)
        assertTrue(settings.restoreDefaults(SettingsGroup.Accessibility))
        assertFalse(settings.contrast)
        assertFalse(settings.restoreDefaults(SettingsGroup.About))
    }

    @Test
    fun syncedSettingsComeInAndSeedTheOthers() {
        val settings = AppSettings.inMemory()
        val written = HashMap<String, String>()
        settings.syncWriter = { k, v -> written[k] = v }
        val synced = mapOf(
            AppSettings.KEY_STARTUP_SYNCED to "\"library\"",
            AppSettings.KEY_RESUME_SYNCED to "false",
        )
        settings.applySyncedChoices { synced[it] }
        assertEquals(StartupChoice.Library, settings.startup)
        assertFalse(settings.resume)
        // Never synced: this device's value goes out, a JSON boolean as on the iPad.
        assertEquals("true", written[AppSettings.KEY_TWO_TAP_SYNCED])
        assertEquals("true", written[AppSettings.KEY_THREE_TAP_SYNCED])
        // The iPad's false means "Do nothing".
        settings.applySyncedChoices { if (it == AppSettings.KEY_THREE_TAP_SYNCED) "false" else synced[it] }
        assertEquals(TapAction.Nothing, settings.threeFingerTap)
        assertEquals("ui.startup", AppSettings.KEY_STARTUP_SYNCED)
        assertEquals("ui.resumeLastNote", AppSettings.KEY_RESUME_SYNCED)
        // The paper theme is its own theme now, as on the iPad.
        assertEquals(ThemeChoice.Paper, ThemeChoice.fromSynced("paper"))
    }
}
