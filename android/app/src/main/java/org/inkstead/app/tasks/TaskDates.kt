// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalTime
import java.time.YearMonth
import java.time.temporal.TemporalAdjusters

/** The date and time helpers of the task picker and the calendars. */
object TaskDates {
    /** "2026-10-30 09:00" into its date and time; a bare date gets [defaultTime]. */
    fun splitReminder(reminder: String?, defaultTime: String): Pair<LocalDate, LocalTime>? {
        val parts = reminder?.trim()?.split(' ', 'T')?.filter { it.isNotEmpty() } ?: return null
        val date = parts.firstOrNull()?.let { runCatching { LocalDate.parse(it) }.getOrNull() } ?: return null
        val time = parts.getOrNull(1)?.let { parseTime(it) } ?: parseTime(defaultTime) ?: LocalTime.of(9, 0)
        return date to time
    }

    fun parseTime(s: String): LocalTime? = runCatching {
        val (h, m) = s.trim().split(':').map { it.toInt() }
        LocalTime.of(h, m)
    }.getOrNull()

    fun reminder(date: LocalDate, time: LocalTime): String = "$date ${"%02d:%02d".format(time.hour, time.minute)}"

    /** The time moved by [minutes] (a multiple of 15), snapping to the 15-minute grid first; wraps at midnight. */
    fun step(time: LocalTime, minutes: Int): LocalTime {
        val total = time.hour * 60 + time.minute
        val next = when {
            total % 15 == 0 -> total + minutes
            minutes > 0 -> (total / 15 + 1) * 15
            else -> (total / 15) * 15
        }
        val wrapped = ((next % 1440) + 1440) % 1440
        return LocalTime.of(wrapped / 60, wrapped % 60)
    }

    /** The weeks of [month] for a grid starting on [firstDay]; null for days of the other months. */
    fun monthGrid(month: YearMonth, firstDay: DayOfWeek): List<List<LocalDate?>> {
        val first = month.atDay(1)
        val lead = ((first.dayOfWeek.value - firstDay.value) + 7) % 7
        val cells = ArrayList<LocalDate?>()
        repeat(lead) { cells += null }
        for (d in 1..month.lengthOfMonth()) cells += month.atDay(d)
        while (cells.size % 7 != 0) cells += null
        return cells.chunked(7)
    }

    /** "Next week" in the picker: the next start of the week. */
    fun nextWeek(today: LocalDate, firstDay: DayOfWeek): LocalDate = today.with(TemporalAdjusters.next(firstDay))
}
