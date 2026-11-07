// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.knowledge.TaskFields
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.LocalDate
import java.time.LocalTime

/** The line the picker writes (flow 9, Reminder A1) and reading it back. */
class TaskPickerLineTest {
    private val today = LocalDate.of(2026, 10, 25)

    @Test
    fun newFieldsGoAtTheEndInThePluginsOrder() {
        val line = "- [ ] Compare the results with [[Lab 3: springs]]"
        val fields = TaskFields(due = "2026-10-27", reminder = "2026-10-27 09:00", priority = 4)
        val out = TaskLine.setFields(line, fields)
        assertEquals("- [ ] Compare the results with [[Lab 3: springs]] 🔽 📅 2026-10-27 (@2026-10-27 09:00)", out)
        val back = TaskLine.parse(out)!!
        assertEquals(fields, back.fields)
        assertEquals("Compare the results with [[Lab 3: springs]]", back.text)
    }

    @Test
    fun fieldsThatAreThereChangeInPlace() {
        val line = "- [ ] Water 📅 2026-10-27 the plants #home 🔼"
        val out = TaskLine.setFields(line, TaskFields(due = "2026-10-30", priority = 2))
        assertEquals("- [ ] Water 📅 2026-10-30 the plants #home ⏫", out)
    }

    @Test
    fun clearedFieldsGoWithTheirSpace() {
        val line = "- [ ] Water the plants 🔁 every week 📅 2026-10-27 (@2026-10-27 09:00) ^abc"
        val out = TaskLine.setFields(line, TaskFields())
        assertEquals("- [ ] Water the plants ^abc", out)
    }

    @Test
    fun aBlockIdStaysLast() {
        val out = TaskLine.setFields("- [ ] Call Sam ^call", TaskFields(due = "2026-11-01"))
        assertEquals("- [ ] Call Sam 📅 2026-11-01 ^call", out)
    }

    @Test
    fun dataviewLinesStayDataview() {
        val out = TaskLine.setFields("- [ ] Call [due:: 2026-11-02]", TaskFields(due = "2026-11-03", recurrence = "every 2 weeks", priority = 2))
        assertEquals("- [ ] Call [due:: 2026-11-03] [priority:: high] [repeat:: every 2 weeks]", out)
        val back = TaskLine.parse(out)!!.fields
        assertEquals("2026-11-03", back.due)
        assertEquals("every 2 weeks", back.recurrence)
        assertEquals(2, back.priority)
    }

    @Test
    fun todoTxtLine() {
        val line = "(B) 2026-10-20 Review Arabic vocabulary +Arabic due:2026-10-25"
        val out = TaskLine.setTodoFields(line, TaskFields(due = "2026-10-26", reminder = "2026-10-26 18:00", recurrence = "1w", priority = 3))
        assertEquals("(C) 2026-10-20 Review Arabic vocabulary +Arabic due:2026-10-26 rec:1w rem:2026-10-26T18:00", out)
        val back = TodoTxt.parseLine(out, 0)
        assertEquals("2026-10-26", back.due)
        assertEquals("1w", back.recurrence)
        assertEquals("2026-10-26T18:00", back.reminder)
        assertEquals('C', back.priority)
    }

    @Test
    fun pickerModelWritesWhatItShows() {
        var m = TaskPickerModel.of(TaskPickerModel.Kind.Markdown, TaskFields())
        assertNull(m.due)
        m = m.pickTime(LocalTime.of(13, 0), today)
        // A reminder needs a day: today.
        assertEquals(TaskFields(due = "2026-10-25", reminder = "2026-10-25 13:00"), m.fields(TaskFields()))
        m = m.pickDay(LocalDate.of(2026, 10, 27)).pickRepeat(TaskPickerModel.Repeat.Weekly, today).copy(priority = 3)
        assertEquals(TaskFields(due = "2026-10-27", reminder = "2026-10-27 13:00", recurrence = "every week", priority = 3), m.fields(TaskFields()))
        assertEquals(TaskPickerModel.Repeat.Weekly, m.repeatChoice)
        m = m.pickRepeat(TaskPickerModel.Repeat.Custom, today)
        assertEquals("every 2 weeks", m.repeat)
        assertEquals(TaskPickerModel.Repeat.Custom, m.repeatChoice)
        assertEquals("every 3 months", m.setCustom(3, TaskPickerModel.Unit.Month).repeat)
        val cleared = m.clear()
        assertEquals(TaskFields(priority = 3), cleared.fields(TaskFields()))
    }

    @Test
    fun pickerModelReadsTheLineBack() {
        val m = TaskPickerModel.of(TaskPickerModel.Kind.Markdown, TaskFields(due = "2026-10-31", reminder = "2026-10-30 19:15", recurrence = "every day", priority = 1))
        assertEquals(LocalDate.of(2026, 10, 30), m.remindDay)
        assertEquals(true, m.other)
        assertEquals(TaskPickerModel.Repeat.Daily, m.repeatChoice)
        assertEquals(2, TaskPickerModel.priorityChoice(m.priority))
        // Unchanged, it writes the same fields again.
        assertEquals(TaskFields(due = "2026-10-31", reminder = "2026-10-30 19:15", recurrence = "every day", priority = 1), m.fields(TaskFields()))
        // A new day moves the reminder with it.
        assertEquals("2026-11-02 19:15", m.pickDay(LocalDate.of(2026, 11, 2)).fields(TaskFields()).reminder)
    }

    @Test
    fun todoRepeatsInSimpletaskForm() {
        val m = TaskPickerModel.of(TaskPickerModel.Kind.Todo, TaskFields(due = "2026-10-25"))
        assertEquals("1d", m.pickRepeat(TaskPickerModel.Repeat.Daily, today).repeat)
        assertEquals("2w", m.pickRepeat(TaskPickerModel.Repeat.Custom, today).repeat)
        assertEquals(3 to TaskPickerModel.Unit.Month, TaskPickerModel.parseRule(TaskPickerModel.Kind.Todo, "+3m"))
        assertEquals(1 to TaskPickerModel.Unit.Week, TaskPickerModel.parseRule(TaskPickerModel.Kind.Markdown, "every week"))
        assertNull(TaskPickerModel.parseRule(TaskPickerModel.Kind.Markdown, "every monday"))
        // A rule the stepper cannot read stays as it is.
        val monday = TaskPickerModel.of(TaskPickerModel.Kind.Markdown, TaskFields(recurrence = "every monday"))
        assertEquals(TaskPickerModel.Repeat.Custom, monday.repeatChoice)
        assertEquals("every monday", monday.pickRepeat(TaskPickerModel.Repeat.Custom, today).repeat)
    }
}
