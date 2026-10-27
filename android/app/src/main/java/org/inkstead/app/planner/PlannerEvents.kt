// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.planner

import org.inkstead.app.ink.DaySlot
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.PlannerSpec
import org.inkstead.app.knowledge.AgendaItem
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.temporal.IsoFields
import java.time.temporal.WeekFields
import java.util.Locale

/**
 * An appointment from a system calendar (PAG-22, Q-PAG-13): read-only, drawn as a light layer
 * over the planner template and never stored, unless the user puts it on the page.
 */
data class PlannerEvent(
    val id: Long,
    val title: String,
    val startMs: Long,
    val endMs: Long,
    val allDay: Boolean,
    /** ARGB from the calendar, or 0 for the default. */
    val color: Int = 0,
)

/** Where an event shows on a page, in page pt. */
data class EventBox(val event: PlannerEvent, val rect: InkRect, val label: String)

/**
 * Lays calendar events onto a planner page's day slots (from the core's TemplateArt). On a day
 * page the slot is a timeline from 07:00 to 22:00; on week and month pages each day stacks its
 * events as short rows, all-day events first. Multi-day events show on every day they touch.
 */
object PlannerEvents {
    const val DAY_START_HOUR = 7
    const val DAY_END_HOUR = 22

    fun place(events: List<PlannerEvent>, slots: List<DaySlot>, zone: ZoneId, timeline: Boolean, rowHeight: Float = 14f): List<EventBox> {
        val out = ArrayList<EventBox>()
        for (slot in slots) {
            val day = runCatching { LocalDate.parse(slot.date) }.getOrNull() ?: continue
            val dayStart = day.atStartOfDay(zone).toInstant().toEpochMilli()
            val dayEnd = day.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
            val todays = events.filter { it.startMs < dayEnd && it.endMs > dayStart || it.startMs == it.endMs && it.startMs in dayStart until dayEnd }
                .sortedWith(compareBy({ !it.allDay }, { it.startMs }))
            if (timeline) {
                val r = slot.rect
                val span = (DAY_END_HOUR - DAY_START_HOUR) * 60f
                var allDayRow = 0
                for (e in todays) {
                    if (e.allDay) {
                        out += EventBox(e, InkRect(r.x + 48f, r.y + allDayRow * rowHeight, r.width - 52f, rowHeight - 2f), e.title)
                        allDayRow++
                        continue
                    }
                    val from = maxOf(e.startMs, dayStart)
                    val to = minOf(e.endMs, dayEnd)
                    val startMin = minutes(from, zone) - DAY_START_HOUR * 60f
                    val endMin = minutes(to, zone).let { if (to == dayEnd) 24 * 60f else it } - DAY_START_HOUR * 60f
                    val top = r.y + (startMin / span).coerceIn(0f, 1f) * r.height
                    val bottom = r.y + (endMin / span).coerceIn(0f, 1f) * r.height
                    out += EventBox(e, InkRect(r.x + 48f, top, r.width - 52f, maxOf(bottom - top, rowHeight)), label(e, zone))
                }
            } else {
                val r = slot.rect
                val top = r.y + 20f
                val fit = ((r.height - 22f) / rowHeight).toInt().coerceAtLeast(1)
                todays.take(fit).forEachIndexed { i, e ->
                    out += EventBox(e, InkRect(r.x + 3f, top + i * rowHeight, r.width - 6f, rowHeight - 2f), label(e, zone))
                }
            }
        }
        return out
    }

    private fun minutes(ms: Long, zone: ZoneId): Float {
        val t = Instant.ofEpochMilli(ms).atZone(zone)
        return t.hour * 60f + t.minute
    }

    /** "09:30 Title", or just the title for all-day events. */
    fun label(e: PlannerEvent, zone: ZoneId): String {
        if (e.allDay) return e.title
        val t = Instant.ofEpochMilli(e.startMs).atZone(zone)
        return "%02d:%02d %s".format(t.hour, t.minute, e.title)
    }

    /** The range of time a page shows, for the calendar query: a day, an ISO week, a month or a year. */
    fun range(plannerDate: String, zone: ZoneId): Pair<Long, Long>? {
        val (from, to) = when {
            plannerDate.length == 4 -> plannerDate.toIntOrNull()?.let { LocalDate.of(it, 1, 1) to LocalDate.of(it + 1, 1, 1) } ?: return null
            plannerDate.length == 7 -> runCatching { LocalDate.parse("$plannerDate-01") }.getOrNull()?.let { it to it.plusMonths(1) } ?: return null
            plannerDate.contains("-W") -> {
                val year = plannerDate.take(4).toIntOrNull() ?: return null
                val week = plannerDate.substringAfter("-W").toIntOrNull() ?: return null
                val monday = LocalDate.of(year, 1, 4).with(IsoFields.WEEK_OF_WEEK_BASED_YEAR, week.toLong()).with(DayOfWeek.MONDAY)
                monday to monday.plusDays(7)
            }
            else -> runCatching { LocalDate.parse(plannerDate) }.getOrNull()?.let { it to it.plusDays(1) } ?: return null
        }
        return from.atStartOfDay(zone).toInstant().toEpochMilli() to to.atStartOfDay(zone).toInstant().toEpochMilli()
    }

    /** The planner date of "Today" (LRN-15 step 9): the day page, else the week, else the month. */
    fun todayKeys(today: LocalDate): List<String> = listOf(
        today.toString(),
        "%04d-W%02d".format(today.get(IsoFields.WEEK_BASED_YEAR), today.get(IsoFields.WEEK_OF_WEEK_BASED_YEAR)),
        "%04d-%02d".format(today.year, today.monthValue),
        today.year.toString(),
    )

    /**
     * The text box JSON for "Put on page" (PAG-22 step 4): the event as a stored text box at its
     * place on the page.
     */
    fun textBoxJson(box: EventBox, color: String = "#1A1A1AFF"): String = Json.write(
        linkedMapOf(
            "type" to "text", "x" to box.rect.x, "y" to box.rect.y, "w" to box.rect.width, "h" to null, "rot" to 0,
            "md" to box.label,
            "style" to linkedMapOf("font" to "system", "size" to 10, "color" to color, "align" to "start", "dir" to "auto"),
        ),
    )
}

/**
 * The library's own agenda on planner pages: calendar.txt items and dated tasks (the core's
 * `agenda()`), shown in the same read-only layer as the system calendars.
 */
object AgendaEvents {
    /** A timed item without an end lasts this long on the timeline. */
    const val DEFAULT_MINUTES = 30L

    fun of(items: List<AgendaItem>, zone: ZoneId): List<PlannerEvent> = items.mapNotNull { item ->
        val day = runCatching { LocalDate.parse(item.date) }.getOrNull() ?: return@mapNotNull null
        val start = item.start?.let { runCatching { LocalTime.parse(it) }.getOrNull() }
        // Negative ids keep them apart from the system calendar's event ids.
        val id = -1L - ((item.path + "#" + item.line + "#" + item.date + "#" + item.title).hashCode().toLong() and 0x7fffffffL)
        if (start == null) {
            PlannerEvent(id, item.title, day.atStartOfDay(zone).toInstant().toEpochMilli(), day.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli(), allDay = true)
        } else {
            val from = day.atTime(start).atZone(zone)
            val end = item.end?.let { runCatching { LocalTime.parse(it) }.getOrNull() }?.takeIf { it.isAfter(start) }
            val to = if (end != null) day.atTime(end).atZone(zone) else from.plusMinutes(DEFAULT_MINUTES)
            // calendar.txt keeps the time in the item's text ("10:00-11:00 Meeting"); the label adds it again.
            val title = item.title.replaceFirst(LEADING_TIME, "").ifBlank { item.title }
            PlannerEvent(id, title, from.toInstant().toEpochMilli(), to.toInstant().toEpochMilli(), allDay = false)
        }
    }

    private val LEADING_TIME = Regex("""^\s*\d{1,2}[:.]\d{2}(\s*-\s*\d{1,2}[:.]\d{2})?\s+""")

    /** The first and last date (both included) of a page's range from [PlannerEvents.range]. */
    fun dates(range: Pair<Long, Long>, zone: ZoneId): Pair<String, String> {
        val from = Instant.ofEpochMilli(range.first).atZone(zone).toLocalDate()
        val to = Instant.ofEpochMilli(range.second).atZone(zone).toLocalDate().minusDays(1)
        return from.toString() to to.toString()
    }
}

/** Defaults for the planner builder (PAG-22, LRN-15). */
object PlannerDefaults {
    /**
     * First day of the week per region: Saturday in many Arab countries, Sunday in the US. The
     * values are the core's (and iOS's) full day names; the short "sat" and "sun" were read as
     * Monday, so every planner started its weeks on Monday.
     */
    fun weekStart(locale: Locale): String {
        val first = WeekFields.of(locale).firstDayOfWeek
        return when (first) {
            DayOfWeek.SUNDAY -> "sunday"
            DayOfWeek.SATURDAY -> "saturday"
            else -> "monday"
        }
    }

    fun language(locale: Locale): String = when (locale.language) {
        "nl", "ar" -> locale.language
        else -> "en"
    }

    /** A planner for the whole of [year] with every page kind. */
    fun spec(title: String, year: Int, locale: Locale): PlannerSpec = PlannerSpec(
        title = title,
        from = "$year-01-01",
        to = "$year-12-31",
        pages = listOf("year", "month", "week", "day"),
        weekStart = weekStart(locale),
        locale = language(locale),
        hijri = false,
        style = "calm",
        paper = "a4",
        weekLayout = "horizontal",
    )

    /** A 12- or 18-month period from the first of [startMonth] (`2027-09`). */
    fun period(startMonth: String, months: Int): Pair<String, String> {
        val from = LocalDate.parse("$startMonth-01")
        return from.toString() to from.plusMonths(months.toLong()).minusDays(1).toString()
    }
}
