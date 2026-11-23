// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** ORG-08: note titles in system search follow the core's list, titles only. */
class SystemSearchTest {
    private fun entry(path: String, title: String, ms: Long = 1) =
        SystemSearchEntry("lib-1:$path", path, title, path.endsWith(".ink"), ms)

    @Test
    fun onlyWhatChangedIsSentAgain() {
        val cells = entry("Cells.md", "Cells")
        val lab = entry("Lab.ink", "Lab")
        val first = SystemSearchPlan.make(emptyMap(), listOf(cells, lab))
        assertEquals(listOf(cells, lab), first.index)
        assertTrue(first.remove.isEmpty())

        val indexed = mapOf(cells.id to cells, lab.id to lab)
        assertEquals(SystemSearchPlan(), SystemSearchPlan.make(indexed, listOf(cells, lab)))
        // Renamed, and gone (deleted, encrypted, locked or the setting turned off).
        val renamed = entry("Cells.md", "Cell biology", 2)
        val plan = SystemSearchPlan.make(indexed, listOf(renamed))
        assertEquals(listOf(renamed), plan.index)
        assertEquals(listOf(lab.id), plan.remove)
        assertEquals(listOf(cells.id, lab.id), SystemSearchPlan.make(indexed, emptyList()).remove)
    }

    @Test
    fun anEntryOpensItsNote() {
        val link = SystemSearchPlan.link(entry("Biology/Cell biology.md", "Cell biology"))
        assertEquals(
            KnowledgeRoutes.Link.Open("Biology/Cell biology.md", null),
            KnowledgeRoutes.parseLink(link),
        )
    }
}
