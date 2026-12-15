// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.settings

import org.inkstead.app.R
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
        val store: MutableMap<String, String> = LumenArea.entries.associateTo(HashMap()) { it.key to "false" }
        val flags = LumenFlags(store::get, { k, v -> if (v == null) store.remove(k) else store[k] = v }, debugBuild = true)
        assertFalse(flags.settings)
        assertEquals("lumen.settings", LumenArea.Settings.key)
    }

    @Test
    fun theListHasEveryGroupOnceInBoardOrder() {
        val listed = LumenSettingsRoot.sections.flatten()
        assertEquals(SettingsGroup.entries.toSet(), listed.toSet())
        assertEquals(SettingsGroup.entries.size, listed.size)
        assertEquals(listOf(SettingsGroup.General, SettingsGroup.Appearance, SettingsGroup.Pen,
            SettingsGroup.Study, SettingsGroup.Audio, SettingsGroup.Sync, SettingsGroup.Privacy), listed.take(7))
        assertEquals(6, LumenSettingsRoot.sections.size)
        assertTrue(LumenSettingsRoot.sections.none { it.isEmpty() })
    }

    @Test
    fun eachGroupHasTheAndroidTileHue() {
        // One colour per group on every device: Privacy teal, Appearance blue, Pen orange (board settings.js).
        assertEquals(org.inkstead.inkdesign.LumenTileHue.Teal, SettingsGroup.Privacy.lumenHue)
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
    fun developerIsInDebugBuildsOnlyWithASwitchPerArea() {
        assertTrue(LumenSettingsRoot.showsDeveloper(debugBuild = true))
        assertFalse(LumenSettingsRoot.showsDeveloper(debugBuild = false))
        assertEquals(LumenArea.entries.toList(), LumenDeveloper.areas)
        assertEquals(LumenArea.ExtraPlaces, LumenDeveloper.areas.last())
        assertEquals(R.string.lumen_area_extra_places, LumenDeveloper.title(LumenArea.ExtraPlaces))
        assertEquals(LumenDeveloper.areas.size, LumenDeveloper.areas.map(LumenDeveloper::title).toSet().size)
    }

    @Test
    fun allIncludesPlacesWithoutChangingTheStoredSwitch() {
        val store: MutableMap<String, String> = LumenArea.entries.associateTo(HashMap()) { it.key to "false" }
        val flags = LumenFlags(store::get, { k, v -> if (v == null) store.remove(k) else store[k] = v }, debugBuild = true)
        LumenFlags.allForThisRun = true
        assertTrue(flags.shell)
        assertTrue(flags.settings)
        assertTrue(flags.showsExtraPlaces)
        assertTrue(store.values.all { it == "false" })
        LumenFlags.allForThisRun = false
        flags.set(LumenArea.Shell, true)
        assertFalse(flags.showsExtraPlaces)
        flags.set(LumenArea.ExtraPlaces, true)
        assertTrue(flags.showsExtraPlaces)
        assertEquals(null, store["lumen.extraPlaces"])
    }

    @Test
    fun android13LumenGeneralUsesSingleLanguageRow() {
        assertTrue(org.inkstead.app.ui.lumenSingleLanguageRow(lumenSettings = true, systemLanguagePicker = true))
        assertFalse(org.inkstead.app.ui.lumenSingleLanguageRow(lumenSettings = true, systemLanguagePicker = false))
        assertFalse(org.inkstead.app.ui.lumenSingleLanguageRow(lumenSettings = false, systemLanguagePicker = true))
        assertFalse(org.inkstead.app.ui.lumenSingleLanguageRow(lumenSettings = false, systemLanguagePicker = false))
    }
}
