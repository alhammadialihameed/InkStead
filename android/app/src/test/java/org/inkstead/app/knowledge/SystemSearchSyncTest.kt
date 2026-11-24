// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** ORG-08 (review of #429): system search never keeps a title it should have lost, and a core error never empties it. */
class SystemSearchSyncTest {
    private fun entry(path: String, title: String) = SystemSearchEntry("lib-1:$path", path, title, false, 1)

    private class FakeIndex : TitleIndex {
        /** Ids the next removal refuses (AppSearch reports them as failures in its batch result). */
        val refuse = HashSet<String>()
        var throwNext = false
        val removed = ArrayList<List<String>>()
        val put = ArrayList<List<String>>()

        override fun remove(ids: List<String>): Set<String> {
            removed += ids
            if (throwNext) {
                throwNext = false
                throw IllegalStateException("index closed")
            }
            val done = ids.filter { it !in refuse }.toSet()
            refuse.clear()
            return done
        }

        override fun put(entries: List<SystemSearchEntry>): Set<String> {
            put += entries.map { it.id }
            return entries.map { it.id }.toSet()
        }
    }

    @Test
    fun anIdIsKeptUntilItsRemovalSucceeds() {
        val index = FakeIndex()
        val sync = SystemSearchSync()
        val diary = entry("Diary.md", "Diary")
        val cells = entry("Cells.md", "Cells")
        sync.apply(Result.success(listOf(diary, cells)), index)
        // Both left the list (encrypted); the index refuses the diary's removal once.
        index.refuse += diary.id
        assertFalse(sync.apply(Result.success(emptyList()), index))
        assertEquals(setOf(diary.id), sync.indexedIds)
        // A removal that throws keeps it too.
        index.throwNext = true
        assertFalse(sync.apply(Result.success(emptyList()), index))
        assertEquals(setOf(diary.id), sync.indexedIds)
        // The retry removes it.
        assertTrue(sync.apply(Result.success(emptyList()), index))
        assertTrue(sync.indexedIds.isEmpty())
    }

    @Test
    fun aCoreErrorLeavesTheIndexAsItIs() {
        val index = FakeIndex()
        val sync = SystemSearchSync()
        val cells = entry("Cells.md", "Cells")
        sync.apply(Result.success(listOf(cells)), index)
        assertFalse(sync.apply(Result.failure(IllegalStateException("core")), index))
        assertTrue(index.removed.isEmpty())
        assertEquals(setOf(cells.id), sync.indexedIds)
    }

    @Test
    fun turnedOffRemovesEveryTitle() {
        val index = FakeIndex()
        val sync = SystemSearchSync()
        sync.apply(Result.success(listOf(entry("A.md", "A"), entry("B.md", "B"))), index)
        assertTrue(sync.apply(Result.success(emptyList()), index))
        assertEquals(listOf(listOf("lib-1:A.md", "lib-1:B.md")), index.removed)
        assertTrue(sync.indexedIds.isEmpty())
    }
}
