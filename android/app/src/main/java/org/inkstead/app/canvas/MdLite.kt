// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

/**
 * The Markdown subset of text boxes and table cells (PAG-15): headings, bold, italic, strike,
 * inline code, links, bullet, numbered and task lists. It turns the stored Markdown into display
 * text with style runs, which the renderer maps to spans. Markers are hidden on the page; the
 * editor shows the raw text.
 */
object MdLite {
    enum class Style { Bold, Italic, Strike, Code, Link, H1, H2, H3, Checked }

    data class Run(val start: Int, val end: Int, val style: Style, val url: String? = null)

    data class Result(val text: String, val runs: List<Run>)

    fun render(md: String): Result {
        val out = StringBuilder()
        val runs = ArrayList<Run>()
        md.split('\n').forEachIndexed { i, raw ->
            if (i > 0) out.append('\n')
            var line = raw
            var heading: Style? = null
            when {
                line.startsWith("### ") -> { heading = Style.H3; line = line.substring(4) }
                line.startsWith("## ") -> { heading = Style.H2; line = line.substring(3) }
                line.startsWith("# ") -> { heading = Style.H1; line = line.substring(2) }
            }
            val indent = line.takeWhile { it == ' ' }.length
            val body = line.substring(indent)
            val pad = "    ".repeat(indent / 2)
            var checked = false
            val prefix: String
            val rest: String
            when {
                body.startsWith("- [ ] ") || body.startsWith("* [ ] ") -> { prefix = "$pad☐ "; rest = body.substring(6) }
                body.startsWith("- [x] ") || body.startsWith("- [X] ") || body.startsWith("* [x] ") -> {
                    prefix = "$pad☑ "; rest = body.substring(6); checked = true
                }
                body.startsWith("- ") || body.startsWith("* ") || body.startsWith("+ ") -> { prefix = "$pad• "; rest = body.substring(2) }
                NUMBERED.matches(body) -> {
                    val n = body.takeWhile { it.isDigit() }
                    prefix = "$pad$n. "; rest = body.substring(n.length + 2)
                }
                else -> { prefix = pad; rest = body }
            }
            val lineStart = out.length
            out.append(prefix)
            inline(rest, out, runs)
            if (heading != null) runs += Run(lineStart, out.length, heading)
            if (checked) runs += Run(lineStart + prefix.length, out.length, Style.Checked)
        }
        return Result(out.toString(), runs)
    }

    private val NUMBERED = Regex("^\\d{1,3}\\. .*")

    private fun inline(s: String, out: StringBuilder, runs: MutableList<Run>) {
        var i = 0
        while (i < s.length) {
            val c = s[i]
            when {
                c == '\\' && i + 1 < s.length -> { out.append(s[i + 1]); i += 2 }
                c == '`' -> {
                    val end = s.indexOf('`', i + 1)
                    if (end < 0) { out.append(c); i++ } else {
                        val start = out.length
                        out.append(s, i + 1, end)
                        runs += Run(start, out.length, Style.Code)
                        i = end + 1
                    }
                }
                s.startsWith("**", i) || s.startsWith("__", i) -> i = wrap(s, i, s.substring(i, i + 2), Style.Bold, out, runs)
                s.startsWith("~~", i) -> i = wrap(s, i, "~~", Style.Strike, out, runs)
                (c == '*' || c == '_') && i + 1 < s.length && s[i + 1] != ' ' -> i = wrap(s, i, c.toString(), Style.Italic, out, runs)
                c == '[' -> {
                    val close = s.indexOf("](", i + 1)
                    val urlEnd = if (close > 0) s.indexOf(')', close + 2) else -1
                    if (close < 0 || urlEnd < 0) { out.append(c); i++ } else {
                        val start = out.length
                        inline(s.substring(i + 1, close), out, runs)
                        runs += Run(start, out.length, Style.Link, s.substring(close + 2, urlEnd))
                        i = urlEnd + 1
                    }
                }
                else -> { out.append(c); i++ }
            }
        }
    }

    private fun wrap(s: String, i: Int, marker: String, style: Style, out: StringBuilder, runs: MutableList<Run>): Int {
        val end = s.indexOf(marker, i + marker.length)
        if (end < 0 || end == i + marker.length) {
            out.append(marker)
            return i + marker.length
        }
        val start = out.length
        inline(s.substring(i + marker.length, end), out, runs)
        runs += Run(start, out.length, style)
        return end + marker.length
    }

    /** The plain text, for search, alt text and accessibility. */
    fun plain(md: String): String = render(md).text
}
