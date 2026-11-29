// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.knowledge.NaturalDate
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.TextEdit
import java.util.Locale

/** The line that holds [offset]: its start and its text. */
fun currentLine(text: String, offset: Int): Pair<Int, String> {
    val at = offset.coerceIn(0, text.length)
    val start = MarkdownEditing.lineStart(text, at)
    return start to text.substring(start, MarkdownEditing.lineEnd(text, start))
}

/** [edit] with the line at [lineStart] replaced by [line]; the cursor goes to the end of it. */
fun replaceLine(edit: TextEdit, lineStart: Int, line: String): TextEdit {
    val end = MarkdownEditing.lineEnd(edit.text, lineStart)
    val text = edit.text.substring(0, lineStart) + line + edit.text.substring(end)
    return TextEdit(text, lineStart + line.length)
}

/**
 * A date written in words in a task's text ("call Sam tomorrow 9:00"), offsets within the line;
 * null when there is none or the core cannot read the language (LRN-02).
 */
fun naturalDateIn(lineStart: Int, line: String, lang: String = Locale.getDefault().language, nowMs: Long = System.currentTimeMillis()): NaturalDate? {
    val parsed = TaskLine.parse(line) ?: return null
    val textStart = line.indexOf(parsed.text).takeIf { it >= 0 && parsed.text.isNotEmpty() } ?: return null
    val found = runCatching { KnowledgeBridge.core.parseNaturalDate(parsed.text, lang, nowMs) }.getOrNull() ?: return null
    if (found.end <= found.start) return null
    return found.copy(start = found.start + textStart, end = found.end + textStart)
}

/**
 * Turns the words of [date] into task fields: the phrase leaves the text and becomes a due
 * date, a reminder when it had a time, and a recurrence when it repeats. With [plain] (Write dates
 * as: Plain date, flow 8) the phrase becomes the date itself, as plain text where it was typed.
 */
fun applyNaturalDate(edit: TextEdit, date: NaturalDate, dataview: Boolean, plain: Boolean = false): TextEdit {
    val (lineStart, line) = currentLine(edit.text, edit.selStart)
    if (date.end > line.length) return edit
    if (plain) {
        val written = date.date + (date.time?.let { " $it" } ?: "")
        return replaceLine(edit, lineStart, line.substring(0, date.start) + written + line.substring(date.end))
    }
    val without = (line.substring(0, date.start).trimEnd() + " " + line.substring(date.end).trimStart()).trimEnd()
    val parsed = TaskLine.parse(without) ?: return edit
    val fields = parsed.fields.copy(
        due = date.date,
        reminder = date.time?.let { "${date.date} $it" } ?: parsed.fields.reminder,
        recurrence = date.recurrence ?: parsed.fields.recurrence,
    )
    return replaceLine(edit, lineStart, TaskLine.write(parsed, fields, dataview))
}
