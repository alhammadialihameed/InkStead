// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

/**
 * Text box editing (PAG-15). The box holds Markdown source; the field shows it with styling, and
 * each change goes to the core as one splice so the CRDT text merges per character (Q-PAG-5).
 * The formatting bar edits the source the same way the Markdown shortcuts do.
 */
object TextEdits {

    /** One splice: replace [len] characters at [start] with [text]. */
    data class Splice(val start: Int, val len: Int, val text: String)

    /** The smallest splice that turns [old] into [new], or null when they are equal. */
    fun diff(old: String, new: String): Splice? {
        if (old == new) return null
        var start = 0
        val max = minOf(old.length, new.length)
        while (start < max && old[start] == new[start]) start++
        // Do not split a surrogate pair.
        if (start > 0 && Character.isHighSurrogate(old.getOrElse(start - 1) { ' ' })) start--
        var endOld = old.length
        var endNew = new.length
        while (endOld > start && endNew > start && old[endOld - 1] == new[endNew - 1]) {
            endOld--
            endNew--
        }
        if (endOld < old.length && Character.isLowSurrogate(old[endOld])) {
            endOld++
            endNew++
        }
        return Splice(start, endOld - start, new.substring(start, endNew))
    }

    /** The result of an edit: the new text and the new selection. */
    data class Result(val text: String, val selStart: Int, val selEnd: Int)

    /**
     * Wraps the selection in [marker] (`**` bold, `*` italic, `~~` strike, `` ` `` code), or
     * removes it when the selection is already wrapped.
     */
    fun toggleWrap(text: String, selStart: Int, selEnd: Int, marker: String): Result {
        val s = minOf(selStart, selEnd).coerceIn(0, text.length)
        val e = maxOf(selStart, selEnd).coerceIn(0, text.length)
        val m = marker.length
        if (s >= m && e + m <= text.length && text.substring(s - m, s) == marker && text.substring(e, e + m) == marker) {
            return Result(text.substring(0, s - m) + text.substring(s, e) + text.substring(e + m), s - m, e - m)
        }
        return Result(text.substring(0, s) + marker + text.substring(s, e) + marker + text.substring(e), s + m, e + m)
    }

    private val linePrefixes = listOf("### ", "## ", "# ", "- [ ] ", "- [x] ", "- ", "1. ")

    /**
     * Sets the block style of every line in the selection: a heading (`# `), bullet (`- `),
     * numbered item (`1. `) or task (`- [ ] `). Applying the style a line already has removes it.
     */
    fun setLinePrefix(text: String, selStart: Int, selEnd: Int, prefix: String): Result {
        val s = minOf(selStart, selEnd).coerceIn(0, text.length)
        val e = maxOf(selStart, selEnd).coerceIn(0, text.length)
        val lineStart = text.lastIndexOf('\n', s - 1) + 1
        val lineEnd = text.indexOf('\n', e).let { if (it < 0) text.length else it }
        val lines = text.substring(lineStart, lineEnd).split('\n')
        val allHave = lines.all { it.startsWith(prefix) }
        var delta = 0
        var firstDelta = 0
        val out = lines.mapIndexed { i, line ->
            val existing = linePrefixes.firstOrNull { line.startsWith(it) }
            val bare = if (existing != null) line.substring(existing.length) else line
            val next = if (allHave) bare else prefix + bare
            if (i == 0) firstDelta = next.length - line.length
            delta += next.length - line.length
            next
        }.joinToString("\n")
        val result = text.substring(0, lineStart) + out + text.substring(lineEnd)
        return Result(result, (s + firstDelta).coerceIn(lineStart, result.length), (e + delta).coerceIn(0, result.length))
    }

    /** Inserts a link around the selection: `[text](url)`. */
    fun link(text: String, selStart: Int, selEnd: Int, url: String): Result {
        val s = minOf(selStart, selEnd).coerceIn(0, text.length)
        val e = maxOf(selStart, selEnd).coerceIn(0, text.length)
        val label = text.substring(s, e).ifEmpty { url }
        val inserted = "[$label]($url)"
        return Result(text.substring(0, s) + inserted + text.substring(e), s + 1, s + 1 + label.length)
    }

    /**
     * Continues a list on Enter (PAG-15 step 6): after "- item" the new line starts with "- ",
     * after "3. item" with "4. ", after a task with "- [ ] ". An empty item ends the list.
     * Returns null when Enter needs nothing special.
     */
    fun enter(text: String, cursor: Int): Result? {
        val c = cursor.coerceIn(0, text.length)
        val lineStart = text.lastIndexOf('\n', c - 1) + 1
        val line = text.substring(lineStart, c)
        val numbered = Regex("^(\\s*)(\\d+)\\. ").find(line)
        val prefix = when {
            line.startsWith("- [ ] ") || line.startsWith("- [x] ") -> "- [ ] "
            line.startsWith("- ") -> "- "
            numbered != null -> numbered.groupValues[1] + (numbered.groupValues[2].toInt() + 1) + ". "
            else -> return null
        }
        val existing = linePrefixes.firstOrNull { line.startsWith(it) } ?: numbered?.value ?: ""
        if (line.length <= existing.length) {
            // An empty item: end the list instead.
            val result = text.substring(0, lineStart) + text.substring(c)
            return Result(result, lineStart, lineStart)
        }
        val result = text.substring(0, c) + "\n" + prefix + text.substring(c)
        val at = c + 1 + prefix.length
        return Result(result, at, at)
    }

    /** The paragraph direction from its first strong character (PAG-15 RTL rule): true for RTL. */
    fun isRtl(paragraph: String): Boolean? {
        for (ch in paragraph) {
            when (Character.getDirectionality(ch)) {
                Character.DIRECTIONALITY_RIGHT_TO_LEFT, Character.DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC -> return true
                Character.DIRECTIONALITY_LEFT_TO_RIGHT -> return false
            }
        }
        return null
    }
}
