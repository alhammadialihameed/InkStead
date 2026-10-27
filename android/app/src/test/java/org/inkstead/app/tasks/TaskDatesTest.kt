// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalTime
import java.time.YearMonth

class TaskDatesTest {
    @Test
    fun reminderRoundTrip() {
        val (d, t) = TaskDates.splitReminder("2026-10-30 07:45", "09:00")!!
        assertEquals(LocalDate.of(2026, 10, 30), d)
        assertEquals(LocalTime.of(7, 45), t)
        assertEquals("2026-10-30 07:45", TaskDates.reminder(d, t))
        assertEquals(LocalTime.of(9, 0), TaskDates.splitReminder("2026-10-30", "09:00")!!.second)
        assertNull(TaskDates.splitReminder("soon", "09:00"))
    }

    @Test
    fun stepsSnapToQuarters() {
        assertEquals(LocalTime.of(9, 15), TaskDates.step(LocalTime.of(9, 0), 15))
        assertEquals(LocalTime.of(9, 15), TaskDates.step(LocalTime.of(9, 7), 15))
        assertEquals(LocalTime.of(9, 0), TaskDates.step(LocalTime.of(9, 7), -15))
        assertEquals(LocalTime.of(23, 45), TaskDates.step(LocalTime.of(0, 0), -15))
    }

    @Test
    fun monthGridStartsOnTheWeekStart() {
        // October 2026 starts on a Thursday.
        val monday = TaskDates.monthGrid(YearMonth.of(2026, 10), DayOfWeek.MONDAY)
        assertEquals(listOf(null, null, null), monday.first().take(3))
        assertEquals(1, monday.first()[3]!!.dayOfMonth)
        val saturday = TaskDates.monthGrid(YearMonth.of(2026, 10), DayOfWeek.SATURDAY)
        assertEquals(1, saturday.first()[5]!!.dayOfMonth)
        assertEquals(true, monday.all { it.size == 7 })
    }

    @Test
    fun nextWeekIsTheNextWeekStart() {
        assertEquals(LocalDate.of(2026, 11, 2), TaskDates.nextWeek(LocalDate.of(2026, 10, 27), DayOfWeek.MONDAY))
        assertEquals(LocalDate.of(2026, 10, 31), TaskDates.nextWeek(LocalDate.of(2026, 10, 27), DayOfWeek.SATURDAY))
    }
}
