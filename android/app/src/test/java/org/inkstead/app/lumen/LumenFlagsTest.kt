// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import org.inkstead.app.ui.AppSettings
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The Lumen flags: one per area, off by default, kept on this device only, all on for a debug run. */
class LumenFlagsTest {
    private val store = HashMap<String, String>()

    private fun flags(debug: Boolean = true) = LumenFlags(store::get, { k, v -> if (v == null) store.remove(k) else store[k] = v }, debug)

    @After
    fun reset() {
        LumenFlags.allForThisRun = false
        LumenFlags.onForThisRun = emptySet()
    }

    @Test
    fun everyAreaHasItsOwnFlagAndAllStartOff() {
        assertEquals(
            listOf("shell", "firstRun", "library", "today", "search", "markdown", "settings", "notebook", "pdf", "share", "sync", "tasks", "study", "import", "voice", "whiteboard", "scan", "knowledge", "extras", "math", "ai", "slides", "epub", "extraPlaces"),
            LumenArea.entries.map { it.key.removePrefix("lumen.") },
        )
        val flags = flags()
        for (area in LumenArea.entries) assertFalse(area.name, flags.isOn(area))
        // Nothing changes while the flags are off: the extra places show as today.
        assertTrue(flags.showsExtraPlaces)
        assertFalse(AppSettings.inMemory().lumen.shell)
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
    fun aFlagIsStoredOnThisDeviceAndOffRemovesIt() {
        val flags = flags()
        flags.set(LumenArea.Library, true)
        assertTrue(flags.library)
        assertEquals("true", store["lumen.library"])
        assertTrue(flags().library)
        flags.set(LumenArea.Library, false)
        assertFalse(flags.library)
        assertNull(store["lumen.library"])
    }

    @Test
    fun storedPlacesWorkInReleaseAndDebug() {
        val tester = flags(debug = false)
        tester.set(LumenArea.Shell, true)
        assertFalse(tester.showsExtraPlaces)
        tester.set(LumenArea.ExtraPlaces, true)
        assertTrue(tester.showsExtraPlaces)
        assertTrue(flags(debug = false).showsExtraPlaces)
        store.remove("lumen.extraPlaces")
        val debug = flags(debug = true)
        assertFalse(debug.showsExtraPlaces)
        debug.set(LumenArea.ExtraPlaces, true)
        assertTrue(debug.showsExtraPlaces)
    }

    @Test
    fun theLaunchExtraTurnsEveryAreaOnInDebugBuildsOnly() {
        LumenFlags.allForThisRun = true
        val debug = flags(debug = true)
        for (area in LumenArea.entries) assertTrue(area.name, debug.isOn(area))
        assertTrue(debug.allOnForThisRun)
        assertTrue(debug.showsExtraPlaces)
        assertEquals(LumenArea.entries.toSet(), LumenFlags.ALL_FOR_THIS_RUN)
        // Nothing is stored: the next plain start has the stored flags.
        assertTrue(store.isEmpty())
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
        LumenFlags.onForThisRun = LumenFlags.areasIn("shell")
        val debug = flags(debug = true)
        assertTrue(debug.shell)
        assertFalse(debug.library)
        // The Lumen shell alone hides the extra places: what testers see.
        assertFalse(debug.showsExtraPlaces)
        assertTrue(store.isEmpty())
        val release = flags(debug = false)
        assertFalse(release.shell)
        assertTrue(release.showsExtraPlaces)
    }
}
