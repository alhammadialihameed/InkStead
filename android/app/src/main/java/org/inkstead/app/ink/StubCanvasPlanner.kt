// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.chrono.HijrahDate
import java.time.temporal.ChronoField
import java.time.temporal.IsoFields
import java.time.temporal.TemporalAdjusters

/**
 * Planner pages for the stub core (PAG-22, LRN-15): the same page set and `plannerDate`s the core
 * makes, with a plain computed template. Links are hotspots computed from the template, never
 * stored objects.
 */
object StubCanvasPlanner {

    /** Month names; the post-merge glue replaces this table with the shared one. */
    private val months = mapOf(
        "en" to listOf("January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"),
        "nl" to listOf("januari", "februari", "maart", "april", "mei", "juni", "juli", "augustus", "september", "oktober", "november", "december"),
        "ar" to listOf("يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"),
    )

    private val days = mapOf(
        "en" to listOf("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"),
        "nl" to listOf("maandag", "dinsdag", "woensdag", "donderdag", "vrijdag", "zaterdag", "zondag"),
        "ar" to listOf("الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت", "الأحد"),
    )

    fun monthName(locale: String, month: Int): String = (months[lang(locale)] ?: months.getValue("en"))[month - 1]

    fun dayName(locale: String, day: DayOfWeek): String = (days[lang(locale)] ?: days.getValue("en"))[day.value - 1]

    private fun lang(locale: String) = locale.substringBefore('-').lowercase()

    /** The planner dates of every page, in page order: year, then per month its month, weeks and days. */
    fun dates(spec: PlannerSpec): List<String> {
        val from = LocalDate.parse(spec.from)
        val to = LocalDate.parse(spec.to)
        val out = ArrayList<String>()
        if ("year" in spec.pages) out += from.year.toString()
        var month = from.withDayOfMonth(1)
        val seenWeeks = HashSet<String>()
        while (!month.isAfter(to)) {
            if ("month" in spec.pages) out += "%04d-%02d".format(month.year, month.monthValue)
            var day = maxOf(month, from)
            val end = minOf(month.with(TemporalAdjusters.lastDayOfMonth()), to)
            while (!day.isAfter(end)) {
                if ("week" in spec.pages) {
                    val week = isoWeek(day)
                    if (seenWeeks.add(week)) out += week
                }
                if ("day" in spec.pages) out += day.toString()
                day = day.plusDays(1)
            }
            month = month.plusMonths(1)
        }
        return out
    }

    fun isoWeek(day: LocalDate): String = "%04d-W%02d".format(day.get(IsoFields.WEEK_BASED_YEAR), day.get(IsoFields.WEEK_OF_WEEK_BASED_YEAR))

    /** The Hijri (Umm al-Qura) date as "day month-number year", or null outside the supported range. */
    fun hijri(day: LocalDate): String? = runCatching {
        val h = HijrahDate.from(day)
        "${h.get(ChronoField.DAY_OF_MONTH)}/${h.get(ChronoField.MONTH_OF_YEAR)}/${h.get(ChronoField.YEAR)}"
    }.getOrNull()

    internal fun fill(nb: StubNotebook, spec: PlannerSpec) {
        val dates = dates(spec)
        synchronized(nb) {
            val first = nb.pages.first()
            dates.forEachIndexed { i, date ->
                val page = if (i == 0) first else nb.find(nb.addPage(i, "blank").id)
                page.template = "blank"
                page.plannerDate = date
            }
        }
    }

    internal fun art(nb: StubNotebook, page: StubPage, date: String): TemplateArt {
        val w = page.width
        val h = page.height
        val texts = ArrayList<ArtText>()
        val paths = ArrayList<ArtPath>()
        val hotspots = ArrayList<Hotspot>()
        val slots = ArrayList<DaySlot>()
        val pageOf = nb.pages.mapNotNull { p -> p.plannerDate?.let { it to p.id } }.toMap()
        val locale = "en"
        val margin = 48f
        val tabX = w - 28f
        // Edge tabs to the months (PAG-22).
        for (m in 1..12) {
            val key = "${date.take(4)}-%02d".format(m)
            val target = pageOf[key] ?: continue
            val rect = InkRect(tabX, margin + (m - 1) * 52f, 24f, 48f)
            paths += ArtPath(rectOutline(rect), "#DCE6E8FF", fill = true)
            texts += ArtText(rect.x + 12f, rect.y + 28f, 9f, monthName(locale, m).take(3), 500, "center", false)
            hotspots += Hotspot(rect, target)
        }
        when {
            date.length == 4 -> {
                texts += ArtText(margin, margin + 24f, 28f, date, 600, "start", false)
                for (m in 1..12) {
                    val col = (m - 1) % 3
                    val row = (m - 1) / 3
                    val rect = InkRect(margin + col * ((w - 2 * margin - 32f) / 3), margin + 60f + row * 170f, (w - 2 * margin - 32f) / 3 - 12f, 160f)
                    paths += ArtPath(rectOutline(rect), "#DCE6E8FF", fill = false)
                    texts += ArtText(rect.x + 8f, rect.y + 20f, 13f, monthName(locale, m), 600, "start", false)
                    pageOf["$date-%02d".format(m)]?.let { hotspots += Hotspot(rect, it) }
                }
            }
            date.length == 7 -> {
                val first = LocalDate.parse("$date-01")
                texts += ArtText(margin, margin + 24f, 24f, "${monthName(locale, first.monthValue)} ${first.year}", 600, "start", false)
                val cellW = (w - 2 * margin - 32f) / 7
                val cellH = 96f
                val offset = first.dayOfWeek.value - 1
                for (d in 0 until first.lengthOfMonth()) {
                    val day = first.plusDays(d.toLong())
                    val i = d + offset
                    val rect = InkRect(margin + (i % 7) * cellW, margin + 60f + (i / 7) * cellH, cellW, cellH)
                    paths += ArtPath(rectOutline(rect), "#DCE6E8FF", fill = false)
                    texts += ArtText(rect.x + 6f, rect.y + 16f, 11f, day.dayOfMonth.toString(), 500, "start", false)
                    pageOf[day.toString()]?.let { hotspots += Hotspot(InkRect(rect.x, rect.y, 28f, 22f), it) }
                    slots += DaySlot(day.toString(), rect)
                }
            }
            date.contains("-W") -> {
                texts += ArtText(margin, margin + 24f, 24f, date, 600, "start", false)
                val year = date.take(4).toInt()
                val week = date.substringAfter("-W").toInt()
                val monday = LocalDate.of(year, 1, 4).with(IsoFields.WEEK_OF_WEEK_BASED_YEAR, week.toLong()).with(DayOfWeek.MONDAY)
                val rowH = (h - 2 * margin - 60f) / 7
                for (d in 0 until 7) {
                    val day = monday.plusDays(d.toLong())
                    val rect = InkRect(margin, margin + 60f + d * rowH, w - 2 * margin - 32f, rowH)
                    paths += ArtPath(rectOutline(rect), "#DCE6E8FF", fill = false)
                    texts += ArtText(rect.x + 6f, rect.y + 16f, 11f, "${dayName(locale, day.dayOfWeek)} ${day.dayOfMonth}", 500, "start", false)
                    pageOf[day.toString()]?.let { hotspots += Hotspot(InkRect(rect.x, rect.y, 160f, 22f), it) }
                    slots += DaySlot(day.toString(), rect)
                }
            }
            else -> {
                val day = LocalDate.parse(date)
                texts += ArtText(margin, margin + 24f, 24f, "${dayName(locale, day.dayOfWeek)} ${day.dayOfMonth} ${monthName(locale, day.monthValue)}", 600, "start", false)
                pageOf[isoWeek(day)]?.let { hotspots += Hotspot(InkRect(margin, margin, 200f, 32f), it) }
                val rect = InkRect(margin, margin + 60f, w - 2 * margin - 32f, h - 2 * margin - 60f)
                slots += DaySlot(date, rect)
                for (hour in 7..21) {
                    val y = rect.y + (hour - 7) * rect.height / 15f
                    paths += ArtPath(floatArrayOf(rect.x, y, rect.right, y), "#DCE6E8FF", fill = false)
                    texts += ArtText(rect.x, y + 12f, 9f, "%02d:00".format(hour), 400, "start", false)
                }
            }
        }
        return TemplateArt(paths, texts, hotspots, slots)
    }

    private fun rectOutline(r: InkRect) = floatArrayOf(r.x, r.y, r.right, r.y, r.right, r.bottom, r.x, r.bottom, r.x, r.y)
}
