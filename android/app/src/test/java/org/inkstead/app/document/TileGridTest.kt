// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TileGridTest {
    @Test
    fun levelsAreNeverBlurrierThanTheScreen() {
        for (s in listOf(0.3f, 1f, 1.2f, 2.5f, 7f, 19f)) {
            assertTrue(TileGrid.scaleOf(TileGrid.levelFor(s)) >= s - 1e-4f)
            assertTrue(TileGrid.scaleOf(TileGrid.levelFor(s) - 1) < s)
        }
        assertEquals(0, TileGrid.levelFor(1f))
    }

    @Test
    fun onlyVisibleTilesAreAskedFor() {
        // At scale 1 a tile is 512 points: an A4 page needs two rows of two.
        val all = TileGrid.visibleTiles(0, 0, 595f, 842f, DocRect(0f, 0f, 595f, 842f))
        assertEquals(4, all.size)
        val corner = TileGrid.visibleTiles(0, 0, 595f, 842f, DocRect(-100f, -100f, 200f, 200f))
        assertEquals(1, corner.size)
        assertTrue(TileGrid.visibleTiles(0, 0, 595f, 842f, DocRect(700f, 0f, 100f, 100f)).isEmpty())
        val clipped = TileGrid.clipped(all.last(), 595f, 842f)
        assertEquals(83f, clipped.width, 0.01f)
        assertEquals(330f, clipped.height, 0.01f)
    }

    @Test
    fun cacheBudgetIsBounded() {
        assertEquals(32L shl 20, TileGrid.cacheBudget(10L shl 20))
        assertEquals(512L shl 20, TileGrid.cacheBudget(8L shl 30))
        assertEquals(100L shl 20, TileGrid.cacheBudget(400L shl 20))
    }

    @Test
    fun lruEvictsOldestAndShrinks() {
        val lru = SizedLru<String, Int>(10) { it.toLong() }
        lru.put("a", 4)
        lru.put("b", 4)
        lru["a"]
        lru.put("c", 4)
        assertNull(lru["b"])
        assertEquals(8, lru.size)
        lru.shrink()
        assertEquals(4, lru.size)
        assertEquals(setOf("c"), lru.keys())
    }
}
