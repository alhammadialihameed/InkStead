// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import org.inkstead.app.encryption.FakePrefs
import org.inkstead.app.markdown.EditorMode
import org.inkstead.app.lumen.shell.LumenShell
import org.inkstead.app.lumen.shell.LumenTab
import org.inkstead.app.ui.AppSettings
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The Lumen flags: one per area, on by default, kept on this device only, all on for a debug run. */
class LumenFlagsTest {
    private val store = HashMap<String, String>()

    private fun flags(debug: Boolean = true) = LumenFlags(store::get, { k, v -> if (v == null) store.remove(k) else store[k] = v }, debug)

    /** A device that turned every area off, the baseline of the launch extras. */
    private fun allOff() = LumenArea.entries.forEach { store[it.key] = "false" }

    private fun nothingTurnedOn() = assertTrue(store.values.all { it == "false" })

    @After
    fun reset() {
        LumenFlags.allForThisRun = false
        LumenFlags.onForThisRun = emptySet()
    }

    @Test
    fun everyAreaHasItsOwnFlagAndAllStartOn() {
        assertEquals(
            listOf("shell", "firstRun", "library", "today", "search", "markdown", "settings", "notebook", "pdf", "share", "sync", "tasks", "study", "import", "voice", "whiteboard", "scan", "knowledge", "extras", "math", "ai", "slides", "epub", "extraPlaces"),
            LumenArea.entries.map { it.key.removePrefix("lumen.") },
        )
        val flags = flags()
        for (area in LumenArea.entries) assertTrue(area.name, flags.isOn(area))
        // The Lumen shell shows the extra places by default.
        assertTrue(flags.showsExtraPlaces)
        assertTrue(AppSettings.inMemory().lumen.shell)
        assertTrue(flags(debug = false).anyOn)
    }

    @Test
    fun appSettingsRetireOnlyRolloutKeysAndKeepEditorModesAcrossRestarts() {
        val prefs = FakePrefs()
        val fresh = AppSettings(prefs)
        for (area in LumenArea.entries) assertTrue(area.key, fresh.lumen.isOn(area))
        assertEquals(EditorMode.Advanced, fresh.editorModes.deviceDefault)
        fresh.editorModes.deviceDefault = EditorMode.Simple
        fresh.editorModes.choose(EditorMode.Advanced, "Lab.md", forEveryNote = false)
        prefs.edit().putString("lumen.tray.position", "left").apply()
        val personal = prefs.all.toMap()
        LumenArea.entries.forEach { prefs.edit().putString(it.key, "false").apply() }
        repeat(2) {
            val settings = AppSettings(prefs)
            for (area in LumenArea.entries) assertTrue(area.key, settings.lumen.isOn(area))
            assertEquals(EditorMode.Simple, settings.editorModes.openMode("Other.md"))
            assertEquals(EditorMode.Advanced, settings.editorModes.openMode("Lab.md"))
            assertEquals(personal, prefs.all)
        }
    }

    @Test
    fun keysAreNotTestOrDebugSwitches() {
        for (area in LumenArea.entries) {
            for (prefix in listOf("test.", "debug.", "demo.", "perf.", "stub.", "fake.")) {
                assertFalse(area.key, area.key.startsWith(prefix))
            }
        }
    }

    @Test
    fun anAreaTurnedOffIsStoredOnThisDeviceAndOnRemovesIt() {
        val flags = flags()
        flags.set(LumenArea.Library, false)
        assertFalse(flags.library)
        assertEquals("false", store["lumen.library"])
        assertFalse(flags().library)
        flags.set(LumenArea.Library, true)
        assertTrue(flags.library)
        assertNull(store["lumen.library"])
        // A device that turned an area on before the default changed keeps it on.
        store["lumen.pdf"] = "true"
        assertTrue(flags().pdf)
    }

    @Test
    fun storedPlacesWorkInReleaseAndDebug() {
        allOff()
        val tester = flags(debug = false)
        tester.set(LumenArea.Shell, true)
        assertFalse(tester.showsExtraPlaces)
        tester.set(LumenArea.ExtraPlaces, true)
        assertTrue(tester.showsExtraPlaces)
        assertTrue(flags(debug = false).showsExtraPlaces)
        store["lumen.extraPlaces"] = "false"
        val debug = flags(debug = true)
        assertFalse(debug.showsExtraPlaces)
        debug.set(LumenArea.ExtraPlaces, true)
        assertTrue(debug.showsExtraPlaces)
    }

    @Test
    fun theLaunchExtraTurnsEveryAreaOnInDebugBuildsOnly() {
        allOff()
        LumenFlags.allForThisRun = true
        val debug = flags(debug = true)
        for (area in LumenArea.entries) assertTrue(area.name, debug.isOn(area))
        assertTrue(debug.allOnForThisRun)
        assertTrue(debug.showsExtraPlaces)
        assertEquals(LumenArea.entries.toSet(), LumenFlags.ALL_FOR_THIS_RUN)
        // Nothing is stored: the next plain start has the stored flags.
        nothingTurnedOn()
        val release = flags(debug = false)
        for (area in LumenArea.entries) assertFalse(area.name, release.isOn(area))
        assertFalse(release.allOnForThisRun)
    }

    @Test
    fun theOnExtraCanStillNameTheExtraPlaces() {
        LumenFlags.onForThisRun = LumenFlags.areasIn("shell,extraPlaces")
        val debug = flags(debug = true)
        assertTrue(debug.isOn(LumenArea.ExtraPlaces))
        assertTrue(debug.showsExtraPlaces)
    }

    @Test
    fun theOnExtraNamesAreasForOneDebugRun() {
        assertEquals(setOf(LumenArea.Shell, LumenArea.Today), LumenFlags.areasIn("shell, lumen.today"))
        assertEquals(setOf(LumenArea.ExtraPlaces), LumenFlags.areasIn("EXTRAPLACES,nothing,"))
        assertTrue(LumenFlags.areasIn(null).isEmpty())
        allOff()
        LumenFlags.onForThisRun = LumenFlags.areasIn("shell")
        val debug = flags(debug = true)
        assertTrue(debug.shell)
        assertFalse(debug.library)
        // The Lumen shell alone hides the extra places until ExtraPlaces is turned on.
        assertFalse(debug.showsExtraPlaces)
        nothingTurnedOn()
        val release = flags(debug = false)
        assertFalse(release.shell)
        assertTrue(release.showsExtraPlaces)
    }

    @Test
    fun shellNavigationFollowsFlagOffOnAndLumenAll() {
        val five = listOf(LumenTab.Today, LumenTab.Notes, LumenTab.Study, LumenTab.Tasks, LumenTab.Voice)
        val three = listOf(LumenTab.Today, LumenTab.Notes, LumenTab.Search)

        // Every area turned off: classic navigation keeps all places and tags.
        allOff()
        val off = flags(debug = true)
        assertFalse(off.shell)
        assertFalse(off.isOn(LumenArea.ExtraPlaces))
        assertTrue(off.showsExtraPlaces)
        assertTrue(LumenShell.showsTags(off.shell, off.showsExtraPlaces))

        // Stored flags on (shell alone vs shell + ExtraPlaces) in both debug and release builds.
        val on = flags(debug = false)
        on.set(LumenArea.Shell, true)
        assertEquals(three, LumenShell.phoneTabs(on.showsExtraPlaces))
        assertFalse(LumenShell.showsTags(on.shell, on.showsExtraPlaces))
        on.set(LumenArea.ExtraPlaces, true)
        assertEquals(five, LumenShell.phoneTabs(on.showsExtraPlaces))
        assertEquals(LumenTab.entries, LumenShell.railTabs(on.showsExtraPlaces))
        assertTrue(LumenShell.showsTags(on.shell, on.showsExtraPlaces))

        // lumen.all includes ExtraPlaces in debug builds without persisting, leaving release unchanged.
        allOff()
        LumenFlags.allForThisRun = true
        val debugAll = flags(debug = true)
        assertTrue(debugAll.shell)
        assertTrue(debugAll.isOn(LumenArea.ExtraPlaces))
        assertTrue(debugAll.showsExtraPlaces)
        assertEquals(five, LumenShell.phoneTabs(debugAll.showsExtraPlaces))
        assertEquals(LumenTab.entries, LumenShell.railTabs(debugAll.showsExtraPlaces))
        assertTrue(LumenShell.showsTags(debugAll.shell, debugAll.showsExtraPlaces))
        val releaseAll = flags(debug = false)
        assertFalse(releaseAll.shell)
        assertFalse(releaseAll.isOn(LumenArea.ExtraPlaces))
        assertTrue(releaseAll.showsExtraPlaces)
    }
}
