// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.TemporalAdjusters

/**
 * Recurrence rules as the Tasks plugin writes them, in English (`every week`, `every 2 days`,
 * `every monday`). The core computes the next date for real; this covers the stub and the
 * picker's preview.
 */
object Recurrence {
    private val rule = Regex("^every\\s+(?:(\\d+)\\s+)?(day|week|month|year)s?(?:\\s+when done)?$", RegexOption.IGNORE_CASE)

    /** The picker's choices, as written into the file. */
    const val DAILY = "every day"
    const val WEEKLY = "every week"
    const val MONTHLY = "every month"
    const val YEARLY = "every year"

    fun next(from: LocalDate, text: String): LocalDate? {
        val t = text.trim().lowercase()
        rule.find(t)?.let { m ->
            val n = m.groupValues[1].toLongOrNull() ?: 1L
            return when (m.groupValues[2]) {
                "day" -> from.plusDays(n)
                "week" -> from.plusWeeks(n)
                "month" -> from.plusMonths(n)
                else -> from.plusYears(n)
            }
        }
        if (t == "every weekday") {
            var d = from.plusDays(1)
            while (d.dayOfWeek == DayOfWeek.SATURDAY || d.dayOfWeek == DayOfWeek.SUNDAY) d = d.plusDays(1)
            return d
        }
        val day = DayOfWeek.entries.firstOrNull { t == "every " + it.name.lowercase() } ?: return null
        return from.with(TemporalAdjusters.next(day))
    }
}
