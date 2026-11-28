// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.knowledge.CalendarDay
import org.inkstead.app.knowledge.CalendarItem
import org.inkstead.app.knowledge.TxtSpan
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.IsoFields

/**
 * calendar.txt (LRN-14), Tero Karvinen's format: one line per day,
 * `2026-10-26 w44 Mon 09:00 Dentist @Downtown, 14:00-16:00 Seminar +Biology`. The core parses,
 * generates and highlights; this is the stub's copy and the helpers the screens share.
 */
object CalendarTxt {
    private val dayLine = Regex("^(\\d{4}-\\d{2}-\\d{2})(?:[ \\t]+(w\\d{1,2}))?(?:[ \\t]+(Mon|Tue|Wed|Thu|Fri|Sat|Sun))?[ \\t]*(.*)$")
    private val time = Regex("^(\\d{1,2}[:.]\\d{2})(?:-(\\d{1,2}[:.]\\d{2}))?\\b")
    private val weekdays = listOf("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")

    fun weekday(d: LocalDate): String = weekdays[d.dayOfWeek.value - 1]

    fun week(d: LocalDate): String = "w" + d.get(IsoFields.WEEK_OF_WEEK_BASED_YEAR).toString().padStart(2, '0')

    /** The line prefix for [d], as the format's script writes it: `2026-10-26 w44 Mon`. */
    fun prefix(d: LocalDate): String = "$d ${week(d)} ${weekday(d)}"

    /** Every day of [year], one line each. */
    fun yearLines(year: Int): String {
        val out = StringBuilder()
        var d = LocalDate.of(year, 1, 1)
        while (d.year == year) {
            out.append(prefix(d)).append('\n')
            d = d.plusDays(1)
        }
        return out.toString()
    }

    fun items(rest: String): List<CalendarItem> =
        rest.split(", ").map { it.trim() }.filter { it.isNotEmpty() }.map { item(it) }

    fun item(s: String): CalendarItem {
        val t = time.find(s)
        val words = s.split(' ')
        return CalendarItem(
            text = s,
            start = t?.groupValues?.get(1)?.replace('.', ':')?.padStart(5, '0'),
            end = t?.groupValues?.get(2)?.takeIf { it.isNotEmpty() }?.replace('.', ':')?.padStart(5, '0'),
            place = words.firstOrNull { it.length > 1 && it[0] == '@' }?.substring(1),
            projects = words.filter { it.length > 1 && it[0] == '+' }.map { it.substring(1) },
            tags = words.filter { it.length > 1 && it[0] == '#' }.map { it.substring(1) },
        )
    }

    /** The days in [text], in file order. Lines without a leading date are left out. */
    fun days(text: String): List<CalendarDay> =
        text.removePrefix("\uFEFF").split('\n').mapIndexedNotNull { i, l ->
            val m = dayLine.find(l.removeSuffix("\r")) ?: return@mapIndexedNotNull null
            val date = runCatching { LocalDate.parse(m.groupValues[1]) }.getOrNull() ?: return@mapIndexedNotNull null
            CalendarDay(
                date = m.groupValues[1],
                week = m.groupValues[2].ifEmpty { week(date) },
                weekday = m.groupValues[3].ifEmpty { weekday(date) },
                line = i,
                items = items(m.groupValues[4]),
            )
        }

    /** Adds [item] to the line of [date]: after a comma when the day has something already. */
    fun add(text: String, date: LocalDate, item: String): String {
        val lines = text.split('\n').toMutableList()
        val key = date.toString()
        val at = lines.indexOfFirst { it.startsWith(key) }
        if (at >= 0) {
            val l = lines[at].removeSuffix("\r")
            val cr = if (lines[at].endsWith("\r")) "\r" else ""
            val m = dayLine.find(l)
            val hasItems = m != null && m.groupValues[4].isNotBlank()
            val head = if (m != null && (m.groupValues[2].isEmpty() || m.groupValues[3].isEmpty())) {
                // Typed by hand without week or weekday: filled in now that the line changes.
                prefix(date) + (if (hasItems) " " + m.groupValues[4] else "")
            } else {
                l
            }
            lines[at] = head + (if (hasItems) ", " else " ") + item + cr
            return lines.joinToString("\n")
        }
        // No line for the day yet: insert it in date order.
        val insertAt = lines.indexOfFirst { l -> dayLine.find(l)?.groupValues?.get(1)?.let { it > key } == true }
        val newLine = prefix(date) + " " + item
        if (insertAt < 0) {
            if (lines.lastOrNull()?.isEmpty() == true) lines.add(lines.size - 1, newLine) else lines.add(newLine)
        } else {
            lines.add(insertAt, newLine)
        }
        return lines.joinToString("\n")
    }

    /** True when the dates are out of order or repeat, for the "Sort and merge" offer. */
    fun needsSort(text: String): Boolean {
        val dates = days(text).map { it.date }
        return dates.zipWithNext().any { (a, b) -> b <= a }
    }

    /** Highlighting as the core's `calendar_spans` gives it, for the stub. */
    fun spans(text: String, today: String): List<TxtSpan> {
        val out = ArrayList<TxtSpan>()
        var start = 0
        for (l in text.split('\n')) {
            val line = l.removeSuffix("\r")
            dayLine.find(line)?.let { m ->
                val date = m.groupValues[1]
                val d = runCatching { LocalDate.parse(date) }.getOrNull()
                when {
                    date == today -> out += TxtSpan(start, start + line.length, "today")
                    date < today -> out += TxtSpan(start, start + line.length, "past")
                    d != null && (d.dayOfWeek == DayOfWeek.SATURDAY || d.dayOfWeek == DayOfWeek.SUNDAY) ->
                        out += TxtSpan(start, start + line.length, "weekend")
                }
                if (d?.dayOfWeek == DayOfWeek.MONDAY) out += TxtSpan(start, start, "week")
                val headEnd = m.groups[4]?.range?.first ?: line.length
                out += TxtSpan(start, start + headEnd.coerceAtMost(line.length), "date")
                var at = headEnd
                val rest = m.groupValues[4]
                for (part in rest.split(", ")) {
                    val s = start + at
                    time.find(part)?.let { t -> out += TxtSpan(s + t.range.first, s + t.range.last + 1, "time") }
                    var w = 0
                    for (word in part.split(' ')) {
                        val ws = s + w
                        if (word.length > 1) {
                            when (word[0]) {
                                '@' -> out += TxtSpan(ws, ws + word.length, "place")
                                '+' -> out += TxtSpan(ws, ws + word.length, "project")
                                '#' -> out += TxtSpan(ws, ws + word.length, "tag")
                            }
                        }
                        w += word.length + 1
                    }
                    at += part.length + 2
                }
            }
            start += l.length + 1
        }
        return out.sortedBy { it.start }
    }
}
