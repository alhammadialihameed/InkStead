// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.temporal.IsoFields
import java.time.temporal.WeekFields

/**
 * The Moment-style date formatter of the stub (MD-11 step 5). The core has the real one; this
 * one only exists so that templates, daily note names and dates on screen work without it. Month
 * and day names in English, Dutch and Arabic; digits stay Western.
 */
object MomentFormat {
    private val months = mapOf(
        "en" to listOf("January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"),
        "nl" to listOf("januari", "februari", "maart", "april", "mei", "juni", "juli", "augustus", "september", "oktober", "november", "december"),
        "ar" to listOf("يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"),
    )
    private val shortMonths = mapOf(
        "en" to listOf("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"),
        "nl" to listOf("jan.", "feb.", "mrt.", "apr.", "mei", "jun.", "jul.", "aug.", "sep.", "okt.", "nov.", "dec."),
        "ar" to months.getValue("ar"),
    )

    // Sunday first, as Moment's `d` counts.
    private val days = mapOf(
        "en" to listOf("Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"),
        "nl" to listOf("zondag", "maandag", "dinsdag", "woensdag", "donderdag", "vrijdag", "zaterdag"),
        "ar" to listOf("الأحد", "الإثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"),
    )
    private val shortDays = mapOf(
        "en" to listOf("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"),
        "nl" to listOf("zo.", "ma.", "di.", "wo.", "do.", "vr.", "za."),
        "ar" to days.getValue("ar"),
    )
    private val minDays = mapOf(
        "en" to listOf("Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"),
        "nl" to listOf("zo", "ma", "di", "wo", "do", "vr", "za"),
        "ar" to listOf("ح", "ن", "ث", "ر", "خ", "ج", "س"),
    )

    // Longest first, so that "MMMM" wins over "MM".
    private val tokens = listOf(
        "YYYY", "gggg", "MMMM", "dddd", "MMM", "ddd", "YY", "MM", "DD", "Do", "dd", "HH", "hh", "mm", "ss", "WW",
        "M", "D", "d", "H", "h", "m", "s", "A", "a", "W", "Q", "X",
    )

    private fun lang(code: String): String = code.substringBefore('-').lowercase().takeIf { it in months } ?: "en"

    fun format(pattern: String, ms: Long, lang: String, zone: ZoneId = ZoneId.systemDefault()): String =
        format(pattern, ZonedDateTime.ofInstant(Instant.ofEpochMilli(ms), zone), lang)

    fun format(pattern: String, t: ZonedDateTime, lang: String): String {
        val l = lang(lang)
        val out = StringBuilder()
        var i = 0
        while (i < pattern.length) {
            val c = pattern[i]
            if (c == '[') {
                val close = pattern.indexOf(']', i + 1)
                if (close > 0) {
                    out.append(pattern, i + 1, close)
                    i = close + 1
                    continue
                }
            }
            val token = tokens.firstOrNull { pattern.startsWith(it, i) }
            if (token == null) {
                out.append(c)
                i++
                continue
            }
            out.append(value(token, t, l))
            i += token.length
        }
        return out.toString()
    }

    private fun two(n: Int) = n.toString().padStart(2, '0')

    private fun value(token: String, t: ZonedDateTime, l: String): String {
        val weekday = t.dayOfWeek.value % 7
        val hour12 = (t.hour % 12).let { if (it == 0) 12 else it }
        return when (token) {
            "YYYY" -> t.year.toString().padStart(4, '0')
            "YY" -> two(t.year % 100)
            "gggg" -> t.get(WeekFields.of(java.util.Locale.forLanguageTag(l)).weekBasedYear()).toString()
            "M" -> t.monthValue.toString()
            "MM" -> two(t.monthValue)
            "MMM" -> shortMonths.getValue(l)[t.monthValue - 1]
            "MMMM" -> months.getValue(l)[t.monthValue - 1]
            "D" -> t.dayOfMonth.toString()
            "DD" -> two(t.dayOfMonth)
            "Do" -> ordinal(t.dayOfMonth, l)
            "d" -> weekday.toString()
            "dd" -> minDays.getValue(l)[weekday]
            "ddd" -> shortDays.getValue(l)[weekday]
            "dddd" -> days.getValue(l)[weekday]
            "H" -> t.hour.toString()
            "HH" -> two(t.hour)
            "h" -> hour12.toString()
            "hh" -> two(hour12)
            "m" -> t.minute.toString()
            "mm" -> two(t.minute)
            "s" -> t.second.toString()
            "ss" -> two(t.second)
            "A" -> if (t.hour < 12) meridiem(l, upper = true, am = true) else meridiem(l, upper = true, am = false)
            "a" -> if (t.hour < 12) meridiem(l, upper = false, am = true) else meridiem(l, upper = false, am = false)
            "W" -> t.get(IsoFields.WEEK_OF_WEEK_BASED_YEAR).toString()
            "WW" -> two(t.get(IsoFields.WEEK_OF_WEEK_BASED_YEAR))
            "Q" -> ((t.monthValue - 1) / 3 + 1).toString()
            "X" -> t.toEpochSecond().toString()
            else -> token
        }
    }

    private fun meridiem(l: String, upper: Boolean, am: Boolean): String = when (l) {
        "ar" -> if (am) "ص" else "م"
        else -> if (am) (if (upper) "AM" else "am") else (if (upper) "PM" else "pm")
    }

    private fun ordinal(n: Int, l: String): String = when (l) {
        "nl" -> "${n}e"
        "ar" -> n.toString()
        else -> n.toString() + when {
            n % 100 in 11..13 -> "th"
            n % 10 == 1 -> "st"
            n % 10 == 2 -> "nd"
            n % 10 == 3 -> "rd"
            else -> "th"
        }
    }
}
