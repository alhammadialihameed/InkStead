// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.library.StubMarkdown

/**
 * The block scanner of the stub: fences, `$$` math, callouts and Pandoc fenced divs, as
 * `markdown_blocks` finds them in the core. Line based and forgiving; the core's comrak-based
 * parser is the reference.
 */
object StubBlocks {
    private val fenceOpen = Regex("^[ \\t]{0,3}(`{3,}|~{3,})[ \\t]*([^`\\s]*)")
    private val callout = Regex("^((?:[ \\t]*>[ \\t]?)+)\\[!([^\\]|]+)(?:\\|([^\\]]*))?]([+-]?)[ \\t]*(.*)$")
    private val divLine = Regex("^(:{3,})[ \\t]*(.*?)[ \\t]*$")
    private val widthAttr = Regex("width\\s*=\\s*\"?([0-9.]+)\\s*(%?)\"?")

    private class Line(val start: Int, val text: String) {
        val end get() = start + text.length
    }

    private fun lines(text: String): List<Line> {
        val out = ArrayList<Line>()
        var start = 0
        while (true) {
            val nl = text.indexOf('\n', start)
            if (nl < 0) {
                out += Line(start, text.substring(start).removeSuffix("\r"))
                return out
            }
            out += Line(start, text.substring(start, nl).removeSuffix("\r"))
            start = nl + 1
        }
    }

    private fun quoteLevel(line: String): Int {
        var level = 0
        var i = 0
        while (i < line.length) {
            when (line[i]) {
                ' ', '\t' -> i++
                '>' -> {
                    level++
                    i++
                }
                else -> return level
            }
        }
        return level
    }

    fun blocks(text: String): List<MdBlock> {
        val ls = lines(text)
        val fm = StubMarkdown.frontMatterEnd(text)
        val out = ArrayList<MdBlock>()
        // Lines inside code fences and math blocks: no callouts or divs there.
        val code = BooleanArray(ls.size)

        var i = 0
        while (i < ls.size) {
            val line = ls[i]
            if (line.end <= fm) {
                i++
                continue
            }
            val fence = fenceOpen.find(line.text)
            if (fence != null) {
                val marker = fence.groupValues[1]
                val info = fence.groupValues[2].lowercase()
                var j = i + 1
                while (j < ls.size) {
                    val t = ls[j].text.trim()
                    if (t.startsWith(marker[0].toString().repeat(marker.length)) && t.trimEnd(marker[0]).isEmpty()) break
                    j++
                }
                val closed = j < ls.size
                val last = if (closed) j else ls.size - 1
                for (k in i..last) code[k] = true
                val contentStart = if (i + 1 < ls.size) ls[i + 1].start else line.end
                val contentEnd = if (closed) maxOf(contentStart, ls[j].start - 1) else text.length
                val kind = when (info) {
                    "math" -> MdBlockKind.Math
                    "mermaid" -> MdBlockKind.Mermaid
                    "base" -> MdBlockKind.Base
                    "dataview", "dataviewjs" -> MdBlockKind.Dataview
                    else -> MdBlockKind.Code
                }
                out += MdBlock(line.start, if (closed) ls[j].end else text.length, contentStart, contentEnd, kind, info)
                i = last + 1
                continue
            }
            val trimmed = line.text.trim()
            if (trimmed.startsWith("$$") && quoteLevel(line.text) == 0) {
                if (trimmed.length > 4 && trimmed.endsWith("$$")) {
                    val open = line.start + line.text.indexOf("$$")
                    out += MdBlock(line.start, line.end, open + 2, line.start + line.text.lastIndexOf("$$"), MdBlockKind.Math, "math")
                    code[i] = true
                    i++
                    continue
                }
                var j = i + 1
                while (j < ls.size && !ls[j].text.trimEnd().endsWith("$$")) j++
                if (j < ls.size) {
                    for (k in i..j) code[k] = true
                    val closeAt = ls[j].start + ls[j].text.lastIndexOf("$$")
                    val contentStart = line.start + line.text.indexOf("$$") + 2
                    out += MdBlock(line.start, ls[j].end, contentStart, closeAt, MdBlockKind.Math, "math")
                    i = j + 1
                    continue
                }
            }
            i++
        }

        // Callouts, nested ones too.
        for ((index, line) in ls.withIndex()) {
            if (code[index] || line.end <= fm) continue
            val m = callout.find(line.text) ?: continue
            val level = quoteLevel(m.groupValues[1])
            var j = index + 1
            while (j < ls.size && !code[j] && quoteLevel(ls[j].text) >= level && ls[j].text.isNotBlank()) j++
            val lastLine = ls[j - 1]
            val type = m.groupValues[2].trim()
            val meta = m.groupValues[3].trim()
            val fold = when (m.groupValues[4]) {
                "+" -> 1
                "-" -> -1
                else -> 0
            }
            val title = m.groupValues[5].trim()
            val contentStart = if (index + 1 < j) ls[index + 1].start else line.end
            out += MdBlock(
                start = line.start,
                end = lastLine.end,
                contentStart = contentStart,
                contentEnd = lastLine.end,
                kind = MdBlockKind.Callout,
                info = type.lowercase(),
                title = title,
                fold = fold,
                color = meta.ifEmpty { null },
                depth = level,
            )
        }

        // Fenced divs, with columns.
        class Open(val line: Int, val colons: Int, val cls: String, val width: Float, val depth: Int) {
            val columns = ArrayList<MdColumn>()
        }
        val stack = ArrayList<Open>()
        for ((index, line) in ls.withIndex()) {
            if (code[index] || line.end <= fm) continue
            val m = divLine.find(line.text) ?: continue
            val colons = m.groupValues[1].length
            val attrs = m.groupValues[2]
            if (attrs.isEmpty()) {
                val open = stack.removeLastOrNull() ?: continue
                val first = ls[open.line]
                val contentStart = if (open.line + 1 < ls.size) ls[open.line + 1].start else first.end
                val contentEnd = maxOf(contentStart, line.start - 1)
                when {
                    open.cls == "column" && stack.lastOrNull()?.cls == "columns" ->
                        stack.last().columns += MdColumn(contentStart, contentEnd, open.width)
                    open.cls == "columns" ->
                        out += MdBlock(first.start, line.end, contentStart, contentEnd, MdBlockKind.Columns, "columns", depth = open.depth, columns = open.columns)
                    open.cls == "column" -> Unit
                    else ->
                        out += MdBlock(first.start, line.end, contentStart, contentEnd, MdBlockKind.Div, open.cls, depth = open.depth)
                }
                continue
            }
            val cls = className(attrs) ?: continue
            val width = widthAttr.find(attrs)?.let { w ->
                val v = w.groupValues[1].toFloatOrNull() ?: 0f
                if (w.groupValues[2] == "%" || v > 1f) v / 100f else v
            } ?: 0f
            stack += Open(index, colons, cls, width, stack.size + 1)
        }
        // A div that never closes runs to the end of the note (MD-17).
        while (stack.isNotEmpty()) {
            val open = stack.removeAt(stack.size - 1)
            val first = ls[open.line]
            val contentStart = if (open.line + 1 < ls.size) ls[open.line + 1].start else first.end
            when (open.cls) {
                "column" -> stack.lastOrNull()?.takeIf { it.cls == "columns" }?.columns?.add(MdColumn(contentStart, text.length, open.width))
                "columns" -> out += MdBlock(first.start, text.length, contentStart, text.length, MdBlockKind.Columns, "columns", depth = open.depth, columns = open.columns)
                else -> out += MdBlock(first.start, text.length, contentStart, text.length, MdBlockKind.Div, open.cls, depth = open.depth)
            }
        }
        return out.sortedWith(compareBy<MdBlock> { it.start }.thenByDescending { it.end })
    }

    /** "columns" from `{.columns}`, `{.column width="40%"}` or the short form `columns`. */
    private fun className(attrs: String): String? {
        if (attrs.startsWith("{")) {
            return Regex("\\.([\\w-]+)").find(attrs)?.groupValues?.get(1)
        }
        return attrs.split(' ', '\t').firstOrNull()?.takeIf { it.isNotEmpty() && it.all { c -> c.isLetterOrDigit() || c == '-' || c == '_' } }
    }
}
