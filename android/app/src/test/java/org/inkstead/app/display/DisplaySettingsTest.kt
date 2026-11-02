// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.display

import org.inkstead.app.editor.toolbarId
import org.inkstead.app.editor.trayToolsFor
import org.inkstead.app.ink.EditorTool
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DisplaySettingsTest {
    private fun settings(rules: DisplayRules = PlainDisplayRules) = DisplaySettings(null) { rules }

    @Test
    fun startsWithTheDefaultToolbar() {
        val s = settings()
        assertEquals(DisplaySettings.TOOLBAR_CHOICES.defaults, s.toolbar.tools)
        assertEquals(ToolbarPlacement.Floating, s.toolbar.placement)
    }

    @Test
    fun addsRemovesMovesAndResetsTools() {
        val s = settings()
        s.addTool("measure")
        assertEquals("measure", s.toolbar.tools.last())
        s.moveTool(s.toolbar.tools.size - 1, 0)
        assertEquals("measure", s.toolbar.tools.first())
        s.removeTool("ballpoint")
        assertFalse("ballpoint" in s.toolbar.tools)
        // Repeats and tools this app doesn't have are dropped.
        s.updateToolbar(ToolbarSetup(listOf("eraser", "eraser", "connector", "warp"), ToolbarPlacement.Left))
        assertEquals(listOf("eraser"), s.toolbar.tools)
        assertEquals(ToolbarPlacement.Left, s.toolbar.placement)
        s.resetToolbar()
        assertEquals(DisplaySettings.TOOLBAR_CHOICES.defaults, s.toolbar.tools)
        assertEquals(ToolbarPlacement.Floating, s.toolbar.placement)
    }

    @Test
    fun anEmptyToolbarFallsBackToTheDefaults() {
        val s = settings()
        s.updateToolbar(ToolbarSetup(emptyList(), ToolbarPlacement.Top))
        assertEquals(DisplaySettings.TOOLBAR_CHOICES.defaults, s.toolbar.tools)
    }

    @Test
    fun toolbarJsonRoundTrips() {
        val setup = ToolbarSetup(listOf("text", "eraser"), ToolbarPlacement.Right)
        val json = PlainDisplayRules.toolbarJson(setup)
        assertEquals(setup, PlainDisplayRules.parseToolbar(json, DisplaySettings.TOOLBAR_CHOICES))
        assertEquals(PlainDisplayRules.defaultToolbar(DisplaySettings.TOOLBAR_CHOICES), PlainDisplayRules.parseToolbar("broken", DisplaySettings.TOOLBAR_CHOICES))
    }

    @Test
    fun everyAndroidToolHasAToolbarId() {
        val ids = EditorTool.entries.map { it.toolbarId }
        assertEquals(ids.toSet(), DisplaySettings.TOOLBAR_CHOICES.available.toSet())
    }

    @Test
    fun trayShowsOnlyTheM1ToolsWithoutTheCanvas() {
        val setup = ToolbarSetup(listOf("text", "pencil", "laser", "eraser"), ToolbarPlacement.Floating)
        assertEquals(listOf(EditorTool.Pencil, EditorTool.Eraser), trayToolsFor(setup, hasCanvas = false, compact = false))
        assertEquals(listOf(EditorTool.Text, EditorTool.Pencil, EditorTool.Laser, EditorTool.Eraser), trayToolsFor(setup, hasCanvas = true, compact = false))
        assertEquals(EditorTool.basic, trayToolsFor(ToolbarSetup(listOf("laser"), ToolbarPlacement.Floating), hasCanvas = false, compact = false))
    }

    @Test
    fun eyeComfortIsSyncedAndTakenIn() {
        val written = mutableMapOf<String, String>()
        val s = settings()
        s.syncWriter = { k, v -> written[k] = v }
        val comfort = EyeComfort(on = true, strength = 0.7, scheduled = true, fromMinute = 1200, toMinute = 420)
        s.updateEyeComfort(comfort)
        assertEquals(comfort, PlainDisplayRules.parseEyeComfort(written[DisplaySettings.EYE_COMFORT_KEY]))
        // Another device changed it.
        val other = comfort.copy(strength = 0.3)
        s.applySynced { if (it == DisplaySettings.EYE_COMFORT_KEY) PlainDisplayRules.eyeComfortJson(other) else null }
        assertEquals(other, s.eyeComfort)
    }

    @Test
    fun aDeviceWithEyeComfortSeedsTheSyncedSetting() {
        val written = mutableMapOf<String, String>()
        val s = settings()
        s.updateEyeComfort(EyeComfort(on = true))
        s.syncWriter = { k, v -> written[k] = v }
        s.applySynced { null }
        assertTrue(written.containsKey(DisplaySettings.EYE_COMFORT_KEY))
    }

    @Test
    fun theTintFollowsTheSchedule() {
        val comfort = EyeComfort(on = true, strength = 1.0, scheduled = true, fromMinute = 21 * 60, toMinute = 7 * 60)
        assertEquals(0.0, PlainDisplayRules.tint(comfort, 12 * 60).alpha, 0.0)
        assertEquals(0.4, PlainDisplayRules.tint(comfort, 23 * 60).alpha, 1e-9)
        assertEquals(60, PlainDisplayRules.minutesToChange(comfort, 20 * 60))
        assertNull(PlainDisplayRules.minutesToChange(comfort.copy(scheduled = false), 0))
    }

    @Test
    fun einkIsOfferedOnceOnARecognisedDevice() {
        val boox = object : DisplayRules by PlainDisplayRules {
            override fun looksLikeEink(manufacturer: String, brand: String, model: String, device: String) = brand == "BOOX"
        }
        val s = settings(boox)
        assertFalse(s.shouldOfferEink("Google", "google", "Pixel Tablet", "tangorpro"))
        assertTrue(s.shouldOfferEink("Onyx", "BOOX", "Tab Ultra", "tabultra"))
        s.declineEink()
        assertFalse(s.shouldOfferEink("Onyx", "BOOX", "Tab Ultra", "tabultra"))
        val t = settings(boox)
        t.updateEink(true)
        assertTrue(t.eink)
        assertFalse(t.shouldOfferEink("Onyx", "BOOX", "Tab Ultra", "tabultra"))
    }
}
