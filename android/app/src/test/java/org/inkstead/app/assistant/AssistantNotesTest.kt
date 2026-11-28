// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.assistant

import org.inkstead.app.knowledge.KnowledgeRoutes
import org.inkstead.app.knowledge.SystemSearchEntry
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.SearchHit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** ORG-20 App Functions: the assistant sees only what system search may show, titles only. */
class AssistantNotesTest {
    private fun entry(path: String, title: String = path.substringAfterLast('/').removeSuffix(".md")) =
        SystemSearchEntry("lib:$path", path, title, notebook = false, modifiedMs = 0)

    private fun hit(path: String) = SearchHit(path, path, ItemKind.Note, "secret first line", 0)

    @Test
    fun onlyAllowedNotesAreFound() {
        val allowed = listOf(entry("Biology/Cells.md"), entry("Biology/Plants.md"))
        val hits = listOf(hit("Private/Diary.md"), hit("Biology/Plants.md"), hit("Biology/Cells.md"), hit("Biology/Plants.md"))
        val found = AssistantNotes.allowed(hits, allowed)
        assertEquals(listOf("Biology/Plants.md", "Biology/Cells.md"), found.map { it.path })
        assertEquals(listOf("Plants", "Cells"), found.map { it.title })
    }

    @Test
    fun nothingWhileTheSettingIsOff() {
        assertEquals(emptyList<AssistantNotes.Found>(), AssistantNotes.allowed(listOf(hit("Biology/Cells.md")), emptyList()))
        assertNull(AssistantNotes.find("Biology/Cells.md", emptyList()))
    }

    @Test
    fun atMostTheLimit() {
        val allowed = (1..20).map { entry("n$it.md") }
        assertEquals(10, AssistantNotes.allowed(allowed.map { hit(it.path) }, allowed).size)
    }

    @Test
    fun linksOpenThroughTheApp() {
        val link = AssistantNotes.openLink("Biology/Cell walls.md")
        assertEquals(KnowledgeRoutes.Link.Open("Biology/Cell walls.md", null), KnowledgeRoutes.parseLink(link))
        assertEquals(KnowledgeRoutes.Link.Record, KnowledgeRoutes.parseLink(AssistantNotes.RECORD_LINK))
    }

    @Test
    fun noteTextIsTrimmed() {
        assertEquals("Buy milk", AssistantNotes.noteText("  Buy milk \n"))
        assertEquals("", AssistantNotes.noteText(null))
    }
}
