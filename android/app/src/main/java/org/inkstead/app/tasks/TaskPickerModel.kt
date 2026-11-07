// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.knowledge.TaskFields
import java.time.LocalDate
import java.time.LocalTime

/**
 * What the date and reminder picker (flow 9, Reminder A1) holds while it is open, and the task
 * fields it writes on Done: the date, the reminder time, the repeat and the priority, in the forms
 * the app already reads back (Tasks emoji or Dataview in notes, `due:`/`rem:`/`rec:` in todo.txt).
 */
data class TaskPickerModel(
    val kind: Kind,
    val due: LocalDate?,
    val time: LocalTime?,
    /** The day the reminder rings when it is not the task's date; null for the task's date. */
    val remindDay: LocalDate?,
    /** True when the time is not one of the presets, so its stepper shows ("Other"). */
    val other: Boolean,
    val repeat: String?,
    val priority: Int,
) {
    /** Where the task is written: a note, todo.txt, or a notebook page (with its checkbox). */
    enum class Kind { Markdown, Todo, Notebook }

    enum class Repeat { Never, Daily, Weekly, Monthly, Custom }

    enum class Unit { Day, Week, Month, Year }

    val repeatChoice: Repeat
        get() = when (repeat) {
            null -> Repeat.Never
            rule(1, Unit.Day) -> Repeat.Daily
            rule(1, Unit.Week) -> Repeat.Weekly
            rule(1, Unit.Month) -> Repeat.Monthly
            else -> Repeat.Custom
        }

    /** The repeat as "every N units" when it is one, for Custom's stepper. */
    val custom: Pair<Int, Unit>? get() = repeat?.let { parseRule(kind, it) }

    fun rule(n: Int, unit: Unit): String = rule(kind, n, unit)

    fun pickDay(day: LocalDate): TaskPickerModel = copy(due = day, remindDay = null)

    /** A preset time, or null for no reminder. A reminder needs a day: today when there is none. */
    fun pickTime(t: LocalTime?, today: LocalDate): TaskPickerModel =
        if (t == null) copy(time = null, remindDay = null, other = false) else copy(time = t, other = false, due = due ?: today)

    /** "Other": the stepper, from the time set or [fallback]. */
    fun pickOther(fallback: LocalTime, today: LocalDate): TaskPickerModel = copy(other = true, time = time ?: fallback, due = due ?: today)

    fun step(minutes: Int): TaskPickerModel = copy(time = TaskDates.step(time ?: LocalTime.of(16, 0), minutes))

    /** A repeat needs a date to count from: today when there is none, as Main does. */
    fun pickRepeat(choice: Repeat, today: LocalDate): TaskPickerModel {
        val value = when (choice) {
            Repeat.Never -> null
            Repeat.Daily -> rule(1, Unit.Day)
            Repeat.Weekly -> rule(1, Unit.Week)
            Repeat.Monthly -> rule(1, Unit.Month)
            Repeat.Custom -> if (repeatChoice == Repeat.Custom) repeat else rule(2, Unit.Week)
        }
        return copy(repeat = value, due = if (value != null) due ?: today else due)
    }

    fun setCustom(n: Int, unit: Unit): TaskPickerModel = copy(repeat = rule(n.coerceIn(1, 99), unit))

    /** Clear (Main): no date, reminder or repeat; the priority stays. */
    fun clear(): TaskPickerModel = copy(due = null, time = null, remindDay = null, other = false, repeat = null)

    /** The fields written on Done; [initial]'s scheduled and start dates stay. */
    fun fields(initial: TaskFields): TaskFields {
        val day = remindDay ?: due
        return initial.copy(
            due = due?.toString(),
            reminder = if (time != null && day != null) TaskDates.reminder(day, time) else null,
            recurrence = repeat,
            priority = priority,
        )
    }

    companion object {
        /** Opens the picker on a task's fields. */
        fun of(kind: Kind, fields: TaskFields): TaskPickerModel {
            val due = fields.due?.let { runCatching { LocalDate.parse(it.take(10)) }.getOrNull() }
            val reminder = TaskDates.splitReminder(fields.reminder, "09:00")
            return TaskPickerModel(
                kind = kind,
                due = due,
                time = reminder?.second,
                remindDay = reminder?.first?.takeIf { it != due },
                other = reminder != null && reminder.second !in TaskDates.presetTimes,
                repeat = fields.recurrence?.trim()?.ifEmpty { null },
                priority = fields.priority,
            )
        }

        private val unitLetters = mapOf(Unit.Day to "d", Unit.Week to "w", Unit.Month to "m", Unit.Year to "y")
        private val unitWords = mapOf(Unit.Day to "day", Unit.Week to "week", Unit.Month to "month", Unit.Year to "year")

        /** "every 2 weeks" in a note (the Tasks plugin), "2w" in todo.txt (Simpletask). */
        fun rule(kind: Kind, n: Int, unit: Unit): String = when (kind) {
            Kind.Todo -> "$n${unitLetters.getValue(unit)}"
            else -> if (n == 1) "every ${unitWords.getValue(unit)}" else "every $n ${unitWords.getValue(unit)}s"
        }

        fun parseRule(kind: Kind, text: String): Pair<Int, Unit>? {
            val t = text.trim().lowercase()
            if (kind == Kind.Todo) {
                val m = Regex("^\\+?(\\d+)([dwmy])$").find(t) ?: return null
                return m.groupValues[1].toInt() to unitLetters.entries.first { it.value == m.groupValues[2] }.key
            }
            val m = Regex("^every\\s+(?:(\\d+)\\s+)?(day|week|month|year)s?$").find(t) ?: return null
            return (m.groupValues[1].toIntOrNull() ?: 1) to unitWords.entries.first { it.value == m.groupValues[2] }.key
        }

        /** Main's three priorities and none, as stored: high 2 (⏫), medium 3 (🔼), low 4 (🔽). */
        val priorityChoices = listOf(0, 2, 3, 4)

        /** The choice that shows a stored priority: highest reads as High, lowest as Low. */
        fun priorityChoice(priority: Int): Int = when (priority) {
            1, 2 -> 2
            4, 5 -> 4
            3 -> 3
            else -> 0
        }
    }
}
