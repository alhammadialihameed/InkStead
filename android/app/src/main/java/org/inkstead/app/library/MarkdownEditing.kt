// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/** Text with a selection, as the editor holds it. Offsets are UTF-16 units. */
data class TextEdit(val text: String, val selStart: Int, val selEnd: Int = selStart) {
    val selMin: Int get() = minOf(selStart, selEnd)
    val selMax: Int get() = maxOf(selStart, selEnd)
    val selected: String get() = text.substring(selMin, selMax)
}

/** One replacement that turns an old text into a new one: [len] units at [start] become [inserted]. */
data class TextChange(val start: Int, val len: Int, val inserted: String)

/**
 * The editing helpers of the Markdown editor: the formatting bar, list continuation on Enter and
 * wikilink completion. They only touch Markdown characters, never parse the document; styling
 * comes from the core's spans.
 */
object MarkdownEditing {

    /** The smallest change from [old] to [new], or null when they are equal. */
    fun diff(old: String, new: String): TextChange? {
        if (old == new) return null
        var prefix = 0
        val max = minOf(old.length, new.length)
        while (prefix < max && old[prefix] == new[prefix]) prefix++
        // Never split a surrogate pair: the core counts UTF-16 units but edits whole characters.
        if (prefix > 0 && Character.isHighSurrogate(old[prefix - 1])) prefix--
        var suffix = 0
        while (suffix < max - prefix && old[old.length - 1 - suffix] == new[new.length - 1 - suffix]) suffix++
        if (suffix > 0 && Character.isLowSurrogate(old[old.length - suffix])) suffix--
        return TextChange(prefix, old.length - prefix - suffix, new.substring(prefix, new.length - suffix))
    }

    fun lineStart(text: String, offset: Int): Int =
        if (offset <= 0) 0 else text.lastIndexOf('\n', offset - 1) + 1

    fun lineEnd(text: String, offset: Int): Int = text.indexOf('\n', offset).let { if (it < 0) text.length else it }

    /** The zero-based line number of [offset]. */
    fun lineOf(text: String, offset: Int): Int {
        var n = 0
        for (i in 0 until offset.coerceAtMost(text.length)) if (text[i] == '\n') n++
        return n
    }

    /** The offset where zero-based [line] starts, or the end of the text. */
    fun offsetOfLine(text: String, line: Int): Int {
        var n = 0
        if (line <= 0) return 0
        for (i in text.indices) {
            if (text[i] == '\n') {
                n++
                if (n == line) return i + 1
            }
        }
        return text.length
    }

    /** Wraps the selection in [open] and [close], or removes them when they are already there. */
    fun wrap(e: TextEdit, open: String, close: String = open): TextEdit {
        val s = e.selMin
        val t = e.selMax
        val text = e.text
        val before = text.substring(0, s)
        val after = text.substring(t)
        if (before.endsWith(open) && after.startsWith(close)) {
            val nt = before.dropLast(open.length) + e.selected + after.drop(close.length)
            return TextEdit(nt, s - open.length, t - open.length)
        }
        val sel = e.selected
        if (sel.length >= open.length + close.length && sel.startsWith(open) && sel.endsWith(close)) {
            val inner = sel.substring(open.length, sel.length - close.length)
            return TextEdit(before + inner + after, s, s + inner.length)
        }
        return TextEdit(before + open + sel + close + after, s + open.length, t + open.length)
    }

    private val listPrefix = Regex("^([ \\t]*)([-*+] \\[[ xX]] |[-*+] |(\\d+)([.)]) |> ?)")

    /** The lines that the selection touches, as start offsets. */
    private fun selectedLineStarts(e: TextEdit): List<Int> {
        val starts = ArrayList<Int>()
        var at = lineStart(e.text, e.selMin)
        while (true) {
            starts += at
            val end = lineEnd(e.text, at)
            if (end >= e.selMax || end >= e.text.length) break
            at = end + 1
        }
        return starts
    }

    /**
     * Toggles a line prefix ("- ", "- [ ] ", "1. ", "> ") on every selected line. A different
     * list prefix is replaced; the same one is removed.
     */
    fun toggleLinePrefix(e: TextEdit, prefix: String): TextEdit {
        var text = e.text
        var selStart = e.selStart
        var selEnd = e.selEnd
        val starts = selectedLineStarts(e)
        val allHave = starts.all { at ->
            val line = text.substring(at, lineEnd(text, at))
            val m = listPrefix.find(line)
            m != null && samePrefix(m.groupValues[2], prefix)
        }
        var number = 1
        // Offsets shift as lines change, so each start is moved by the change so far.
        var delta = 0
        for (original in starts) {
            val at = original + delta
            val line = text.substring(at, lineEnd(text, at))
            val m = listPrefix.find(line)
            val indent = m?.groupValues?.get(1) ?: line.takeWhile { it == ' ' || it == '\t' }
            val oldLen = (m?.value?.length ?: indent.length)
            val newPrefix = if (allHave) indent else indent + numbered(prefix, number++)
            text = text.substring(0, at) + newPrefix + text.substring(at + oldLen)
            val shift = newPrefix.length - oldLen
            if (selStart >= at) selStart = (selStart + shift).coerceAtLeast(at)
            if (selEnd >= at) selEnd = (selEnd + shift).coerceAtLeast(at)
            delta += shift
        }
        return TextEdit(text, selStart, selEnd)
    }

    private fun samePrefix(found: String, wanted: String): Boolean {
        val f = found.trimEnd()
        val w = wanted.trimEnd()
        return when {
            w.matches(Regex("\\d+[.)]")) -> f.matches(Regex("\\d+[.)]"))
            w.startsWith("- [") -> f.matches(Regex("[-*+] \\[[ xX]]"))
            w == ">" -> f == ">"
            else -> f == w
        }
    }

    private fun numbered(prefix: String, n: Int): String =
        if (prefix.trimEnd().matches(Regex("\\d+[.)]"))) "$n${prefix.trimEnd().last()} " else prefix

    /** No heading, then #, ## and ### on the line with the cursor, and back to none. */
    fun cycleHeading(e: TextEdit): TextEdit {
        val at = lineStart(e.text, e.selMin)
        val line = e.text.substring(at, lineEnd(e.text, at))
        val m = Regex("^(#{1,6}) ").find(line)
        val level = m?.groupValues?.get(1)?.length ?: 0
        val newPrefix = if (level >= 3) "" else "#".repeat(level + 1) + " "
        val oldLen = m?.value?.length ?: 0
        val text = e.text.substring(0, at) + newPrefix + e.text.substring(at + oldLen)
        val shift = newPrefix.length - oldLen
        return TextEdit(text, (e.selStart + shift).coerceAtLeast(at), (e.selEnd + shift).coerceAtLeast(at))
    }

    /** The line with the cursor as a heading of [level] (1 to 6), or as body text for 0 (the Heading level menu). */
    fun setHeading(e: TextEdit, level: Int): TextEdit {
        val at = lineStart(e.text, e.selMin)
        val line = e.text.substring(at, lineEnd(e.text, at))
        val m = Regex("^(#{1,6}) ").find(line)
        val newPrefix = if (level <= 0) "" else "#".repeat(level.coerceAtMost(6)) + " "
        val oldLen = m?.value?.length ?: 0
        val text = e.text.substring(0, at) + newPrefix + e.text.substring(at + oldLen)
        val shift = newPrefix.length - oldLen
        return TextEdit(text, (e.selStart + shift).coerceAtLeast(at), (e.selEnd + shift).coerceAtLeast(at))
    }

    /** `[selection](url)` with the cursor where the URL goes. */
    fun insertLink(e: TextEdit): TextEdit {
        val before = e.text.substring(0, e.selMin)
        val after = e.text.substring(e.selMax)
        val label = e.selected
        val inserted = "[$label]()"
        val cursor = before.length + label.length + 3
        return TextEdit(before + inserted + after, cursor)
    }

    /** `[[selection]]`, or `[[]]` with the cursor inside, which opens the note picker. */
    fun insertWikilink(e: TextEdit): TextEdit {
        val before = e.text.substring(0, e.selMin)
        val after = e.text.substring(e.selMax)
        val label = e.selected
        val cursor = before.length + 2 + label.length
        return TextEdit("$before[[$label]]$after", cursor)
    }

    /**
     * After Enter in a list item: continues the list with the same marker (the next number,
     * an open task box), or ends the list when the item was empty. [after] is the text with the
     * new line already in it and the cursor after it. Returns null when nothing changes.
     */
    fun continueList(after: TextEdit): TextEdit? {
        val cursor = after.selStart
        if (cursor == 0 || after.selStart != after.selEnd || after.text[cursor - 1] != '\n') return null
        val prevStart = lineStart(after.text, cursor - 1)
        val prev = after.text.substring(prevStart, cursor - 1)
        val m = listPrefix.find(prev) ?: return null
        val rest = prev.substring(m.value.length)
        if (rest.isBlank()) {
            // Enter on an empty item ends the list: drop the marker and the new line.
            val text = after.text.substring(0, prevStart) + after.text.substring(cursor)
            return TextEdit(text, prevStart)
        }
        val indent = m.groupValues[1]
        val marker = m.groupValues[2]
        val next = when {
            m.groups[3] != null -> "${m.groupValues[3].toLong() + 1}${m.groupValues[4]} "
            marker.contains('[') -> marker.substring(0, marker.indexOf('[')) + "[ ] "
            else -> marker
        }
        val insert = indent + next
        val text = after.text.substring(0, cursor) + insert + after.text.substring(cursor)
        return TextEdit(text, cursor + insert.length)
    }

    /** Indents (Tab) or outdents (Shift+Tab) the selected lines by two spaces. */
    fun indent(e: TextEdit, outdent: Boolean): TextEdit {
        var text = e.text
        var selStart = e.selStart
        var selEnd = e.selEnd
        var delta = 0
        for (original in selectedLineStarts(e)) {
            val at = original + delta
            val shift = if (outdent) {
                val n = when {
                    text.startsWith("  ", at) -> 2
                    text.startsWith("\t", at) || text.startsWith(" ", at) -> 1
                    else -> 0
                }
                text = text.substring(0, at) + text.substring(at + n)
                -n
            } else {
                text = text.substring(0, at) + "  " + text.substring(at)
                2
            }
            if (selStart > at) selStart = (selStart + shift).coerceAtLeast(at)
            if (selEnd > at) selEnd = (selEnd + shift).coerceAtLeast(at)
            delta += shift
        }
        return TextEdit(text, selStart, selEnd)
    }

    /**
     * When the cursor sits right after an open `[[` (with no `]]` in between on the same line),
     * the range of what was typed since, for the note picker. Null otherwise.
     */
    fun wikilinkQuery(text: String, cursor: Int): IntRange? {
        if (cursor < 2 || cursor > text.length) return null
        val start = lineStart(text, cursor)
        val line = text.substring(start, cursor)
        val open = line.lastIndexOf("[[")
        if (open < 0) return null
        val typed = line.substring(open + 2)
        if (typed.contains("]]") || typed.contains('[') || typed.contains('|') || typed.length > 80) return null
        return (start + open + 2) until cursor
    }

    /** Replaces the typed query with [target] and closes the link, keeping a `]]` already there. */
    fun completeWikilink(e: TextEdit, query: IntRange, target: String): TextEdit {
        val before = e.text.substring(0, query.first)
        var after = e.text.substring(query.last + 1)
        if (after.startsWith("]]")) after = after.substring(2)
        val text = "$before$target]]$after"
        return TextEdit(text, before.length + target.length + 2)
    }

    /** The wikilink or embed around [offset] as its target ("Note" from "[[Note#Part|alias]]"). */
    fun wikilinkAt(text: String, offset: Int): String? {
        val start = lineStart(text, offset)
        val end = lineEnd(text, offset)
        val line = text.substring(start, end)
        for (m in Regex("!?\\[\\[([^\\[\\]\\n]+)]]").findAll(line)) {
            if (offset - start in m.range.first..m.range.last + 1) {
                // A time link to a recording keeps its `#t=` moment (AUD-02); the target alone
                // would open the audio file instead of playing from there.
                val inner = m.groupValues[1].substringBefore('|')
                if (TIME_FRAGMENT.containsMatchIn(inner)) return inner.trim()
                return StubMarkdown.linkTarget(m.groupValues[1]).ifEmpty { null }
            }
        }
        return null
    }

    /** The text of the headings in [text] from [spans], with their level and offset, for the outline. */
    fun outline(text: String, spans: List<MdSpan>): List<Heading> = spans
        .filter { it.kind == MdSpanKind.Heading && it.end <= text.length && it.start < it.end }
        .map { s ->
            val raw = text.substring(s.start, s.end)
            Heading(raw.trimStart('#').trim().ifEmpty { raw.trim() }, s.level.coerceIn(1, 6), s.start)
        }

    data class Heading(val text: String, val level: Int, val offset: Int)

    private val TIME_FRAGMENT = Regex("\\.(m4a|aac)#t=", RegexOption.IGNORE_CASE)
}
