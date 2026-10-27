// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import java.time.Instant
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit

/**
 * What a saved web page records in its `File.pdf.md` (DOC-12): the URL, when it was saved (UTC,
 * ISO 8601 to the second, as on the other platforms) and, when the page says, its author and
 * publication date from the usual `<meta>` tags.
 */
object WebMeta {
    private val metaTag = Regex("<meta\\b[^>]*>", RegexOption.IGNORE_CASE)
    private fun attr(tag: String, name: String): String? =
        Regex("\\b$name\\s*=\\s*(\"([^\"]*)\"|'([^']*)')", RegexOption.IGNORE_CASE).find(tag)
            ?.let { it.groupValues[2].ifEmpty { it.groupValues[3] } }

    private val authorKeys = listOf("author", "article:author", "dc.creator", "parsely-author", "twitter:creator")
    private val publishedKeys = listOf("article:published_time", "datepublished", "dc.date", "date", "pubdate", "parsely-pub-date")

    /** `2026-10-27T10:00:00Z`. */
    fun timestamp(at: Instant): String = DateTimeFormatter.ISO_INSTANT.format(at.truncatedTo(ChronoUnit.SECONDS))

    /** The `<meta>` values of [html] by lowercased `name`/`property`/`itemprop`; the first wins. */
    fun metaTags(html: String): Map<String, String> {
        val out = LinkedHashMap<String, String>()
        for (m in metaTag.findAll(html)) {
            val tag = m.value
            val key = (attr(tag, "name") ?: attr(tag, "property") ?: attr(tag, "itemprop"))?.trim()?.lowercase() ?: continue
            val value = attr(tag, "content")?.let(::decode)?.trim().orEmpty()
            if (value.isNotEmpty()) out.putIfAbsent(key, value)
        }
        return out
    }

    /** The keys and values for `setDocumentMeta` of a page from [url] saved at [savedAt]. */
    fun forPage(url: String, html: String, savedAt: Instant): Map<String, String> {
        val tags = metaTags(html)
        val out = LinkedHashMap<String, String>()
        out["source-url"] = url
        out["saved"] = timestamp(savedAt)
        authorKeys.firstNotNullOfOrNull { tags[it] }?.takeUnless { it.startsWith("http") }?.let { out["author"] = it }
        publishedKeys.firstNotNullOfOrNull { tags[it] }?.let { out["published"] = it }
        return out
    }

    private fun decode(s: String): String = s
        .replace("&quot;", "\"").replace("&#39;", "'").replace("&apos;", "'")
        .replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&")
}
