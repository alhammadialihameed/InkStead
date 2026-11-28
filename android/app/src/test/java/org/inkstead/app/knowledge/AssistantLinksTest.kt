// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.ui.Place
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** ORG-20: the links Google Assistant, Gemini and shortcuts open. */
class AssistantLinksTest {
    private fun parse(s: String) = KnowledgeRoutes.parseLink(s)

    @Test
    fun actionsBecomeLinks() {
        // ORG-20: the search term is kept (Knowledge's M12 audit, #858).
        assertEquals(KnowledgeRoutes.Link.Find("cells"), parse("inkstead://assistant/find?q=cells"))
        assertEquals(KnowledgeRoutes.Link.Find("cell walls"), parse("inkstead://assistant/find?q=cell%20walls"))
        assertEquals(KnowledgeRoutes.Link.Go(Place.Search), parse("inkstead://assistant/find"))
        assertEquals(KnowledgeRoutes.Link.Go(Place.Search), parse("inkstead://assistant/find?q=%20"))
        assertEquals(KnowledgeRoutes.Link.Record, parse("inkstead://assistant/record"))
        assertEquals(KnowledgeRoutes.Link.NewNote("Buy milk"), parse("inkstead://assistant/new?text=Buy%20milk"))
        assertEquals(KnowledgeRoutes.Link.Open("Biology/Cells.md", null), parse("inkstead://assistant/open?path=Biology%2FCells.md"))
        assertEquals(
            KnowledgeRoutes.Link.AddToNote("Lab.md", "Second line"),
            parse("inkstead://assistant/add?path=Lab.md&text=Second+line"),
        )
        assertEquals(KnowledgeRoutes.Link.AddTask("Call Ana", "2026-12-01"), parse("inkstead://assistant/task?text=Call+Ana&due=2026-12-01"))
        assertEquals(KnowledgeRoutes.Link.AddTask("Call Ana", null), parse("inkstead://assistant/task?text=Call+Ana&due=tomorrow"))
    }

    @Test
    fun incompleteActionsAreIgnored() {
        assertNull(parse("inkstead://assistant/add?path=Lab.md"))
        assertNull(parse("inkstead://assistant/task?text=%20"))
        assertNull(parse("inkstead://assistant/unknown"))
    }
}
