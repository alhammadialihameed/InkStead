// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import java.time.Instant

class WebMetaTest {
    @Test
    fun savedIsUtcToTheSecond() {
        assertEquals("2026-10-27T10:00:00Z", WebMeta.timestamp(Instant.parse("2026-10-27T10:00:00.789Z")))
    }

    @Test
    fun pageMetaHasUrlSavedAuthorAndPublished() {
        val html = """
            <html><head>
            <meta charset="utf-8">
            <meta name="Author" content="Ada &amp; Bob">
            <meta property='article:published_time' content='2026-09-01T08:00:00Z'>
            <meta name="author" content="Someone else">
            </head></html>
        """.trimIndent()
        val meta = WebMeta.forPage("https://example.org/a", html, Instant.parse("2026-10-27T10:00:00Z"))
        assertEquals(
            mapOf(
                "source-url" to "https://example.org/a",
                "saved" to "2026-10-27T10:00:00Z",
                "author" to "Ada & Bob",
                "published" to "2026-09-01T08:00:00Z",
            ),
            meta,
        )
    }

    @Test
    fun noMetaGivesUrlAndSavedOnly() {
        val meta = WebMeta.forPage("https://example.org", "<html></html>", Instant.EPOCH)
        assertEquals(listOf("source-url", "saved"), meta.keys.toList())
        // A profile link is not an author name.
        assertFalse("author" in WebMeta.forPage("u", "<meta name=\"author\" content=\"https://x.example/me\">", Instant.EPOCH))
    }
}
