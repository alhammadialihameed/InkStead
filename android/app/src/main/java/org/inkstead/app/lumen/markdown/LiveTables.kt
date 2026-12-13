// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.knowledge.MdRange
import org.inkstead.app.knowledge.MdTable
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.MdSpan
import org.inkstead.app.library.MdSpanKind
import org.inkstead.app.library.TextChange

/**
 * The tables the core found in [text]. The core does the Markdown; between two parses the ranges only move along with
 * the edits. A table whose structure an edit touches is left out until the core has seen it, so no cell is ever drawn
 * or patched on a guess.
 */
internal class NoteTables(
    val text: String,
    val tables: List<MdTable>,
    /**
     * Where each parsed table lies, kept also while an edit inside it waits for the core: the caret after an Undo must
     * not go into a table only because its grid is not parsed yet.
     */
    val bounds: List<IntRange> = tables.map { it.start..it.end },
) {
    fun forText(now: String): NoteTables {
        val change = MarkdownEditing.diff(text, now) ?: return this
        return NoteTables(now, tables.mapNotNull { move(it, change) }, bounds.map { moved(it, change) })
    }

    private fun moved(range: IntRange, change: TextChange): IntRange {
        val delta = change.inserted.length - change.len
        val start = if (change.start + change.len <= range.first) range.first + delta else range.first
        val end = if (change.start <= range.last) range.last + delta else range.last
        return start..maxOf(start, end)
    }

    private fun move(table: MdTable, change: TextChange): MdTable? {
        val until = change.start + change.len
        val delta = change.inserted.length - change.len
        if (until <= table.start) return table.shifted(delta)
        if (change.start > table.end) return table
        // Inside: only a change within one cell that cannot end the cell keeps the grid.
        if (change.inserted.any { it == '|' || it == '\n' || it == '\\' }) return null
        // "Intro" to "Intro 2" reads as a change after the space just as well: look for the place that is in a cell.
        val inCell = generateSequence(change, ::earlier).takeWhile { it.start >= table.start }
            .firstOrNull { c -> table.rows.any { row -> row.cells.any { c.start >= it.start && c.start + c.len <= it.end } } } ?: return null
        return edited(table, inCell)
    }

    /** The same edit one place earlier, where repeated letters make both true. */
    private fun earlier(c: TextChange): TextChange? {
        val before = text.getOrNull(c.start - 1) ?: return null
        return when {
            c.len == 0 && c.inserted.lastOrNull() == before -> TextChange(c.start - 1, 0, before + c.inserted.dropLast(1))
            c.inserted.isEmpty() && text[c.start + c.len - 1] == before -> TextChange(c.start - 1, c.len, "")
            else -> null
        }
    }

    private fun edited(table: MdTable, change: TextChange): MdTable {
        val until = change.start + change.len
        val delta = change.inserted.length - change.len
        return table.copy(
            end = table.end + delta,
            rows = table.rows.map { row ->
                when {
                    row.end < change.start -> row
                    row.start > until -> row.copy(start = row.start + delta, end = row.end + delta, cells = row.cells.map { it.shifted(delta) })
                    else -> row.copy(
                        end = row.end + delta,
                        cells = row.cells.map {
                            when {
                                it.start <= change.start && until <= it.end -> MdRange(it.start, it.end + delta)
                                it.start >= until -> it.shifted(delta)
                                else -> it
                            }
                        },
                    )
                }
            },
        )
    }

    private fun MdRange.shifted(by: Int) = MdRange(start + by, end + by)

    private fun MdTable.shifted(by: Int) = if (by == 0) this else copy(
        start = start + by, end = end + by,
        rows = rows.map { row -> row.copy(start = row.start + by, end = row.end + by, cells = row.cells.map { it.shifted(by) }) },
    )

    companion object {
        val Empty = NoteTables("", emptyList())
    }
}

/**
 * Where the caret goes after Undo or Redo ([cursor] is the core's place for it in [text]). A cell's edit stays in the
 * table: the caret does not go in when it was outside before, which would open the table as text. [tables] are the
 * parsed tables of the editor ([before]'s text or an earlier one), null without the grid; their bounds count also for a
 * table whose grid waits for the core, as after a step that brings back a cell with a pipe. The caret before the step is
 * compared with the tables of the text before it: after a Redo that lengthens a cell, a caret just past the table lies
 * inside the new bounds, and it is not in the table for that.
 */
internal fun selectionAfterStep(before: TextFieldValue, text: String, cursor: Int, tables: NoteTables?): TextRange {
    val at = cursor.coerceIn(0, text.length)
    val change = MarkdownEditing.diff(before.text, text)
    val was = tables?.forText(before.text)
    val old = was?.bounds.orEmpty()
    val now = was?.forText(text)?.bounds.orEmpty()
    val inTable = now.indices.any { i ->
        val was = old.getOrNull(i) ?: now[i]
        at > now[i].first && at <= now[i].last && before.selection.min !in (was.first + 1)..was.last
    }
    if (!inTable) return TextRange(at)
    fun move(p: Int) = (if (change != null && p >= change.start + change.len) p + change.inserted.length - change.len else p)
        .coerceIn(0, text.length)
    return TextRange(move(before.selection.start), move(before.selection.end))
}

/** Follows the edits one by one from the last parse: each step is small, so a table rarely has to wait for the core. */
internal class TableFollower(private val parsed: NoteTables) {
    private var last: NoteTables = parsed

    fun at(now: String): NoteTables {
        last = when {
            last.text == now -> last
            parsed.text == now -> parsed
            else -> last.forText(now)
        }
        return last
    }
}

/**
 * A cell's words as they are typed: the inverse of what the core's cell patch writes (an escaped pipe or backslash, a
 * line break as `&#10;`). [toSource] gives for each place in [value] its place in the source.
 */
internal class CellValue(val value: String, private val toSource: IntArray) {
    fun offsetOf(source: Int): Int = toSource.indexOfFirst { it >= source }.let { if (it < 0) value.length else it }

    companion object {
        /** Null when the source has another escape (`\*`, or TeX in a formula): the patch would change what it means. */
        fun of(source: String): CellValue? {
            val out = StringBuilder()
            val map = ArrayList<Int>()
            var i = 0
            while (i < source.length) {
                map += i
                when {
                    source[i] == '\\' -> {
                        val next = source.getOrNull(i + 1)
                        if (next != '\\' && next != '|') return null
                        out.append(next)
                        i += 2
                    }
                    source.startsWith("&#10;", i) -> { out.append('\n'); i += 5 }
                    source.startsWith("&#92;", i) -> { out.append('\\'); i += 5 }
                    else -> out.append(source[i++])
                }
            }
            map += source.length
            return CellValue(out.toString(), map.toIntArray())
        }
    }
}

/** A cell as it reads: the styled source without the marks the core found in it. [sourceAt] maps a tap back. */
internal class CellDisplay(val text: AnnotatedString, private val toSource: IntArray) {
    fun sourceAt(offset: Int): Int = toSource[offset.coerceIn(0, toSource.lastIndex)]

    companion object {
        fun of(styled: AnnotatedString, spans: List<MdSpan>): CellDisplay {
            val source = styled.text
            val marks = spans.filter { it.kind == MdSpanKind.Syntax }
            val code = spans.filter { it.kind == MdSpanKind.InlineCode || it.kind == MdSpanKind.Math }
            val out = StringBuilder()
            val map = ArrayList<Int>()
            var i = 0
            while (i < source.length) {
                val mark = marks.firstOrNull { i >= it.start && i < it.end }
                if (mark != null) {
                    i = mark.end
                    continue
                }
                val next = source.getOrNull(i + 1)
                val escape = source[i] == '\\' && next != null &&
                    (next == '|' || (next in ESCAPABLE && code.none { i >= it.start && i < it.end }))
                when {
                    escape -> { map += i + 1; out.append(next); i += 2 }
                    source.startsWith("&#10;", i) -> { map += i; out.append('\n'); i += 5 }
                    source.startsWith("&#92;", i) -> { map += i; out.append('\\'); i += 5 }
                    else -> { map += i; out.append(source[i++]) }
                }
            }
            map += source.length
            val places = map.toIntArray()
            // The styles move with their words. Paragraph styles stay behind: a cell is one paragraph.
            fun shown(at: Int) = places.indexOfFirst { it >= at }.let { if (it < 0) out.length else it }
            val styles = styled.spanStyles.mapNotNull { s ->
                val start = shown(s.start)
                val end = shown(s.end)
                if (end > start) AnnotatedString.Range(s.item, start, end) else null
            }
            return CellDisplay(AnnotatedString(out.toString(), styles), places)
        }

        private const val ESCAPABLE = "!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~"
    }
}

/**
 * Editing one cell in place. What is typed stays in the cell until the writer leaves it; then the core's patch goes into
 * the note as one edit, so one Undo takes back one cell. [patch] parses the note, so it runs on [worker], except where
 * the note is needed at once ([flush]: Undo, saving, leaving the note).
 */
internal class LiveTableEditing(
    private val scope: CoroutineScope,
    private val patch: (text: String, start: Int, end: Int, value: String) -> TextChange?,
    private val worker: CoroutineDispatcher = Dispatchers.Default,
) {
    /** A cell with its range in [base], the note's text that range was true for. */
    class Cell(internal var base: String, start: Int, end: Int, internal var original: String, at: Int) {
        internal var start = start
        internal var end = end
        var field by mutableStateOf(TextFieldValue(original, TextRange(at.coerceIn(0, original.length))))
        internal val changed get() = field.text != original

        /** The cell's range in [now], or null when an edit from elsewhere went through it. */
        internal fun rangeIn(now: String): MdRange? = moved(base, now, start, end)
    }

    /** The note's text now, and how an edit gets into it; the open editor sets them. */
    var text: () -> String = { "" }
    var apply: (TextChange) -> Unit = {}

    /** The core would not write this into a table; the cell is open again with the words still in it. */
    var refused: () -> Unit = {}

    var active by mutableStateOf<Cell?>(null)
        private set
    private var pending by mutableStateOf<Cell?>(null)

    /**
     * Opens the cell at [range] with the caret at [sourceOffset] of its source; false when it can only be edited as text.
     * [base] is the text [range] was read from: the grid on screen can be a frame behind a cell's edit that just went
     * into the note, and that range must move with the edit before it is read, or it would open words that are no cell.
     */
    fun open(range: MdRange, sourceOffset: Int = range.end - range.start, base: String? = null): Boolean {
        val now = text()
        val at = if (base == null || base == now) range else moved(base, now, range.start, range.end) ?: return true
        return openAt(now, at, sourceOffset)
    }

    private fun openAt(now: String, range: MdRange, sourceOffset: Int): Boolean {
        if (active?.rangeIn(now) == range) return true
        val words = CellValue.of(now.substring(range.start, range.end))
        leave()
        if (words == null) return false
        active = Cell(now, range.start, range.end, words.value, words.offsetOf(sourceOffset))
        return true
    }

    fun isActive(range: MdRange, now: String): Cell? = active?.takeIf { it.rangeIn(now) == range }

    /** What a cell shows between leaving it and the core's answer, so the old words never flash by. */
    fun waiting(range: MdRange, now: String): String? = pending?.takeIf { it.rangeIn(now) == range }?.field?.text

    /** The field of [cell] lost the focus. */
    fun close(cell: Cell) {
        if (active === cell) leave()
    }

    fun cancel() {
        active = null
    }

    fun leave() {
        val cell = active ?: return
        active = null
        if (!cell.changed) return
        pending?.let(::commit)
        pending = cell
        scope.launch {
            val before = text()
            val range = cell.rangeIn(before)
            val change = range?.let { withContext(worker) { patch(before, it.start, it.end, cell.field.text) } }
            if (pending !== cell) return@launch
            if (text() == before) finish(cell, change) else commit(cell)
        }
    }

    /** Writes what is typed now. With [keep] the cell stays open, as when the app goes to the background. */
    fun flush(keep: Boolean = false) {
        pending?.let(::commit)
        val cell = active ?: return
        if (!keep) active = null
        if (cell.changed) commit(cell)
    }

    private fun commit(cell: Cell) {
        val now = text()
        finish(cell, cell.rangeIn(now)?.let { patch(now, it.start, it.end, cell.field.text) })
    }

    private fun finish(cell: Cell, change: TextChange?) {
        if (pending === cell) pending = null
        if (change == null) {
            if (active == null) active = cell
            refused()
            return
        }
        // The cells know exactly where the edit went; a later diff could only guess between equal letters.
        val open = active
        val openRange = open?.takeIf { it !== cell }?.rangeIn(text())
        apply(change)
        val now = text()
        if (open === cell) {
            // The core trims spaces from a cell's range and gives an emptied cell an added pipe, so only words without
            // them still fill the cell exactly. Otherwise the cell closes: its words are in the note, and a range that
            // matches no cell would refuse the next edit and lose it.
            val words = cell.field.text
            if (words.isEmpty() || words.first() in TRIMMED || words.last() in TRIMMED) {
                active = null
                return
            }
            cell.start = change.start
            cell.end = change.start + change.inserted.length
            cell.original = words
            cell.base = now
        } else if (open != null && openRange != null) {
            val delta = if (openRange.start >= change.start + change.len) change.inserted.length - change.len else 0
            open.start = openRange.start + delta
            open.end = openRange.end + delta
            open.base = now
        }
    }

    private companion object {
        /** What the core trims from the edges of a cell. */
        const val TRIMMED = " \t\u000b\u000c"

        /** The range [start]..[end] of [base] in [now], or null when the edit between them went through it. */
        fun moved(base: String, now: String, start: Int, end: Int): MdRange? {
            val change = MarkdownEditing.diff(base, now) ?: return MdRange(start, end)
            val delta = change.inserted.length - change.len
            return when {
                change.start + change.len <= start && change.start < maxOf(start, 1) -> MdRange(start + delta, end + delta)
                change.start > end || (change.start == end && end > start) -> MdRange(start, end)
                else -> null
            }
        }
    }
}
