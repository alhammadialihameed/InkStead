// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.inkstead.app.collab.CollabText
import org.inkstead.app.knowledge.KnowledgeRoutes
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Links come from other apps and web pages: a damaged one is refused and never crashes the app. */
class LinkQueryTest {
    private val bad = listOf("%zz", "%", "%2", "abc%", "%u0041", "%E0%A4%A")

    @Test
    fun damagedPercentCodesAreRefusedInEveryParameter() {
        for (value in bad) {
            assertNull(value, LinkQuery.decode(value))
            for (link in listOf(
                "open?path=$value", "open?path=Cells.md&line=$value", "capture?kind=$value", "capture?via=$value", "daily?x=$value",
                "assistant/find?q=$value", "assistant/new?text=$value", "assistant/open?path=$value",
                "assistant/add?path=$value&text=a", "assistant/add?path=a&text=$value",
                "assistant/task?text=$value", "assistant/task?text=a&due=$value",
            )) {
                assertNull(link, KnowledgeRoutes.parseLink("inkstead://$link"))
            }
            assertNull(value, TransportText.queryParam("org.inkstead.app:/oauth?state=$value", "state"))
            assertNull(value, SyncText.serverOf("inkstead://pair?v=1&s=$value&p=a"))
            assertNull(value, CollabText.nameInLink("inkstead://join?n=$value"))
        }
    }

    @Test
    fun longMissingAndRepeatedValuesAreRefused() {
        val long = "a".repeat(LinkQuery.MAX_LENGTH)
        assertNull(KnowledgeRoutes.parseLink("inkstead://open?path=$long"))
        assertNull(KnowledgeRoutes.parseLink("inkstead://assistant/new?text=$long"))
        assertNull(TransportText.queryParam("org.inkstead.app:/oauth?state=$long", "state"))
        for (link in listOf("open", "open?", "open?path", "open?path=", "open?=a", "assistant/add?text=a", "assistant/task", "nothing?path=a", "")) {
            assertNull(link, KnowledgeRoutes.parseLink("inkstead://$link"))
        }
        assertNull(KnowledgeRoutes.parseLink("inkstead://open?path=a.md&path=b.md"))
        assertNull(TransportText.queryParam("org.inkstead.app:/oauth?state=a&state=b", "state"))
        assertNull(TransportText.queryParam("org.inkstead.app:/oauth?state=a#state=b", "state"))
    }

    @Test
    fun goodLinksStillWork() {
        assertEquals(KnowledgeRoutes.Link.Open("Caf\u00e9 100%.md", 3), KnowledgeRoutes.parseLink(KnowledgeRoutes.openLink("Caf\u00e9 100%.md", 3)))
        assertEquals(mapOf("a" to "1 2", "b" to ""), LinkQuery.params("a=1%202&b=&c"))
        assertEquals(emptyMap<String, String>(), LinkQuery.params(""))
        assertEquals("https://sync.example.org", SyncText.serverOf("inkstead://pair?v=1&s=https%3A%2F%2Fsync.example.org&p=a"))
    }
}
