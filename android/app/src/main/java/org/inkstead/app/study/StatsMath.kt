// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import java.time.LocalDate

/*
 * The numbers behind the statistics tab and the session summary (flow 6 "Stats" A1 and A2) that
 * the app works out itself from what the core reports: the ranges, the month labels under the
 * study days, the totals the charts read out, and what a session added up to.
 */
object StatsMath {
    /** The ranges of the statistics tab, as the prototype has them: 7 and 30 days. */
    val ranges: List<Int> = listOf(7, 30)

    /** A range the tab can show; anything else (an old "Year") becomes 30 days. */
    fun range(days: Int): Int = if (days in ranges) days else 30

    /**
     * Where a month starts in the study days: the column (a week of [rows] days from [start]) and
     * the month's first day. Every [every]th month gets a label, as in the prototype (Nov, Jan,
     * Mar, …); a month that starts in the first column is left out, it has no room.
     */
    fun monthStarts(start: LocalDate, days: Int, rows: Int = 7, every: Int = 2): List<Pair<Int, LocalDate>> {
        if (days <= 0) return emptyList()
        val out = ArrayList<Pair<Int, LocalDate>>()
        var month = start.withDayOfMonth(1).plusMonths(1)
        val end = start.plusDays(days.toLong() - 1)
        var n = 0
        while (!month.isAfter(end)) {
            val col = (java.time.temporal.ChronoUnit.DAYS.between(start, month) / rows).toInt()
            if (n % every == 0 && col > 0) out += col to month
            n++
            month = month.plusMonths(1)
        }
        return out
    }

    /** The first day of the study days: [heatmapStart] when the core gave one, else counted back from [today]. */
    fun heatStart(heatmapStart: String, days: Int, today: LocalDate): LocalDate =
        runCatching { LocalDate.parse(heatmapStart) }.getOrNull() ?: today.minusDays((days - 1).coerceAtLeast(0).toLong())

    /** Totals over the reviews chart: right, again, and the busiest day. */
    data class ReviewTotals(val right: Int, val again: Int, val most: Int)

    fun reviewTotals(right: List<Int>, again: List<Int>): ReviewTotals {
        val per = right.indices.map { right[it] + again.getOrElse(it) { 0 } }
        return ReviewTotals(right.sum(), again.sum(), per.maxOrNull() ?: 0)
    }

    /** Cards due over the forecast and the day (from today, 0) with the most. */
    data class ForecastTotals(val cards: Int, val busiest: Int, val most: Int)

    fun forecastTotals(forecast: List<Int>): ForecastTotals {
        val most = forecast.maxOrNull() ?: 0
        return ForecastTotals(forecast.sum(), if (most == 0) -1 else forecast.indexOf(most), most)
    }
}

/**
 * What a session added up to beyond the core's summary: new cards learned (rated while new) and
 * the cards answered Again, which the summary offers to go over once more.
 */
class SessionTally {
    private val missed = LinkedHashMap<String, Flashcard>()
    private val learned = HashSet<String>()
    private val history = ArrayList<Triple<String, Int, Boolean>>()

    val newLearned: Int get() = learned.size
    val missedCards: List<Flashcard> get() = missed.values.toList()

    /** A rating of [card] in [phase] (`new`, `learning`, `review`, `relearning`). */
    fun rated(card: Flashcard, phase: String?, rating: Int) {
        val wasNew = phase == "new" && card.id !in learned
        history += Triple(card.id, rating, wasNew)
        if (wasNew) learned += card.id
        if (rating == 1) missed[card.id] = card
    }

    /** Takes back the last rating, as Undo does. */
    fun undo() {
        val (id, rating, wasNew) = history.removeLastOrNull() ?: return
        if (wasNew) learned -= id
        if (rating == 1 && history.none { it.first == id && it.second == 1 }) missed -= id
    }
}
