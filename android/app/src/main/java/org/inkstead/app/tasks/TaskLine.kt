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

    /** Checks or unchecks; checking adds `✅ today`, unchecking removes the done date. */
    fun setDone(line: String, done: Boolean, today: String, dataview: Boolean = false): String {
        val p = parse(line) ?: return line
        return write(p.copy(done = done, doneDate = if (done) today else null), p.fields, dataview)
    }
}
