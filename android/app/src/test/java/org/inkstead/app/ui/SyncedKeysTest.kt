// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Synced settings as the app frame passes them in: it fetches [AppSettings.READ_SYNCED_KEYS] from the library
 * and hands only those to [AppSettings.applySynced]. The iPad's keys are written out as literals, because they
 * are what the other app stores.
 */
class SyncedKeysTest {

    /** What the app frame does: fetch the listed keys, pass nothing else on. */
    private fun AppSettings.applyLibrary(library: Map<String, String>) =
        applySynced { key -> if (key in AppSettings.READ_SYNCED_KEYS) library[key] else null }

    @Test
    fun everySyncedKeyReadIsFetched() {
        val read = mutableSetOf<String>()
        AppSettings.inMemory().applySynced { key -> read += key; null }
        assertEquals(emptySet<String>(), read - AppSettings.READ_SYNCED_KEYS.toSet())
    }

    @Test
    fun motionOffChosenOnAnIpadIsKeptAndNotWrittenOver() {
        val settings = AppSettings.inMemory()
        val written = HashMap<String, String>()
        settings.syncWriter = { k, v -> written[k] = v }

        settings.applyLibrary(mapOf("a11y.reduceMotionOff" to "true"))

        assertTrue(settings.reduceMotionOff)
        assertNull(written["a11y.reduceMotionOff"])
    }

    @Test
    fun readHandwritingAloudFollowsTheIpad() {
        val settings = AppSettings.inMemory()
        assertTrue(settings.readHandwritingAloud)

        settings.applyLibrary(mapOf("a11y.readHandwriting" to "false"))

        assertFalse(settings.readHandwritingAloud)
    }

    @Test
    fun readHandwritingAloudIsSentUnderTheIpadsKey() {
        val settings = AppSettings.inMemory()
        val written = HashMap<String, String>()
        settings.syncWriter = { k, v -> written[k] = v }

        settings.updateReadHandwritingAloud(false)

        assertEquals("false", written["a11y.readHandwriting"])
    }
}
