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
}
