// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import android.content.Context
import androidx.compose.ui.graphics.Color
import org.inkstead.app.R
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.math.roundToInt

/** The colors of new, learning and due counts and of the ratings (design flow 6). */
object StudyColors {
    val new = Color(0xFF3A62C9)
    val learning = Color(0xFFB0611F)
    val due = Color(0xFF3F8A4F)
    val again = Color(0xFFC94A4A)
    val hard = Color(0xFFD49A3A)
    val good = Color(0xFF4E9A62)
    val easy = Color(0xFF5578C9)
    val today = Color(0xFFF2D46B)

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
