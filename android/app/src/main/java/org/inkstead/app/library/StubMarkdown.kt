// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/**
 * A small line-based Markdown reader for the stub core only. The real parser is comrak in the
 * Rust core; this covers enough (headings, emphasis, code, quotes, lists, tasks, links,
 * wikilinks, embeds, tags, front matter) for the app to be usable without the native library.
 */
object StubMarkdown {

    private val heading = Regex("^(#{1,6})[ \\t]+")
    private val quote = Regex("^>[ \\t]?")
    private val listItem = Regex("^([ \\t]*)([-*+]|\\d+[.)])[ \\t]+")
    private val task = Regex("^\\[([ xX])][ \\t]")
    private val rule = Regex("^[ \\t]*([-*_])([ \\t]*\\1){2,}[ \\t]*$")
    private val fence = Regex("^[ \t]*(`{3,}|~{3,})(.*)$")

    private fun fenceMarker(line: String, open: String?): String? {
        val match = fence.matchEntire(line) ?: return null
        val marker = match.groupValues[1]
        if (open == null) return marker
        return marker.takeIf {
            it.first() == open.first() && it.length >= open.length && match.groupValues[2].isBlank()
        }
    }
    private val tagPattern = Regex("(?<![\\p{L}\\p{N}_#&/])#([\\p{L}\\p{N}_\\-/]*[\\p{L}_\\-][\\p{L}\\p{N}_\\-/]*)")
    private val wikilink = Regex("(!?)\\[\\[([^\\[\\]\\n]+)]]")
    private val mdLink = Regex("(?<!!)\\[([^\\[\\]\\n]+)]\\(([^()\\s]+)\\)")
    private val url = Regex("https?://[^\\s<>()\\[\\]]+")

    private class Delim(val pattern: Regex, val kind: MdSpanKind, val marker: Int)

    private val delims = listOf(
        Delim(Regex("`[^`\\n]+`"), MdSpanKind.InlineCode, 1),
        Delim(Regex("\\*\\*[^*\\n]+\\*\\*|__[^_\\n]+__"), MdSpanKind.Bold, 2),
        Delim(Regex("(?<![*\\p{L}\\p{N}])\\*[^*\\s][^*\\n]*\\*(?!\\*)|(?<![_\\p{L}\\p{N}])_[^_\\s][^_\\n]*_(?![_\\p{L}\\p{N}])"), MdSpanKind.Italic, 1),
        Delim(Regex("~~[^~\\n]+~~"), MdSpanKind.Strike, 2),
        Delim(Regex("==[^=\\n]+=="), MdSpanKind.Highlight, 2),
        Delim(Regex("%%[^%\\n]+%%"), MdSpanKind.Comment, 2),
    )

    /** The lines of [text] with their start offsets. */
    private fun lines(text: String): List<Pair<Int, String>> {
        val out = ArrayList<Pair<Int, String>>()
        var start = 0
        while (true) {
            val nl = text.indexOf('\n', start)
            if (nl < 0) {
                out += start to text.substring(start)
                return out
            }
            out += start to text.substring(start, nl)
            start = nl + 1
        }
    }

    /** Length of the front matter block including its closing line, or 0. */
    fun frontMatterEnd(text: String): Int {
        if (!text.startsWith("---\n") && !text.startsWith("---\r\n")) return 0
        val ls = lines(text)
        for (i in 1 until ls.size) {
            val (start, line) = ls[i]
            if (line.trimEnd() == "---" || line.trimEnd() == "...") return start + line.length
        }
        return 0
    }

    fun spans(text: String): List<MdSpan> {
        val out = ArrayList<MdSpan>()
        val fm = frontMatterEnd(text)
        if (fm > 0) out += MdSpan(0, fm, MdSpanKind.FrontMatter)
        var openFence: String? = null
        var codeStart = 0
        for ((start, line) in lines(text)) {
            val end = start + line.length
            if (end <= fm) continue
            val marker = fenceMarker(line, openFence)
            if (marker != null) {
                out += MdSpan(start, end, MdSpanKind.Syntax)
                if (openFence != null) {
                    out += MdSpan(codeStart, end, MdSpanKind.CodeBlock)
                    openFence = null
                } else {
                    openFence = marker
                    codeStart = start
                }
                continue
            }
            if (openFence != null) continue
            var body = 0
            heading.find(line)?.let { m ->
                val level = m.groupValues[1].length
                out += MdSpan(start, end, MdSpanKind.Heading, level)
                out += MdSpan(start, start + m.range.last + 1, MdSpanKind.Syntax)
                body = m.range.last + 1
            }
            if (body == 0 && rule.matches(line)) {
                out += MdSpan(start, end, MdSpanKind.Rule)
                out += MdSpan(start, end, MdSpanKind.Syntax)
                continue
            }
            if (body == 0) {
                quote.find(line)?.let { m ->
                    out += MdSpan(start, end, MdSpanKind.Quote)
                    out += MdSpan(start, start + m.range.last + 1, MdSpanKind.Syntax)
                    body = m.range.last + 1
                }
            }
            listItem.find(line, body)?.takeIf { it.range.first == body }?.let { m ->
                val depth = m.groupValues[1].replace("\t", "    ").length / 2
                val markerEnd = m.range.last + 1
                out += MdSpan(start + body + m.groupValues[1].length, start + markerEnd, MdSpanKind.ListMarker, depth)
                task.find(line.substring(markerEnd))?.takeIf { it.range.first == 0 }?.let { t ->
                    val kind = if (t.groupValues[1] == " ") MdSpanKind.TaskOpen else MdSpanKind.TaskDone
                    out += MdSpan(start + markerEnd, end, kind)
                }
                body = markerEnd
            }
            inline(line, start, body, out)
        }
        if (openFence != null) out += MdSpan(codeStart, text.length, MdSpanKind.CodeBlock)
        return out.sortedWith(compareBy<MdSpan> { it.start }.thenByDescending { it.end })
    }

    private fun inline(line: String, offset: Int, from: Int, out: MutableList<MdSpan>) {
        val taken = BooleanArray(line.length)
        fun free(r: IntRange) = (r.first..r.last).none { taken[it] }
        fun take(r: IntRange) = (r.first..r.last).forEach { taken[it] = true }

        for (m in wikilink.findAll(line, from)) {
            val r = m.range
            if (!free(r)) continue
            take(r)
            val embed = m.groupValues[1] == "!"
            val open = if (embed) 3 else 2
            out += MdSpan(offset + r.first, offset + r.last + 1, if (embed) MdSpanKind.Embed else MdSpanKind.Wikilink)
            out += MdSpan(offset + r.first, offset + r.first + open, MdSpanKind.Syntax)
            out += MdSpan(offset + r.last - 1, offset + r.last + 1, MdSpanKind.Syntax)
        }
        for (m in mdLink.findAll(line, from)) {
            val r = m.range
            if (!free(r)) continue
            take(r)
            out += MdSpan(offset + r.first, offset + r.last + 1, MdSpanKind.Link)
            out += MdSpan(offset + r.first, offset + r.first + 1, MdSpanKind.Syntax)
            val close = r.first + 1 + m.groupValues[1].length
            out += MdSpan(offset + close, offset + r.last + 1, MdSpanKind.Syntax)
        }
        for (m in url.findAll(line, from)) {
            if (!free(m.range)) continue
            take(m.range)
            out += MdSpan(offset + m.range.first, offset + m.range.last + 1, MdSpanKind.Url)
        }
        for (d in delims) {
            for (m in d.pattern.findAll(line, from)) {
                val r = m.range
                if (!free(r)) continue
                if (d.kind == MdSpanKind.InlineCode) take(r)
                out += MdSpan(offset + r.first, offset + r.last + 1, d.kind)
                out += MdSpan(offset + r.first, offset + r.first + d.marker, MdSpanKind.Syntax)
                out += MdSpan(offset + r.last + 1 - d.marker, offset + r.last + 1, MdSpanKind.Syntax)
            }
        }
        for (m in tagPattern.findAll(line, from)) {
            if (!free(m.range)) continue
            out += MdSpan(offset + m.range.first, offset + m.range.last + 1, MdSpanKind.Tag)
        }
    }

    /** Tags in [text] without "#", as written. */
    fun tags(text: String): List<String> {
        val body = text.substring(frontMatterEnd(text))
        val fromBody = tagPattern.findAll(body).map { it.groupValues[1].trimEnd('/') }.toList()
        val fromProps = properties(text).filter { it.key == "tags" }.flatMap { p ->
            listValues(p.value)
        }.map { it.removePrefix("#") }
        return (fromBody + fromProps).filter { it.isNotEmpty() }.distinct()
    }

    private val inlineCode = Regex("`([^`\\n]+)`")
    private val inlineLinkOrEmbed = Regex(wikilink.pattern + "|" + mdLink.pattern)

    private data class RelativeDestination(val path: String, val anchor: String?)

    /** Parses a relative Markdown link destination; null for empty, `#`-only, or schemed URLs. */
    private fun parseRelativeDestination(rawDestination: String): RelativeDestination? {
        val dest = rawDestination.trim()
        if (dest.isEmpty() || dest.startsWith("#") || hasScheme(dest)) return null
        val rawPath = dest.substringBefore('#')
        val path = percentDecode(rawPath).trim()
        if (path.isEmpty()) return null
        val anchor = dest.substringAfter('#', "")
            .takeIf { it.isNotEmpty() }
            ?.let { percentDecode(it) }
        return RelativeDestination(path, anchor)
    }

    data class LineTargets(val lineNumber: Int, val targets: List<String>)

    /**
     * Wikilink and relative Markdown link targets per 0-based line, skipping front matter,
     * fenced code blocks, and inline code spans.
     */
    fun linkTargetLines(text: String): List<LineTargets> {
        val fm = frontMatterEnd(text)
        val out = ArrayList<LineTargets>()
        var openFence: String? = null
        for ((index, entry) in lines(text).withIndex()) {
            val (start, line) = entry
            if (start + line.length <= fm) continue
            val marker = fenceMarker(line, openFence)
            if (marker != null) {
                openFence = if (openFence == null) marker else null
                continue
            }
            if (openFence != null) continue
            val targets = ArrayList<String>()
            forEachNonCodeSegment(line) { segment ->
                for (m in wikilink.findAll(segment)) {
                    targets += linkTarget(m.groupValues[2])
                }
                for (m in mdLink.findAll(segment)) {
                    parseRelativeDestination(m.groupValues[2])?.let { targets += it.path }
                }
            }
            if (targets.isNotEmpty()) out += LineTargets(index, targets)
        }
        return out
    }

    /** Wikilink and relative Markdown link targets in [text], without "#heading" and "|alias". */
    fun linkTargets(text: String): List<String> = linkTargetLines(text).flatMap { it.targets }

    private inline fun forEachNonCodeSegment(line: String, onText: (String) -> Unit) {
        var cursor = 0
        for (m in inlineCode.findAll(line)) {
            if (m.range.first > cursor) onText(line.substring(cursor, m.range.first))
            cursor = m.range.last + 1
        }
        if (cursor < line.length) onText(line.substring(cursor))
    }

    private fun hasScheme(url: String): Boolean {
        val colon = url.indexOf(':')
        if (colon <= 1) return false
        return url.substring(0, colon).all { it.isLetterOrDigit() || it == '+' || it == '-' || it == '.' }
    }

    fun linkTarget(inner: String): String = inner.substringBefore('|').substringBefore('#').trim()

    private fun listValues(json: String): List<String> =
        if (json.startsWith("[")) {
            Regex("\"((?:[^\"\\\\]|\\\\.)*)\"").findAll(json).map { it.groupValues[1] }.toList()
        } else {
            json.split(',').map { it.trim() }.filter { it.isNotEmpty() }
        }

    fun properties(text: String): List<NoteProperty> {
        val end = frontMatterEnd(text)
        if (end == 0) return emptyList()
        val body = lines(text.substring(0, end)).drop(1).dropLast(1).map { it.second }
        val out = ArrayList<NoteProperty>()
        var listKey: String? = null
        val listItems = ArrayList<String>()
        fun flush() {
            listKey?.let { key -> out += NoteProperty(key, listItems.joinToString(",", "[", "]") { "\"${jsonEscape(it)}\"" }) }
            listKey = null
            listItems.clear()
        }
        for (line in body) {
            val item = Regex("^\\s+-\\s+(.*)$").find(line) ?: Regex("^-\\s+(.*)$").find(line)
            if (item != null && listKey != null) {
                listItems += unquote(item.groupValues[1].trim())
                continue
            }
            val kv = Regex("^([^:#\\s][^:]*):\\s*(.*)$").find(line) ?: continue
            flush()
            val key = kv.groupValues[1].trim()
            val value = kv.groupValues[2].trim()
            when {
                value.isEmpty() -> listKey = key
                value.startsWith("[") && value.endsWith("]") -> {
                    val items = value.substring(1, value.length - 1).split(',').map { unquote(it.trim()) }.filter { it.isNotEmpty() }
                    out += NoteProperty(key, items.joinToString(",", "[", "]") { "\"${jsonEscape(it)}\"" })
                }
                else -> out += NoteProperty(key, unquote(value))
            }
        }
        flush()
        return out
    }

    private fun unquote(s: String): String =
        if (s.length >= 2 && ((s.startsWith('"') && s.endsWith('"')) || (s.startsWith('\'') && s.endsWith('\'')))) {
            s.substring(1, s.length - 1)
        } else {
            s
        }

    private fun jsonEscape(s: String) = s.replace("\\", "\\\\").replace("\"", "\\\"")

    fun escapeHtml(s: String): String = buildString(s.length) {
        for (c in s) {
            when (c) {
                '&' -> append("&amp;")
                '<' -> append("&lt;")
                '>' -> append("&gt;")
                '"' -> append("&quot;")
                else -> append(c)
            }
        }
    }

    /**
     * A simple HTML rendering of [text]. [resolve] maps a wikilink target to a library path, or
     * null when the note does not exist.
     */
    fun html(text: String, resolve: (String) -> String?): String {
        val out = StringBuilder()
        var openFence: String? = null
        var inList = false
        val para = ArrayList<String>()
        fun flushPara() {
            if (para.isNotEmpty()) {
                out.append("<p>").append(para.joinToString("<br>\n") { inlineHtml(it, resolve) }).append("</p>\n")
                para.clear()
            }
        }
        fun closeList() {
            if (inList) out.append("</ul>\n")
            inList = false
        }
        for ((_, line) in lines(text.substring(frontMatterEnd(text)))) {
            val marker = fenceMarker(line, openFence)
            if (marker != null) {
                flushPara()
                closeList()
                out.append(if (openFence != null) "</code></pre>\n" else "<pre><code>")
                openFence = if (openFence == null) marker else null
                continue
            }
            if (openFence != null) {
                out.append(escapeHtml(line)).append('\n')
                continue
            }
            val h = heading.find(line)
            val li = listItem.find(line)
            when {
                line.isBlank() -> {
                    flushPara()
                    closeList()
                }
                h != null -> {
                    flushPara()
                    closeList()
                    val n = h.groupValues[1].length
                    out.append("<h$n>").append(inlineHtml(line.substring(h.range.last + 1), resolve)).append("</h$n>\n")
                }
                rule.matches(line) -> {
                    flushPara()
                    closeList()
                    out.append("<hr>\n")
                }
                quote.containsMatchIn(line) -> {
                    flushPara()
                    closeList()
                    out.append("<blockquote><p>").append(inlineHtml(line.replaceFirst(quote, ""), resolve)).append("</p></blockquote>\n")
                }
                li != null -> {
                    flushPara()
                    if (!inList) out.append("<ul>\n")
                    inList = true
                    var rest = line.substring(li.range.last + 1)
                    val t = task.find(rest)?.takeIf { it.range.first == 0 }
                    val box = when {
                        t == null -> ""
                        t.groupValues[1] == " " -> "<input type=\"checkbox\" disabled> "
                        else -> "<input type=\"checkbox\" checked disabled> "
                    }
                    if (t != null) rest = rest.substring(t.range.last + 1)
                    out.append("<li>").append(box).append(inlineHtml(rest, resolve)).append("</li>\n")
                }
                else -> para += line
            }
        }
        flushPara()
        closeList()
        if (openFence != null) out.append("</code></pre>\n")
        return out.toString()
    }

    private fun inlineHtml(line: String, resolve: (String) -> String?): String {
        val out = StringBuilder(line.length)
        var cursor = 0
        for (m in inlineCode.findAll(line)) {
            if (m.range.first > cursor) {
                out.append(inlineTextHtml(line.substring(cursor, m.range.first), resolve))
            }
            out.append("<code>").append(escapeHtml(m.groupValues[1])).append("</code>")
            cursor = m.range.last + 1
        }
        if (cursor < line.length) {
            out.append(inlineTextHtml(line.substring(cursor), resolve))
        }
        return out.toString()
    }

    /** Renders non-code inline text, resolving link targets before HTML-escaping labels and text. */
    private fun inlineTextHtml(segment: String, resolve: (String) -> String?): String {
        val out = StringBuilder(segment.length)
        var cursor = 0
        for (m in inlineLinkOrEmbed.findAll(segment)) {
            if (m.range.first > cursor) {
                out.append(stylePlainHtml(segment.substring(cursor, m.range.first)))
            }
            if (m.groupValues[2].isNotEmpty()) {
                val embed = m.groupValues[1] == "!"
                val inner = m.groupValues[2]
                val target = linkTarget(inner)
                val path = resolve(target)
                if (embed) {
                    out.append(if (path != null) "<span class=\"embed\">${escapeHtml(inner)}</span>" else escapeHtml(m.value))
                } else {
                    val label = escapeHtml(inner.substringAfter('|', inner))
                    if (path != null) {
                        out.append("<a href=\"inkstead://open?path=${encode(path)}\">$label</a>")
                    } else {
                        out.append("<a class=\"unresolved\" href=\"inkstead://open?create=${encode(target)}\">$label</a>")
                    }
                }
            } else {
                val label = m.groupValues[3]
                val dest = parseRelativeDestination(m.groupValues[4])
                if (dest == null) {
                    out.append(stylePlainHtml(m.value))
                } else {
                    val path = resolve(dest.path)
                    val safeLabel = escapeHtml(label)
                    if (path != null) {
                        val anchorPart = dest.anchor?.let { "&amp;anchor=${encode(it)}" }.orEmpty()
                        out.append("<a href=\"inkstead://open?path=${encode(path)}$anchorPart\">$safeLabel</a>")
                    } else {
                        out.append("<a class=\"unresolved\" href=\"inkstead://open?create=${encode(dest.path.removeSuffix(".md"))}\">$safeLabel</a>")
                    }
                }
            }
            cursor = m.range.last + 1
        }
        if (cursor < segment.length) {
            out.append(stylePlainHtml(segment.substring(cursor)))
        }
        return out.toString()
    }

    private fun stylePlainHtml(plain: String): String {
        var s = escapeHtml(plain)
        s = s.replace(Regex("\\*\\*([^*]+)\\*\\*")) { "<strong>${it.groupValues[1]}</strong>" }
        s = s.replace(Regex("(?<![*\\p{L}])\\*([^*\\s][^*]*)\\*")) { "<em>${it.groupValues[1]}</em>" }
        s = s.replace(Regex("~~([^~]+)~~")) { "<del>${it.groupValues[1]}</del>" }
        s = s.replace(Regex("==([^=]+)==")) { "<mark>${it.groupValues[1]}</mark>" }
        s = s.replace(tagPattern) { "<a class=\"tag\" href=\"inkstead://tag/${it.groupValues[1]}\">#${it.groupValues[1]}</a>" }
        return s
    }

    private fun encode(s: String): String = java.net.URLEncoder.encode(s, "UTF-8").replace("+", "%20")
}
