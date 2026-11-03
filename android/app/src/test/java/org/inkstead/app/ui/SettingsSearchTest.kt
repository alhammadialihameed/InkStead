// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SettingsSearchTest {
    @Test
    fun everyWordMustBeThere() {
        assertTrue(SettingsSearch.matches("dark", "Theme Appearance dark, light, night"))
        assertTrue(SettingsSearch.matches("  NIGHT  them ", "Theme Appearance dark, light, night"))
        assertFalse(SettingsSearch.matches("dark sync", "Theme Appearance dark, light, night"))
        assertFalse(SettingsSearch.matches("   ", "Theme"))
    }

    @Test
    fun accentsAndArabicMarksDoNotCount() {
        assertTrue(SettingsSearch.matches("theme", "Thème"))
        assertTrue(SettingsSearch.matches("privé", "Privacy prive"))
        assertTrue(SettingsSearch.matches("خط", "خطّ"))
    }

    @Test
    fun resultsKeepTheirOrderAndShowANameOnce() {
        val entries = listOf("Theme" to "dark", "Pages in dark theme" to "dark", "Theme" to "night", "Language" to "")
        val hits = SettingsSearch.search("dark", entries, text = { "${it.first} ${it.second}" }, title = { it.first })
        assertEquals(listOf("Theme", "Pages in dark theme"), hits.map { it.first })
    }

    @Test
    fun theIndexReachesEveryPlace() {
        assertEquals(SettingsTarget.entries.toSet(), SETTINGS_INDEX.map { it.target }.toSet())
    }

    @Test
    fun hitsPutNamesFirstMarkTheMatchAndNameTheOtherWord() {
        val entries = listOf("Theme" to "dark, night", "Pages in dark theme" to "", "Dark mode helper" to "")
        val hits = SettingsSearch.hits(
            "dark",
            entries,
            text = { "${it.first} ${it.second}" },
            title = { it.first },
            others = { it.second },
        )
        assertEquals(listOf("Dark mode helper", "Pages in dark theme", "Theme"), hits.map { it.title })
        assertEquals(9..12, hits[1].mark)
        assertEquals(null, hits[1].synonym)
        assertEquals(null, hits[2].mark)
        assertEquals("dark", hits[2].synonym)
    }

    @Test
    fun theMarkFindsTheOriginalLettersWithoutAccents() {
        assertEquals(0..4, SettingsSearch.mark("theme", "Thème sombre"))
        assertEquals(null, SettingsSearch.mark("pen", "Theme"))
    }

    @Test
    fun hitsStopAtEight() {
        val entries = (1..12).map { "Pen $it" }
        val hits = SettingsSearch.hits("pen", entries, text = { it }, title = { it }, others = { "" })
        assertEquals(SettingsSearch.MAX_HITS, hits.size)
    }
}
