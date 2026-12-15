// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.app.ui.AppSettings
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The Lumen library is off until its flag is on: the library screens read `lumen.library` and draw the old library
 * without it. Tags in the Lumen Notes home follow the extra places.
 */
class LumenLibraryFlagTest {
    @After
    fun reset() {
        LumenFlags.allForThisRun = false
    }

    @Test
    fun theLibraryIsOffByDefaultAndOnByItsFlag() {
        val settings = AppSettings.inMemory().apply { LumenArea.entries.forEach { lumen.set(it, false) } }
        assertFalse(settings.lumen.library)
        settings.lumen.set(LumenArea.Library, true)
        assertTrue(settings.lumen.library)
        // The library alone does not move the shell, so the large title stays with the old bar.
        assertFalse(settings.lumen.shell)
    }

    @Test
    fun tagsShowOnlyWithTheExtraPlaces() {
        val store: MutableMap<String, String> = LumenArea.entries.associateTo(HashMap()) { it.key to "false" }
        val flags = LumenFlags(store::get, { k, v -> if (v == null) store.remove(k) else store[k] = v }, debugBuild = true)
        flags.set(LumenArea.Library, true)
        // Without the Lumen shell every place shows, as today.
        assertTrue(flags.showsExtraPlaces)
        flags.set(LumenArea.Shell, true)
        assertFalse(flags.showsExtraPlaces)
        flags.set(LumenArea.ExtraPlaces, true)
        assertTrue(flags.showsExtraPlaces)
    }
}
