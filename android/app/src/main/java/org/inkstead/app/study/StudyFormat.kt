// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import org.inkstead.app.R
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.math.roundToInt
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.DeckTileTokens
import org.inkstead.inkdesign.StudyStatisticsTokens

/** The colors of new, learning and due counts and of the ratings (design flow 6). */
/** The study screens' colors, from the deck tile and study statistics elements' tokens in the theme. */
object StudyColors {
    val new: Color @Composable get() = DeckTileTokens.new(LocalInkColors.current)
    val learning: Color @Composable get() = DeckTileTokens.learning(LocalInkColors.current)
    val due: Color @Composable get() = DeckTileTokens.due(LocalInkColors.current)
    val again: Color @Composable get() = StudyStatisticsTokens.again(LocalInkColors.current)
    val hard: Color @Composable get() = StudyStatisticsTokens.hard(LocalInkColors.current)
    val good: Color @Composable get() = StudyStatisticsTokens.good(LocalInkColors.current)
    val easy: Color @Composable get() = StudyStatisticsTokens.easy(LocalInkColors.current)

    /** Today on charts: the highlighter's yellow, the same in every theme. */
    val today: Color get() = InkTokens.Ink.hlYellow

    @Composable
    fun rating(r: Int): Color = when (r) {
        1 -> again
        2 -> hard
        4 -> easy
        else -> good
    }
}

/** Times and amounts of the study screens, in the app's language. */
object StudyFormat {
    /** "10 min", "2 d", "3 mo": how long until a card comes back. */
    fun interval(context: Context, ms: Long): String {
        val minutes = ms.coerceAtLeast(0) / 60_000.0
        if (minutes < 60) return context.getString(R.string.study_min, minutes.roundToInt().coerceAtLeast(1))
        val hours = minutes / 60
        if (hours < 24) return context.getString(R.string.study_hours, hours.roundToInt())
        val days = hours / 24
        if (days < 31) return context.getString(R.string.study_days_short, days.roundToInt())
        if (days < 365) return context.getString(R.string.study_months_short, (days / 30).roundToInt())
        return context.getString(R.string.study_years_short, String.format(locale(context), "%.1f", days / 365))
    }

    /** The day and time a card comes back, for "All done for today". */
    fun whenDue(context: Context, ms: Long): String {
        val zone = ZoneId.systemDefault()
        val at = Instant.ofEpochMilli(ms).atZone(zone)
        val locale = locale(context)
        val time = at.format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(locale))
        val today = LocalDate.now(zone)
        return when (at.toLocalDate()) {
            today -> context.getString(R.string.study_today_at, time)
            today.plusDays(1) -> context.getString(R.string.study_tomorrow_at, time)
            else -> at.format(DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT).withLocale(locale))
        }
    }

    /** Whole numbers, with one decimal under 10 ("0.4", "3.5", "12"); "< 1" for a trace. */
    fun amount(context: Context, v: Float): String = when {
        v > 0f && v < 0.1f -> context.getString(R.string.study_less_than_one)
        v >= 10f || v == 0f -> v.roundToInt().toString()
        else -> String.format(locale(context), "%.1f", v)
    }

    fun locale(context: Context): Locale = context.resources.configuration.locales[0] ?: Locale.getDefault()

    /** A deck path as a title: `biology/cell` → `biology / cell`. */
    fun deckTitle(deck: String): String = deck.replace("/", " / ")
}
