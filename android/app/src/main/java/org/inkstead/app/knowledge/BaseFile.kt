// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

/*
 * What the database screens (flow 3, Views A1 to A4) read from and write into a `.base` file: a
 * view's columns (`order`), sort, filters and grouping. The core runs the query and never
 * rewrites the file; these edits change only the lines of the key they are about, so keys
 * Inkstead does not know stay as they were. The same rules as the iPad's BaseFile. Pure code,
 * tested on the JVM.
 */

/** A small YAML value: what the keys of a view hold. */
sealed interface BaseYaml {
    data class Scalar(val value: String) : BaseYaml

    data class Items(val list: List<BaseYaml>) : BaseYaml

    data class Pairs(val pairs: List<Pair<String, BaseYaml>>) : BaseYaml

    val scalar: String? get() = (this as? Scalar)?.value

    /** A list's items; a scalar is a list of one (none when empty). */
    val items: List<BaseYaml>
        get() = when (this) {
            is Items -> list
            is Scalar -> if (value.isEmpty()) emptyList() else listOf(this)
            is Pairs -> listOf(this)
        }

    operator fun get(key: String): BaseYaml? = (this as? Pairs)?.pairs?.firstOrNull { it.first == key }?.second
}

/** A `.base` file's text with the edits the database screens make. */
class BaseFile(text: String) {
    var text: String = text
        private set

    private val lines: List<String> get() = text.split('\n')

    /** A view's lines: [start] until [end], the dash at [indent], its keys at [keyIndent]. */
    data class ViewSpan(val start: Int, val end: Int, val indent: Int, val keyIndent: Int)

    private val viewsLine: Int? get() = lines.indexOfFirst { VIEWS.matches(it) }.takeIf { it >= 0 }

    val viewSpans: List<ViewSpan>
        get() {
            val lines = lines
            val header = viewsLine ?: return emptyList()
            val spans = ArrayList<ViewSpan>()
            var i = header + 1
            while (i < lines.size && isBlank(lines[i])) i++
            if (i >= lines.size || !isItem(lines[i])) return emptyList()
            val itemIndent = indent(lines[i])
            while (i < lines.size) {
                val line = lines[i]
                if (isBlank(line)) {
                    i++
                    continue
                }
                if (indent(line) != itemIndent || !isItem(line)) break
                var end = i + 1
                while (end < lines.size) {
                    val next = lines[end]
                    if (!isBlank(next) && indent(next) <= itemIndent) break
                    end++
                }
                var last = end
                while (last > i + 1 && isBlank(lines[last - 1])) last--
                val afterDash = line.drop(itemIndent + 1)
                val keyIndent = if (afterDash.isBlank() && i + 1 < last) {
                    indent(lines[i + 1])
                } else {
                    itemIndent + 1 + afterDash.takeWhile { it == ' ' }.length
                }
                spans += ViewSpan(i, last, itemIndent, keyIndent)
                i = end
            }
            return spans
        }

    /** The view's name as the core gives it ("View 2" when it has none). */
    fun viewName(index: Int): String = value(index, "name")?.scalar ?: "View ${index + 1}"

    fun viewIndex(name: String): Int? {
        val count = viewSpans.size
        return (0 until count).firstOrNull { viewName(it) == name } ?: if (name.isEmpty() && count > 0) 0 else null
    }

    /** The line where [key] starts in the view and the end of its value. */
    private fun keyRange(view: Int, key: String): Pair<Int, Int>? {
        val spans = viewSpans
        val span = spans.getOrNull(view) ?: return null
        val lines = lines
        val pattern = Regex("^" + Regex.escape(key) + "\\s*:(\\s|$)")
        var i = span.start
        while (i < span.end) {
            val line = lines[i]
            val content = when {
                i == span.start -> line.drop(minOf(line.length, span.keyIndent))
                indent(line) == span.keyIndent -> line.drop(span.keyIndent)
                else -> {
                    i++
                    continue
                }
            }
            if (pattern.containsMatchIn(content)) {
                var end = i + 1
                while (end < span.end) {
                    val next = lines[end]
                    if (!isBlank(next)) {
                        val nextIndent = indent(next)
                        if (nextIndent < span.keyIndent || (nextIndent == span.keyIndent && !isItem(next))) break
                    }
                    end++
                }
                while (end > i + 1 && isBlank(lines[end - 1])) end--
                return i to end
            }
            i++
        }
        return null
    }

    /** The value of [key] in the view. */
    fun value(view: Int, key: String): BaseYaml? {
        val (line, end) = keyRange(view, key) ?: return null
        val lines = lines
        val first = lines[line].drop(viewSpans[view].keyIndent)
        val colon = first.indexOf(':').takeIf { it >= 0 } ?: return null
        val inline = stripComment(first.substring(colon + 1)).trim()
        if (inline.isNotEmpty()) return parseInline(inline)
        val block = lines.subList(line + 1, end).filter { !isBlank(it) }
        if (block.isEmpty()) return BaseYaml.Scalar("")
        val index = intArrayOf(0)
        return parseBlock(block, index, indent(block[0]))
    }

    /** Sets (or with null removes) [key] in the view. */
    fun set(view: Int, key: String, value: BaseYaml?) {
        val lines = lines.toMutableList()
        val spans = viewSpans
        val span = spans.getOrNull(view) ?: return
        val new = value?.let { emit(key, it, span.keyIndent) }?.toMutableList() ?: mutableListOf()
        val range = keyRange(view, key)
        if (range != null) {
            val (line, end) = range
            if (line == span.start) {
                // The key sits on the dash line: keep the dash on what follows.
                val dash = " ".repeat(span.indent) + "-" + " ".repeat(maxOf(1, span.keyIndent - span.indent - 1))
                if (new.isNotEmpty()) {
                    new[0] = dash + new[0].drop(span.keyIndent)
                } else if (end < span.end && indent(lines[end]) == span.keyIndent) {
                    lines[end] = dash + lines[end].drop(span.keyIndent)
                }
                if (new.isEmpty() && end >= span.end) {
                    repeat(span.end - span.start) { lines.removeAt(span.start) }
                } else {
                    replace(lines, line, end, new)
                }
            } else {
                replace(lines, line, end, new)
            }
        } else if (new.isNotEmpty()) {
            lines.addAll(span.end, new)
        }
        text = lines.joinToString("\n")
    }

    private fun replace(lines: MutableList<String>, from: Int, to: Int, with: List<String>) {
        repeat(to - from) { lines.removeAt(from) }
        lines.addAll(from, with)
    }

    // The view's settings

    /** The view's columns. */
    fun order(view: Int): List<String> = value(view, "order")?.items?.mapNotNull { it.scalar } ?: emptyList()

    fun setOrder(view: Int, columns: List<String>) = set(view, "order", BaseYaml.Items(columns.map { BaseYaml.Scalar(it) }))

    /** The view's first sort: the property and whether it runs Z to A. */
    fun sort(view: Int): Pair<String, Boolean>? {
        val first = value(view, "sort")?.items?.firstOrNull() ?: return null
        first.scalar?.let { return it to false }
        val property = first["property"]?.scalar ?: return null
        return property to (first["direction"]?.scalar?.uppercase() == "DESC")
    }

    fun setSort(view: Int, property: String?, descending: Boolean) {
        if (property == null) {
            set(view, "sort", null)
            return
        }
        set(
            view,
            "sort",
            BaseYaml.Items(
                listOf(BaseYaml.Pairs(listOf("property" to BaseYaml.Scalar(property), "direction" to BaseYaml.Scalar(if (descending) "DESC" else "ASC")))),
            ),
        )
    }

    fun groupBy(view: Int): String? {
        val v = value(view, "groupBy") ?: value(view, "group_by") ?: return null
        return v.scalar ?: v["property"]?.scalar
    }

    fun setGroupBy(view: Int, property: String?) {
        set(view, "group_by", null)
        set(view, "groupBy", property?.let { BaseYaml.Scalar(it) })
    }

    /**
     * The view's filters as expressions joined by "and"; null when they use `or`, `not` or
     * nesting, which these screens leave alone.
     */
    fun filterExpressions(view: Int): List<String>? {
        val v = value(view, "filters") ?: return emptyList()
        return when (v) {
            is BaseYaml.Scalar -> if (v.value.isEmpty()) emptyList() else listOf(v.value)
            is BaseYaml.Items -> if (v.list.all { it.scalar != null }) v.list.mapNotNull { it.scalar } else null
            is BaseYaml.Pairs -> {
                if (v.pairs.size != 1 || v.pairs[0].first != "and") return null
                val items = v.pairs[0].second.items
                if (items.all { it.scalar != null }) items.mapNotNull { it.scalar } else null
            }
        }
    }

    fun setFilterExpressions(view: Int, expressions: List<String>) = set(
        view,
        "filters",
        if (expressions.isEmpty()) null else BaseYaml.Pairs(listOf("and" to BaseYaml.Items(expressions.map { BaseYaml.Scalar(it) }))),
    )

    fun copy(): BaseFile = BaseFile(text)

    companion object {
        private val VIEWS = Regex("^views\\s*:\\s*(#.*)?$")

        private fun indent(line: String): Int = line.takeWhile { it == ' ' }.length

        private fun isBlank(line: String): Boolean {
            val t = line.trim()
            return t.isEmpty() || t.startsWith("#")
        }

        private fun isItem(line: String): Boolean {
            val t = line.trim()
            return t == "-" || t.startsWith("- ")
        }

        fun stripComment(text: String): String {
            var quote: Char? = null
            var previous = ' '
            text.forEachIndexed { i, c ->
                if (quote != null) {
                    if (c == quote) quote = null
                } else if (c == '\'' || c == '"') {
                    quote = c
                } else if (c == '#' && previous == ' ') {
                    return text.substring(0, i)
                }
                previous = c
            }
            return text
        }

        fun unquote(raw: String): String {
            val v = raw.trim()
            if (v.length >= 2 && v.startsWith("'") && v.endsWith("'")) return v.substring(1, v.length - 1).replace("''", "'")
            if (v.length >= 2 && v.startsWith("\"") && v.endsWith("\"")) {
                return v.substring(1, v.length - 1).replace("\\\"", "\"").replace("\\\\", "\\")
            }
            return v
        }

        /** Splits a flow list's items at top-level commas. */
        private fun splitFlow(body: String): List<String> {
            val parts = ArrayList<String>()
            val current = StringBuilder()
            var quote: Char? = null
            var depth = 0
            for (c in body) {
                if (quote != null) {
                    if (c == quote) quote = null
                } else if (c == '\'' || c == '"') {
                    quote = c
                } else if (c == '[' || c == '{' || c == '(') {
                    depth++
                } else if (c == ']' || c == '}' || c == ')') {
                    depth--
                } else if (c == ',' && depth == 0) {
                    parts += current.toString()
                    current.clear()
                    continue
                }
                current.append(c)
            }
            if (current.isNotBlank()) parts += current.toString()
            return parts.map { it.trim() }
        }

        fun parseInline(text: String): BaseYaml {
            val v = text.trim()
            if (v.startsWith("[") && v.endsWith("]")) return BaseYaml.Items(splitFlow(v.substring(1, v.length - 1)).map { parseInline(it) })
            if (v.startsWith("{") && v.endsWith("}")) {
                return BaseYaml.Pairs(
                    splitFlow(v.substring(1, v.length - 1)).mapNotNull { part ->
                        val colon = mapColon(part) ?: return@mapNotNull null
                        unquote(part.substring(0, colon)) to parseInline(part.substring(colon + 1))
                    },
                )
            }
            return BaseYaml.Scalar(unquote(v))
        }

        /** The colon that ends a mapping key (outside quotes, followed by a space or the end). */
        private fun mapColon(line: String): Int? {
            var quote: Char? = null
            line.forEachIndexed { i, c ->
                if (quote != null) {
                    if (c == quote) quote = null
                } else if (c == '\'' || c == '"') {
                    quote = c
                } else if (c == ':' && (i + 1 == line.length || line[i + 1] == ' ')) {
                    return i
                }
            }
            return null
        }

        private fun parseBlock(lines: List<String>, index: IntArray, indent: Int): BaseYaml {
            if (index[0] >= lines.size) return BaseYaml.Scalar("")
            if (isItem(lines[index[0]])) {
                val items = ArrayList<BaseYaml>()
                while (index[0] < lines.size && indent(lines[index[0]]) == indent && isItem(lines[index[0]])) {
                    val line = lines[index[0]]
                    val after = line.drop(indent + 1)
                    val rest = after.trim()
                    val restIndent = indent + 1 + after.takeWhile { it == ' ' }.length
                    index[0]++
                    if (rest.isEmpty()) {
                        if (index[0] < lines.size && indent(lines[index[0]]) > indent) {
                            items += parseBlock(lines, index, indent(lines[index[0]]))
                        } else {
                            items += BaseYaml.Scalar("")
                        }
                    } else if (mapColon(stripComment(rest)) != null && !rest.startsWith("'") && !rest.startsWith("\"")) {
                        // A map item: "- property: x" and keys under it.
                        val nested = arrayListOf(" ".repeat(restIndent) + rest)
                        while (index[0] < lines.size && indent(lines[index[0]]) >= restIndent &&
                            !(indent(lines[index[0]]) == indent && isItem(lines[index[0]]))
                        ) {
                            nested += lines[index[0]]
                            index[0]++
                        }
                        items += parseBlock(nested, intArrayOf(0), restIndent)
                    } else {
                        items += parseInline(stripComment(rest))
                    }
                }
                return BaseYaml.Items(items)
            }
            val pairs = ArrayList<Pair<String, BaseYaml>>()
            while (index[0] < lines.size && indent(lines[index[0]]) == indent && !isItem(lines[index[0]])) {
                val line = lines[index[0]].drop(indent)
                index[0]++
                val colon = mapColon(line) ?: continue
                val key = unquote(line.substring(0, colon))
                val inline = stripComment(line.substring(colon + 1)).trim()
                if (inline.isNotEmpty()) {
                    pairs += key to parseInline(inline)
                } else if (index[0] < lines.size &&
                    (indent(lines[index[0]]) > indent || (indent(lines[index[0]]) == indent && isItem(lines[index[0]])))
                ) {
                    pairs += key to parseBlock(lines, index, indent(lines[index[0]]))
                } else {
                    pairs += key to BaseYaml.Scalar("")
                }
            }
            return BaseYaml.Pairs(pairs)
        }

        /** A scalar as YAML: plain when that reads back the same, else in single quotes. */
        fun quoted(value: String): String {
            val plain = Regex("^[A-Za-z0-9_][A-Za-z0-9_. /()-]*$").matches(value) &&
                value.lowercase() !in setOf("true", "false", "null", "yes", "no", "on", "off", "~") &&
                !value.endsWith(" ")
            return if (plain) value else "'" + value.replace("'", "''") + "'"
        }

        fun emit(key: String, value: BaseYaml, indent: Int): List<String> {
            val pad = " ".repeat(indent)
            return when (value) {
                is BaseYaml.Scalar -> listOf(pad + quoted(key) + ": " + quoted(value.value))
                is BaseYaml.Items -> if (value.list.isEmpty()) {
                    listOf(pad + quoted(key) + ": []")
                } else {
                    listOf(pad + quoted(key) + ":") + emitItems(value.list, indent + 2)
                }
                is BaseYaml.Pairs -> listOf(pad + quoted(key) + ":") + value.pairs.flatMap { emit(it.first, it.second, indent + 2) }
            }
        }

        private fun emitItems(items: List<BaseYaml>, indent: Int): List<String> {
            val pad = " ".repeat(indent)
            return items.flatMap { item ->
                when (item) {
                    is BaseYaml.Scalar -> listOf(pad + "- " + quoted(item.value))
                    is BaseYaml.Pairs -> {
                        val out = item.pairs.flatMap { emit(it.first, it.second, indent + 2) }.toMutableList()
                        if (out.isNotEmpty()) out[0] = pad + "- " + out[0].drop(indent + 2)
                        out
                    }
                    is BaseYaml.Items -> listOf("$pad-") + emitItems(item.list, indent + 2)
                }
            }
        }
    }
}

/**
 * A view filter as a chip: "Course is Physics 2", "Status is not Planned", "Tags has lab". The
 * same expressions as the iPad writes.
 */
data class BaseFilterChip(val property: String, val operation: Operation, val value: String) {
    enum class Operation { Equals, NotEquals, Contains }

    val expression: String
        get() {
            val literal = "\"" + value.replace("\\", "\\\\").replace("\"", "\\\"") + "\""
            return when (operation) {
                Operation.Equals -> "$property == $literal"
                Operation.NotEquals -> "$property != $literal"
                Operation.Contains -> "$property.contains($literal)"
            }
        }

    companion object {
        private const val NAME = "([A-Za-z_][A-Za-z0-9_]*(?:\\.[A-Za-z_][A-Za-z0-9_]*)?)"
        private const val STRING = "\"((?:[^\"\\\\]|\\\\.)*)\""

        /** Property names the expression language reads as they are. */
        fun canFilter(property: String): Boolean = Regex("^$NAME$").matches(property)

        private fun unescape(s: String) = s.replace("\\\"", "\"").replace("\\\\", "\\")

        /** The chip for an expression these screens write; null for any other. */
        fun parse(expression: String): BaseFilterChip? {
            val t = expression.trim()
            Regex("^$NAME\\s*(==|!=)\\s*$STRING$").matchEntire(t)?.let { m ->
                return BaseFilterChip(m.groupValues[1], if (m.groupValues[2] == "==") Operation.Equals else Operation.NotEquals, unescape(m.groupValues[3]))
            }
            Regex("^$NAME\\.contains\\(\\s*$STRING\\s*\\)$").matchEntire(t)?.let { m ->
                return BaseFilterChip(m.groupValues[1], Operation.Contains, unescape(m.groupValues[2]))
            }
            Regex("^$NAME\\s*(==|!=)\\s*(-?[0-9]+(?:\\.[0-9]+)?)$").matchEntire(t)?.let { m ->
                return BaseFilterChip(m.groupValues[1], if (m.groupValues[2] == "==") Operation.Equals else Operation.NotEquals, m.groupValues[3])
            }
            return null
        }
    }
}
