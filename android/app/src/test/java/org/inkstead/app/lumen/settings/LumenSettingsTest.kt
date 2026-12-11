// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.settings

import org.inkstead.app.R
import org.inkstead.app.encryption.AppLockSettings
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.app.ui.SettingsGroup
import org.inkstead.app.ui.ThemeChoice
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Lumen Settings (LumenArea.Settings): the same groups and the same saved values as the classic rows. */
class LumenSettingsTest {
    @After
    fun reset() {
        LumenFlags.allForThisRun = false
        LumenFlags.onForThisRun = emptySet()
    }

    @Test
    fun theFlagIsOffByDefault() {
        val store = mutableMapOf<String, String>()
        val flags = LumenFlags(store::get, { k, v -> if (v == null) store.remove(k) else store[k] = v }, debugBuild = true)
        assertFalse(flags.settings)
        assertEquals("lumen.settings", LumenArea.Settings.key)
    }

    @Test
    fun theListHasEveryGroupOnceInTheClassicOrder() {
        val listed = LumenSettingsRoot.sections.flatten()
        assertEquals(SettingsGroup.entries.toList(), listed)
        assertEquals(6, LumenSettingsRoot.sections.size)
        assertTrue(LumenSettingsRoot.sections.none { it.isEmpty() })
    }

    @Test
    fun eachGroupHasTheTileHueOfAppleLumen() {
        // One colour per group on every device: Privacy navy, Appearance blue, Pen orange (board settings.js).
        assertEquals(org.inkstead.inkdesign.LumenTileHue.Navy, SettingsGroup.Privacy.lumenHue)
        assertEquals(org.inkstead.inkdesign.LumenTileHue.Blue, SettingsGroup.Appearance.lumenHue)
        assertEquals(org.inkstead.inkdesign.LumenTileHue.Orange, SettingsGroup.Pen.lumenHue)
        for (group in SettingsGroup.entries) group.lumenHue
    }

    @Test
    fun theThemeChoicesSaveWhatTheClassicCardsSave() {
        // The three choices save the classic theme values, nothing new.
        assertEquals(ThemeChoice.Light, LumenThemeSegment.Light.theme(paper = false))
        assertEquals(ThemeChoice.Paper, LumenThemeSegment.Light.theme(paper = true))
        assertEquals(ThemeChoice.Dark, LumenThemeSegment.Dark.theme(paper = true))
        assertEquals(ThemeChoice.System, LumenThemeSegment.Automatic.theme(paper = true))
        // Every classic theme shows as one choice, and saving it again keeps it.
        for (theme in ThemeChoice.entries) {
            val segment = LumenThemeSegment.of(theme)
            assertEquals(theme, segment.theme(paper = theme == ThemeChoice.Paper))
        }
        assertEquals(LumenThemeSegment.Light, LumenThemeSegment.of(ThemeChoice.Paper))
    }

    @Test
    fun theWarmPaperSwitchOnlyChangesLight() {
        assertEquals(ThemeChoice.Paper, LumenThemeSegment.withPaper(ThemeChoice.Light, paper = true))
        assertEquals(ThemeChoice.Light, LumenThemeSegment.withPaper(ThemeChoice.Paper, paper = false))
        assertEquals(ThemeChoice.Dark, LumenThemeSegment.withPaper(ThemeChoice.Dark, paper = true))
        assertEquals(ThemeChoice.System, LumenThemeSegment.withPaper(ThemeChoice.System, paper = true))
    }

    @Test
    fun lockAfterHasTheFourClassicTimes() {
        assertEquals(listOf(0, 1, 5, 15), AppLockSettings.AFTER_CHOICES)
        assertEquals(R.string.lumen_settings_right_away, LumenLockAfter.label(0))
        for (minutes in AppLockSettings.AFTER_CHOICES.drop(1)) assertEquals(R.string.lumen_settings_minutes, LumenLockAfter.label(minutes))
    }

    @Test
    fun developerIsInDebugBuildsOnlyWithASwitchPerArea() {
        assertTrue(LumenSettingsRoot.showsDeveloper(debugBuild = true))
        assertFalse(LumenSettingsRoot.showsDeveloper(debugBuild = false))
        assertEquals(LumenArea.entries.toList(), LumenDeveloper.areas)
        assertEquals(LumenArea.ExtraPlaces, LumenDeveloper.areas.last())
        assertEquals(R.string.lumen_area_extra_places, LumenDeveloper.title(LumenArea.ExtraPlaces))
        assertEquals(LumenDeveloper.areas.size, LumenDeveloper.areas.map(LumenDeveloper::title).toSet().size)
    }

    @Test
    fun extraPlacesComeBackOnlyByTheirOwnSwitch() {
        val store = mutableMapOf<String, String>()
        val flags = LumenFlags(store::get, { k, v -> if (v == null) store.remove(k) else store[k] = v }, debugBuild = true)
        LumenFlags.allForThisRun = true
        assertTrue(flags.shell)
        assertTrue(flags.settings)
        assertFalse(flags.showsExtraPlaces)
        // The Developer switch.
        flags.set(LumenArea.ExtraPlaces, true)
        assertTrue(flags.showsExtraPlaces)
        assertEquals("true", store["lumen.extraPlaces"])
    }
}
