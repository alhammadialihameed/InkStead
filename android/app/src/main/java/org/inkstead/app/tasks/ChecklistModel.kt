// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

/**
 * Keep-style checklist edits on Markdown text (LRN-01). An item is a task line with the lines
 * below it that are indented deeper (its subitems); items move as a whole. Checked items live at
 * the bottom of the list, so the file reads the same in any editor.
 *
 * Lines are counted from 0. Every function returns the new text, or the same text when the line
 * is not an item. The core's `checklistToggle` does the same for files that are not open.
 */
object ChecklistModel {
    private val item = Regex("^([ \\t]*)([-*+])[ \\t]+\\[([ xX])][ \\t]?(.*)$")

    data class Item(
        /** Line of the item itself. */
        val line: Int,
        /** One past its last subitem line. */
        val endLine: Int,
        val depth: Int,
        val checked: Boolean,
        val text: String,
    )

    private fun indentOf(s: String): Int = s.takeWhile { it == ' ' || it == '\t' }.replace("\t", "    ").length

    fun isItem(line: String): Boolean = item.containsMatchIn(line)

    /** Every item, top-level and nested, in file order. */
    fun items(text: String): List<Item> {
        val lines = text.split('\n')
        val out = ArrayList<Item>()
        for ((i, l) in lines.withIndex()) {
            val m = item.find(l.removeSuffix("\r")) ?: continue
            val indent = indentOf(l)
            var end = i + 1
            while (end < lines.size && lines[end].isNotBlank() && indentOf(lines[end]) > indent) end++
            out += Item(i, end, indent / 2, m.groupValues[3] != " ", m.groupValues[4])
        }
        return out
    }

    /** The top-level items of the list that holds [line] (contiguous, no blank line between). */
    private fun topLevel(lines: List<String>, line: Int): List<Item> {
        val all = items(lines.joinToString("\n"))
        val minDepth = all.minOfOrNull { it.depth } ?: return emptyList()
        val tops = all.filter { it.depth == minDepth }
        // Group consecutive top-level items into lists.
        val groups = ArrayList<MutableList<Item>>()
        for (it in tops) {
            val last = groups.lastOrNull()?.lastOrNull()
            if (last != null && last.endLine == it.line) groups.last() += it else groups += mutableListOf(it)
        }
        return groups.firstOrNull { g -> line in g.first().line until g.last().endLine } ?: emptyList()
    }

    private fun setMark(line: String, checked: Boolean): String =
        line.replaceFirst(Regex("\\[[ xX]]"), if (checked) "[x]" else "[ ]")

    /**
     * Checks or unchecks the item on [line]. A top-level item then moves: checked to the bottom
     * of the list, unchecked to the end of the open items (when [moveChecked]). Subitems flip
     * in place.
     */
    fun toggle(text: String, line: Int, moveChecked: Boolean = true): String {
        val lines = text.split('\n').toMutableList()
        if (line !in lines.indices || !isItem(lines[line])) return text
        val checked = item.find(lines[line].removeSuffix("\r"))!!.groupValues[3] != " "
        lines[line] = setMark(lines[line], !checked)
        if (!moveChecked) return lines.joinToString("\n")
        val list = topLevel(lines, line)
        val me = list.firstOrNull { it.line == line } ?: return lines.joinToString("\n")
        val block = lines.subList(me.line, me.endLine).toList()
        val others = list.filter { it.line != me.line }
        val nowChecked = !checked
        // Where it goes, in terms of the other items: after the last one (checked), or after the
        // last open one (unchecked).
        val anchor = if (nowChecked) others.lastOrNull() else others.lastOrNull { !it.checked }
        repeat(block.size) { lines.removeAt(me.line) }
        val insertAt = when {
            anchor == null -> list.first().line
            anchor.line > me.line -> anchor.endLine - block.size
            else -> anchor.endLine
        }
        lines.addAll(insertAt, block)
        return lines.joinToString("\n")
    }

    /** Moves the item on [from] (with its subitems) to before the item on [to], or to the end. */
    fun move(text: String, from: Int, to: Int): String {
        val lines = text.split('\n').toMutableList()
        val all = items(text)
        val me = all.firstOrNull { it.line == from } ?: return text
        if (to in me.line until me.endLine) return text
        val block = lines.subList(me.line, me.endLine).toList()
        repeat(block.size) { lines.removeAt(me.line) }
        val target = if (to > me.line) to - block.size else to
        lines.addAll(target.coerceIn(0, lines.size), block)
        return lines.joinToString("\n")
    }

    /** Indents or outdents the item on [line] by one level, with its subitems. */
    fun indent(text: String, line: Int, outdent: Boolean): String {
        val lines = text.split('\n').toMutableList()
        val me = items(text).firstOrNull { it.line == line } ?: return text
        for (i in me.line until me.endLine) {
            lines[i] = if (outdent) {
                when {
                    lines[i].startsWith("  ") -> lines[i].substring(2)
                    lines[i].startsWith("\t") -> lines[i].substring(1)
                    else -> lines[i]
                }
            } else {
                "  " + lines[i]
            }
        }
        return lines.joinToString("\n")
    }

    fun uncheckAll(text: String): String =
        text.split('\n').joinToString("\n") { if (isItem(it)) setMark(it, false) else it }

    fun deleteChecked(text: String): String {
        val lines = text.split('\n')
        val drop = HashSet<Int>()
        for (it in items(text)) if (it.checked) (it.line until it.endLine).forEach(drop::add)
        return lines.filterIndexed { i, _ -> i !in drop }.joinToString("\n")
    }

    /** Each pasted line becomes an item at the indent of [line]'s item. */
    fun pasteLines(text: String, line: Int, pasted: String): String {
        val lines = text.split('\n').toMutableList()
        val me = items(text).firstOrNull { it.line == line } ?: return text
        val indent = lines[me.line].takeWhile { it == ' ' || it == '\t' }
        val newItems = pasted.split('\n').map { it.trim() }.filter { it.isNotEmpty() }
            .map { "$indent- [ ] " + it.removePrefix("- [ ] ").removePrefix("- ") }
        lines.addAll(me.endLine, newItems)
        return lines.joinToString("\n")
    }

    /**
     * Puts the top-level items of one list in [order] (their current lines); items not named
     * keep their places. Subitems travel with their item.
     */
    fun reorder(text: String, order: List<Int>): String {
        if (order.isEmpty()) return text
        val lines = text.split('\n').toMutableList()
        val list = topLevel(lines, order.first())
        if (list.isEmpty()) return text
        val named = order.filter { l -> list.any { it.line == l } }
        val queue = ArrayDeque(named)
        val out = ArrayList<String>()
        for (it in list) {
            val source = if (it.line in named) {
                val want = queue.removeFirst()
                list.first { i -> i.line == want }
            } else {
                it
            }
            out.addAll(lines.subList(source.line, source.endLine))
        }
        val start = list.first().line
        val end = list.last().endLine
        repeat(end - start) { lines.removeAt(start) }
        lines.addAll(start, out)
        return lines.joinToString("\n")
    }

    /** Sets the text of the item on [line], keeping its indent and box. */
    fun setItemText(text: String, line: Int, value: String): String {
        val lines = text.split('\n').toMutableList()
        val m = lines.getOrNull(line)?.let { item.find(it.removeSuffix("\r")) } ?: return text
        val prefix = lines[line].substring(0, m.groups[4]!!.range.first.coerceAtMost(lines[line].length))
        lines[line] = prefix + value.replace("\n", " ")
        return lines.joinToString("\n")
    }

    /** A new open item below the item on [line] (after its subitems), at the same depth; returns the text and its line. */
    fun insertAfter(text: String, line: Int, value: String = ""): Pair<String, Int> {
        val lines = text.split('\n').toMutableList()
        val me = items(text).firstOrNull { it.line == line }
        if (me == null) {
            val at = if (text.isEmpty() || text.endsWith("\n")) lines.size - 1 else lines.size
            lines.add(at.coerceAtLeast(0), "- [ ] $value")
            return lines.joinToString("\n") to at.coerceAtLeast(0)
        }
        val indent = lines[me.line].takeWhile { it == ' ' || it == '\t' }
        lines.add(me.endLine, "$indent- [ ] $value")
        return lines.joinToString("\n") to me.endLine
    }

    /** Removes the item on [line] with its subitems. */
    fun delete(text: String, line: Int): String {
        val me = items(text).firstOrNull { it.line == line } ?: return text
        val lines = text.split('\n').toMutableList()
        repeat(me.endLine - me.line) { lines.removeAt(me.line) }
        return lines.joinToString("\n")
    }

    /** The line just after the end of the last list, where "Add item" appends. */
    fun lastItemLine(text: String): Int? = items(text).lastOrNull { !it.checked && it.depth == 0 }?.line ?: items(text).lastOrNull()?.line

    /** The plain text for "Copy as text": one item per line, checked ones marked. */
    fun asPlainText(text: String): String =
        items(text).joinToString("\n") { "  ".repeat(it.depth) + (if (it.checked) "✓ " else "☐ ") + it.text }
}
