// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.ui.OpenDoc
import org.inkstead.app.ui.Place
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class KnowledgeRoutesTest {
    @Test
    fun filesOpenByName() {
        assertEquals(OpenDoc.Knowledge("base", "Lists/Reading.base"), KnowledgeRoutes.docFor("Lists/Reading.base"))
        assertEquals("todo", KnowledgeRoutes.docFor("todo.txt")?.kind)
        assertEquals("todo", KnowledgeRoutes.docFor("Tasks/done.txt")?.kind)
        assertEquals("calendar", KnowledgeRoutes.docFor("Plans/my.txt", calendarPath = "Plans/my.txt")?.kind)
        assertNull(KnowledgeRoutes.docFor("Notes/readme.txt"))
        assertNull(KnowledgeRoutes.docFor("Note.md"))
    }

    @Test
    fun placesAndDocsRoundTrip() {
        listOf(Place.Knowledge("today"), Place.Knowledge("todo")).forEach { assertEquals(it, Place.decode(it.encode())) }
        listOf(OpenDoc.Knowledge("base", "a:b/c.base"), OpenDoc.Knowledge("slides", "Talk.md")).forEach {
            assertEquals(it, OpenDoc.decode(it.encode()))
        }
    }

    @Test
    fun links() {
        assertEquals(KnowledgeRoutes.Link.Daily, KnowledgeRoutes.parseLink("inkstead://daily"))
        assertEquals(KnowledgeRoutes.Link.Capture("notebook"), KnowledgeRoutes.parseLink("inkstead://capture?kind=notebook"))
        assertEquals(KnowledgeRoutes.Link.Capture("note"), KnowledgeRoutes.parseLink("inkstead://capture?kind=photo"))
        assertEquals(KnowledgeRoutes.Link.Capture("notebook", "widget"), KnowledgeRoutes.parseLink(KnowledgeRoutes.captureLink("notebook", "widget")))
        assertEquals(KnowledgeRoutes.Link.Capture("note", "link"), KnowledgeRoutes.parseLink("inkstead://capture?kind=note&via=elsewhere"))
        assertEquals(KnowledgeRoutes.Link.Go(Place.Tasks), KnowledgeRoutes.parseLink("inkstead://tasks"))
        val open = KnowledgeRoutes.openLink("Daily notes/2026 10 27.md", 4)
        assertEquals(KnowledgeRoutes.Link.Open("Daily notes/2026 10 27.md", 4), KnowledgeRoutes.parseLink(open))
        assertNull(KnowledgeRoutes.parseLink("https://example.org"))
    }
}
