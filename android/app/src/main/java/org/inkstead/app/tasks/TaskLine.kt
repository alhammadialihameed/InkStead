// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.knowledge.TaskFields

/**
 * Reads and writes the fields of one Markdown task line (LRN-02): Tasks emoji, Dataview fields
 * and the Reminder plugin's `(@2026-10-30 09:00)`. The core owns the task index; this is for the
 * open editor, which changes the line in its own text so that undo and the cursor keep working.
 *
 * Writes Tasks emoji in the plugin's order (priority, recurrence, start, scheduled, due, done)
 * and the reminder last, or Dataview fields when [dataview] is set (Q-LRN-6).
 */
object TaskLine {
    val taskPrefix = Regex("^([ \\t]*(?:[-*+]|\\d+[.)])[ \\t]+)\\[([ xX])][ \\t]?")

    /** Highest to lowest; priority 1 is the first. Some are one UTF-16 unit, some two. */
    private val priorities = listOf("🔺", "⏫", "🔼", "🔽", "⏬")
    private val dateField = Regex("(📅|⏳|🛫|✅|➕)\\uFE0F?[ \\t]*(\\d{4}-\\d{2}-\\d{2})")
    private val priorityField = Regex("(🔺|⏫|🔼|🔽|⏬)\\uFE0F?")
    private val recurrenceField = Regex("🔁\\uFE0F?[ \\t]*([^📅⏳🛫✅➕🔺⏫🔼🔽⏬(\\[]+)")
    private val reminderField = Regex("\\(@(\\d{4}-\\d{2}-\\d{2})(?:[ T](\\d{1,2}:\\d{2}))?(?:[ \\t]+([A-Za-z_]+/[A-Za-z_/+-]+))?\\)")
    private val dataviewField = Regex("\\[(due|scheduled|start|completion|repeat|priority|created)::[ \\t]*([^\\]]*)]")

    data class Parsed(
        /** Everything up to and including `[ ] `. */
        val prefix: String,
        val done: Boolean,
        /** The task text without fields, trimmed. */
        val text: String,
        val fields: TaskFields,
        val doneDate: String? = null,
        val created: String? = null,
    )

    fun isTask(line: String): Boolean = taskPrefix.containsMatchIn(line)

    fun parse(line: String): Parsed? {
        val m = taskPrefix.find(line) ?: return null
        val done = m.groupValues[2] != " "
        var rest = line.substring(m.range.last + 1)
        var due: String? = null
        var scheduled: String? = null
        var start: String? = null
        var doneDate: String? = null
        var created: String? = null
        var recurrence: String? = null
        var reminder: String? = null
        var priority = 0

        reminderField.find(rest)?.let { r ->
            reminder = buildString {
                append(r.groupValues[1])
                append(' ')
                append(r.groupValues[2].ifEmpty { "09:00" }.padStart(5, '0'))
                if (r.groupValues[3].isNotEmpty()) append(' ').append(r.groupValues[3])
            }
            rest = rest.removeRange(r.range)
        }
        for (f in dataviewField.findAll(rest).toList().reversed()) {
            val value = f.groupValues[2].trim()
            when (f.groupValues[1]) {
                "due" -> due = value
                "scheduled" -> scheduled = value
                "start" -> start = value
                "completion" -> doneDate = value
                "created" -> created = value
                "repeat" -> recurrence = value
                "priority" -> priority = priorityOfName(value)
            }
            rest = rest.removeRange(f.range)
        }
        recurrenceField.find(rest)?.let { r ->
            recurrence = r.groupValues[1].trim()
            rest = rest.removeRange(r.range)
        }
        for (f in dateField.findAll(rest).toList().reversed()) {
            val value = f.groupValues[2]
            when (f.groupValues[1]) {
                "📅" -> due = value
                "⏳" -> scheduled = value
                "🛫" -> start = value
                "✅" -> doneDate = value
                "➕" -> created = value
            }
            rest = rest.removeRange(f.range)
        }
        priorityField.find(rest)?.let { p ->
            priority = priorities.indexOf(p.groupValues[1]) + 1
            rest = rest.removeRange(p.range)
        }
        return Parsed(
            prefix = line.substring(0, m.range.last + 1).let { if (it.endsWith(']')) "$it " else it },
            done = done,
            text = rest.replace(Regex("[ \\t]{2,}"), " ").trim(),
            fields = TaskFields(due, scheduled, start, recurrence, reminder, priority),
            doneDate = doneDate,
            created = created,
        )
    }

    private fun priorityOfName(name: String): Int = when (name.lowercase()) {
        "highest" -> 1
        "high" -> 2
        "medium" -> 3
        "low" -> 4
        "lowest" -> 5
        else -> 0
    }

    private val priorityNames = listOf("highest", "high", "medium", "low", "lowest")

    /** The line for [parsed] with [fields] in place of its old ones. */
    fun write(parsed: Parsed, fields: TaskFields, dataview: Boolean = false): String {
        val prefix = parsed.prefix.replace(Regex("\\[[ xX]]"), if (parsed.done) "[x]" else "[ ]")
        val out = StringBuilder(prefix).append(parsed.text)
        fun add(s: String) {
            out.append(' ').append(s)
        }
        if (dataview) {
            if (fields.priority in 1..5) add("[priority:: ${priorityNames[fields.priority - 1]}]")
            fields.recurrence?.let { add("[repeat:: $it]") }
            parsed.created?.let { add("[created:: $it]") }
            fields.start?.let { add("[start:: $it]") }
            fields.scheduled?.let { add("[scheduled:: $it]") }
            fields.due?.let { add("[due:: $it]") }
            parsed.doneDate?.let { add("[completion:: $it]") }
        } else {
            if (fields.priority in 1..5) add(priorities[fields.priority - 1])
            fields.recurrence?.let { add("🔁 $it") }
            parsed.created?.let { add("➕ $it") }
            fields.start?.let { add("🛫 $it") }
            fields.scheduled?.let { add("⏳ $it") }
            fields.due?.let { add("📅 $it") }
            parsed.doneDate?.let { add("✅ $it") }
        }
        fields.reminder?.let { add("(@$it)") }
        return out.toString()
    }

    private enum class Key { Priority, Recurrence, Start, Scheduled, Due, Reminder }

    private val emojiOf = mapOf(Key.Recurrence to "🔁", Key.Start to "🛫", Key.Scheduled to "⏳", Key.Due to "📅")
    private val dataviewKeyOf = mapOf(Key.Priority to "priority", Key.Recurrence to "repeat", Key.Start to "start", Key.Scheduled to "scheduled", Key.Due to "due")

    /** Where one field sits in the text after the box, and whether it is written as Dataview. */
    private class Found(val range: IntRange, val dataview: Boolean)

    private fun find(body: String, key: Key): Found? {
        if (key == Key.Reminder) return reminderField.find(body)?.let { Found(it.range, false) }
        dataviewField.findAll(body).firstOrNull { it.groupValues[1] == dataviewKeyOf[key] }?.let { return Found(it.range, true) }
        return when (key) {
            Key.Priority -> priorityField.find(body)?.let { Found(it.range, false) }
            Key.Recurrence -> recurrenceField.find(body)?.let { m ->
                // The rule runs up to the next field; the spaces before it are not part of it.
                var end = m.range.last
                while (end > m.range.first && body[end] == ' ') end--
                Found(m.range.first..end, false)
            }
            else -> dateField.findAll(body).firstOrNull { it.groupValues[1] == emojiOf[key] }?.let { Found(it.range, false) }
        }
    }

    private fun render(key: Key, value: String, dataview: Boolean): String = when {
        key == Key.Reminder -> "(@$value)"
        dataview -> "[${dataviewKeyOf[key]}:: " + (if (key == Key.Priority) priorityNames[value.toInt() - 1] else value) + "]"
        key == Key.Priority -> priorities[value.toInt() - 1]
        else -> "${emojiOf[key]} $value"
    }

    /**
     * [line] with [fields] set the way the core's `set_task_fields` does it: a field already there
     * is rewritten in place and in its own style, a removed one goes with the space before it, a new
     * one is added at the end (before a block id) in the plugin's order, as Dataview when the line
     * already has Dataview fields or [dataview] is set. This is the line the picker shows before
     * the core writes it.
     */
    fun setFields(line: String, fields: TaskFields, dataview: Boolean = false): String {
        val m = taskPrefix.find(line) ?: return line
        val head = line.substring(0, m.range.last + 1)
        var body = line.substring(m.range.last + 1)
        val lineDataview = dataview || dataviewField.containsMatchIn(body)
        val changes = listOf(
            Key.Priority to fields.priority.takeIf { it in 1..5 }?.toString(),
            Key.Recurrence to fields.recurrence?.trim()?.ifEmpty { null },
            Key.Start to fields.start?.trim()?.ifEmpty { null },
            Key.Scheduled to fields.scheduled?.trim()?.ifEmpty { null },
            Key.Due to fields.due?.trim()?.ifEmpty { null },
            Key.Reminder to fields.reminder?.trim()?.ifEmpty { null },
        )
        val edits = ArrayList<Pair<IntRange, String>>()
        val appended = ArrayList<String>()
        for ((key, value) in changes) {
            val found = find(body, key)
            when {
                found != null && value != null -> {
                    val text = render(key, value, found.dataview)
                    if (body.substring(found.range) != text) edits += found.range to text
                }
                found != null -> {
                    var start = found.range.first
                    while (start > 0 && body[start - 1] == ' ') start--
                    var end = found.range.last
                    if (start == 0) while (end + 1 < body.length && body[end + 1] == ' ') end++
                    edits += (start..end) to ""
                }
                value != null -> appended += render(key, value, lineDataview)
            }
        }
        for ((range, text) in edits.sortedByDescending { it.first.first }) body = body.replaceRange(range, text)
        if (appended.isNotEmpty()) {
            val trimmed = body.trimEnd()
            val block = Regex(" \\^[A-Za-z0-9-]+$").find(trimmed)
            val (front, tail) = if (block != null) trimmed.substring(0, block.range.first) to body.substring(block.range.first) else trimmed to body.substring(trimmed.length)
            val sb = StringBuilder(front)
            for (t in appended) {
                if (sb.isNotEmpty() && !sb.endsWith(" ")) sb.append(' ')
                sb.append(t)
            }
            body = sb.append(tail).toString()
        }
        return head + body
    }

    /**
     * A todo.txt line with [fields] set as the core writes it: `due:`, `t:`, `rec:` and `rem:` at
     * the end, the priority as `(A)` in front.
     */
    fun setTodoFields(line: String, fields: TaskFields): String {
        val t = TodoTxt.parseLine(line, 0)
        val words = t.body.split(' ').filter { w -> !(w.contains(':') && w.substringBefore(':') in setOf("due", "t", "rec", "rem")) }.toMutableList()
        while (words.lastOrNull()?.isEmpty() == true) words.removeAt(words.size - 1)
        fields.due?.trim()?.ifEmpty { null }?.let { words += "due:$it" }
        (fields.start ?: fields.scheduled)?.trim()?.ifEmpty { null }?.let { words += "t:$it" }
        fields.recurrence?.trim()?.ifEmpty { null }?.let { words += "rec:" + it.replace(" ", "") }
        fields.reminder?.trim()?.ifEmpty { null }?.let { r ->
            val parts = r.split(' ').filter { it.isNotEmpty() }
            words += if (parts.size > 1) "rem:${parts[0]}T${parts[1]}" else "rem:${parts[0]}"
        }
        val out = StringBuilder()
        if (t.done) {
            out.append("x ")
            t.completionDate?.let { out.append(it).append(' ') }
        } else if (fields.priority in 1..5) {
            out.append('(').append('A' + fields.priority - 1).append(") ")
        }
        t.creationDate?.let { out.append(it).append(' ') }
        return out.append(words.joinToString(" ")).toString()
    }

    /** Checks or unchecks; checking adds `✅ today`, unchecking removes the done date. */
    fun setDone(line: String, done: Boolean, today: String, dataview: Boolean = false): String {
        val p = parse(line) ?: return line
        return write(p.copy(done = done, doneDate = if (done) today else null), p.fields, dataview)
    }
}
