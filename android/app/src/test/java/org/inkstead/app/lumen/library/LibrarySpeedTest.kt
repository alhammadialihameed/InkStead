// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import java.io.File
import org.inkstead.app.ui.listingCacheKey
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Tab switches and scrolling All notes in Lumen: no work that the old library did not do. */
class LibrarySpeedTest {
    @Test
    fun lumenCachesTheListingPerLockState() {
        val before = listingCacheKey("", "Modified", 3)
        assertEquals(before, listingCacheKey("", "Modified", 3))
        // A lock or an unlock bumps the revision: the list read before it is never drawn after it.
        assertNotEquals(before, listingCacheKey("", "Modified", 4))
        assertEquals("Physics\u0000Modified", listingCacheKey("Physics", "Modified", null))
    }

    @Test
    fun theLibraryScreenReadsTheCacheInLumenToo() {
        val source = File("src/main/java/org/inkstead/app/ui/LibraryScreen.kt").readText()
        assertFalse(source.contains("if (lumen) null else repository.cachedListing"))
        assertTrue(source.contains("contentType = { _, _ -> \"row\" }"))
    }

    @Test
    fun tilesDoNotBuildTheirOwnSettings() {
        val parts = File("src/main/java/org/inkstead/app/lumen/library/LumenLibraryParts.kt").readText()
        val sample = parts.substringAfter("internal fun isSample(").substringBefore("\n}\n")
        assertTrue(sample.contains("LocalAppSettings.current"))
    }

    @Test
    fun theTopBarRecomposesOnlyWhenTheTitleCrossesIntoIt() {
        val frames = File("src/main/java/org/inkstead/app/lumen/shell/LumenFrames.kt").readText()
        assertEquals(2, Regex("derivedStateOf \\{ titles\\.of\\(").findAll(frames).count())
        assertFalse(frames.contains(").inBar,"))
    }
}
