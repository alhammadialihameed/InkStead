// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class TxtFormatsTest {
    @Test
    fun todoLinesFromTheSpec() {
        val tasks = TodoTxt.parse(
            "﻿(A) 2026-10-25 Finish biology report +School @home due:2026-10-31 rem:2026-10-30T19:00\r\n" +
                "(B) Buy groceries @store\r\n\r\n" +
                "x 2026-10-24 2026-10-22 Call the dentist @phone pri:C\r\n" +
                "(a) lowercase is plain text\n",
        )
        assertEquals(4, tasks.size)
        val first = tasks[0]
        assertEquals('A', first.priority)
        assertEquals("2026-10-25", first.creationDate)
        assertEquals(listOf("School"), first.projects)
        assertEquals(listOf("home"), first.contexts)
        assertEquals("2026-10-31", first.due)
        assertEquals("2026-10-30T19:00", first.reminder)
        assertEquals("Finish biology report", first.title)
        val done = tasks[2]
        assertTrue(done.done)
        assertEquals("2026-10-24", done.completionDate)
        assertEquals("2026-10-22", done.creationDate)
        assertEquals('C', done.priority)
        assertEquals(3, done.line)
        assertNull(tasks[3].priority)
    }

    @Test
    fun completingKeepsThePriorityAndRecurs() {
        val today = LocalDate.of(2026, 10, 26)
        assertEquals(
            "x 2026-10-26 2026-10-25 Task +Project pri:A" to null,
            TodoTxt.complete("(A) 2026-10-25 Task +Project", today),
        )
        val (done, next) = TodoTxt.complete("(B) 2026-10-20 Water plants due:2026-10-24 rec:+1w", today)
        assertEquals("x 2026-10-26 2026-10-20 Water plants due:2026-10-24 rec:+1w pri:B", done)
        assertEquals("(B) 2026-10-26 Water plants due:2026-10-31 rec:+1w", next)
        assertEquals("Pay rent due:2026-11-26 rec:1m", TodoTxt.complete("Pay rent due:2026-10-20 rec:1m", today).second)
    }

    @Test
    fun todoHighlighting() {
        val text = "(A) Call @phone +Work due:2026-10-20 key:value"
        val kinds = TodoTxt.spans(text, "2026-10-26").map { it.kind to text.substring(it.start, it.end) }
        assertTrue(("priority" to "(A)") in kinds)
        assertTrue(("context" to "@phone") in kinds)
        assertTrue(("project" to "+Work") in kinds)
        assertTrue(("overdue" to "due:2026-10-20") in kinds)
        assertTrue(("keyvalue" to "key:value") in kinds)
        assertEquals("2026-10-20", text.substring(TodoTxt.spans(text, "2026-10-26").first { it.kind == "date" }.let { it.start until it.end }))
    }

    @Test
    fun newLinePutsTheDateAfterThePriority() {
        assertEquals("(A) 2026-10-26 Call mom", TodoTxt.newLine("(A) Call mom", "2026-10-26"))
        assertEquals("2026-10-26 Call mom", TodoTxt.newLine("Call mom", "2026-10-26"))
    }

    @Test
    fun calendarYearMatchesTheFormatScript() {
        val lines = CalendarTxt.yearLines(2026).trimEnd().split('\n')
        assertEquals(365, lines.size)
        assertEquals("2026-01-01 w01 Thu", lines.first())
        assertEquals("2026-10-26 w44 Mon", lines[298])
        assertEquals("2026-12-31 w53 Thu", lines.last())
        assertEquals(366, CalendarTxt.yearLines(2028).trimEnd().split('\n').size)
    }

    @Test
    fun calendarDaysAndItems() {
        val days = CalendarTxt.days("2026-10-26 w44 Mon 09:00 Dentist @Downtown, 14:00-16:00 Seminar +Biology\nnot a day\n2026-10-28 #exam Biology Ch3\n")
        assertEquals(2, days.size)
        val items = days[0].items
        assertEquals("09:00", items[0].start)
        assertEquals("Downtown", items[0].place)
        assertEquals("16:00", items[1].end)
        assertEquals(listOf("Biology"), items[1].projects)
        assertEquals("w44", days[1].week)
        assertEquals("Wed", days[1].weekday)
        assertEquals(listOf("exam"), days[1].items[0].tags)
        assertEquals(2, days[1].line)
    }

    @Test
    fun calendarAddsAfterACommaAndFillsMissingParts() {
        val text = "2026-10-26 w44 Mon\n2026-10-27 w44 Tue Gym\n2026-10-28 Exam\n"
        var out = CalendarTxt.add(text, LocalDate.of(2026, 10, 26), "09:00 Dentist")
        out = CalendarTxt.add(out, LocalDate.of(2026, 10, 27), "Call")
        out = CalendarTxt.add(out, LocalDate.of(2026, 10, 28), "Party")
        out = CalendarTxt.add(out, LocalDate.of(2026, 10, 30), "Trip")
        assertEquals(
            "2026-10-26 w44 Mon 09:00 Dentist\n2026-10-27 w44 Tue Gym, Call\n2026-10-28 w44 Wed Exam, Party\n2026-10-30 w44 Fri Trip\n",
            out,
        )
        assertTrue(CalendarTxt.needsSort("2026-10-27 w44 Tue\n2026-10-26 w44 Mon\n"))
    }

    @Test
    fun calendarHighlighting() {
        val text = "2026-10-26 w44 Mon 09:00 Dentist @Downtown, Seminar +Biology #exam"
        val spans = CalendarTxt.spans(text, "2026-10-26").map { it.kind to text.substring(it.start, it.end) }
        assertTrue(("today" to text) in spans)
        assertTrue(("date" to "2026-10-26 w44 Mon ") in spans)
        assertTrue(("time" to "09:00") in spans)
        assertTrue(("place" to "@Downtown") in spans)
        assertTrue(("project" to "+Biology") in spans)
        assertTrue(("tag" to "#exam") in spans)
        assertTrue(spans.any { it.first == "week" })
    }
}
