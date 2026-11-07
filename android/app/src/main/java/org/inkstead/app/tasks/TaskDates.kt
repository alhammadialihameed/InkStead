// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalDateTime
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

    /**
     * A task's date as flow 9 writes it: "Today", "Tomorrow", else the weekday, month and day
     * ("Fri, Oct 23"), which [weekdayMonthDay] spells in the reader's language.
     */
    fun dueLabel(date: LocalDate, today: LocalDate, todayWord: String, tomorrowWord: String, weekdayMonthDay: (LocalDate) -> String): String = when (date) {
        today -> todayWord
        today.plusDays(1) -> tomorrowWord
        else -> weekdayMonthDay(date)
    }

    /** "16:00" from "16:00", "9:00" from "09:00": the clock as flow 9 shows it. */
    fun clock(time: LocalTime): String = "${time.hour}:${"%02d".format(time.minute)}"

    /**
     * The reminder beside a task: its time ("16:00"), with the short weekday in front when it rings
     * on another day than the task's date ("Fri 19:00"). Null when [reminder] cannot be read.
     */
    fun reminderLabel(reminder: String?, due: LocalDate?, weekday: (LocalDate) -> String): String? {
        val (day, time) = splitReminder(reminder, "09:00") ?: return null
        return if (due != null && day != due) weekday(day) + " " + clock(time) else clock(time)
    }

    /**
     * The quick days of the picker (Reminder A1): today, tomorrow, the day after by its weekday,
     * and next week (the next start of the week that is not one of the others).
     */
    fun quickDays(today: LocalDate, firstDay: DayOfWeek): List<LocalDate> {
        val start = nextWeek(today, firstDay)
        // When the week starts tomorrow or the day after, "Next week" is the one after (Main).
        return listOf(today, today.plusDays(1), today.plusDays(2), if (start.isAfter(today.plusDays(2))) start else start.plusWeeks(1))
    }

    /** The reminder times the picker offers before "Other". */
    val presetTimes: List<LocalTime> = listOf(LocalTime.of(9, 0), LocalTime.of(13, 0), LocalTime.of(18, 0))

    /** "Later" on a reminder (Notify A1): in 10 minutes, in 1 hour, or tomorrow at 9:00. */
    enum class Later { Minutes10, Hour1, Tomorrow9 }

    fun laterTime(now: LocalDateTime, later: Later): LocalDateTime = when (later) {
        Later.Minutes10 -> now.plusMinutes(10).withSecond(0).withNano(0)
        Later.Hour1 -> now.plusHours(1).withSecond(0).withNano(0)
        Later.Tomorrow9 -> now.toLocalDate().plusDays(1).atTime(9, 0)
    }
}
