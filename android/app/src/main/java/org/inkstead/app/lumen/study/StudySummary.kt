// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.study

import org.inkstead.app.study.DeckInfo
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale
import kotlin.math.roundToInt

internal data class StudySummary(val decks: Int, val cards: Int, val new: Int, val learning: Int, val review: Int)

// A parent already includes all of its children. The shelf, by contrast, only lists leaves.
internal fun studySummary(decks: List<DeckInfo>): StudySummary {
    val roots = decks.filter { it.depth == 0 }
    return StudySummary(roots.size, roots.sumOf { it.total }, roots.sumOf { it.new }, roots.sumOf { it.learning }, roots.sumOf { it.due })
}

internal fun forecastDays(counts: List<Int>, today: LocalDate, locale: Locale) =
    counts.take(7).mapIndexed { index, count ->
        today.plusDays(index.toLong()).dayOfWeek.getDisplayName(TextStyle.SHORT, locale) to count
    }

data class DeckRetention(val percent: Int?, val reviews: Int)

internal fun org.inkstead.app.study.StudyStatsInfo.deckRetention() =
    DeckRetention(retentionPeriod?.takeIf { reviewsPeriod > 0 }?.roundToInt(), reviewsPeriod)
