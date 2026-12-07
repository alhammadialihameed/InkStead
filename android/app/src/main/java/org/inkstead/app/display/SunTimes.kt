// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.display

import java.util.Calendar
import java.util.TimeZone
import kotlin.math.acos
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * Sunrise and sunset estimated from the time zone alone (flow 8, Eye comfort › Schedule › Sunset
 * to sunrise), matching Apple's `SunTimes`. Inkstead does not ask for location: longitude is the
 * middle of the time zone and latitude is a fixed 45° (north, or south for southern time zones),
 * so times can be off by up to about an hour.
 */
data class SunTimes(
    /** Minutes after local midnight (0..1439). */
    val sunrise: Int,
    /** Minutes after local midnight (0..1439). */
    val sunset: Int,
) {
    companion object {
        private const val DAY_MINUTES = 24 * 60
        private const val LATITUDE_DEG = 45.0

        private val SOUTHERN_PREFIXES = listOf(
            "Australia/", "Antarctica/", "Pacific/Auckland", "Pacific/Chatham", "Pacific/Fiji",
            "Pacific/Tongatapu", "America/Argentina", "America/Santiago", "America/Sao_Paulo",
            "America/Montevideo", "America/Asuncion", "America/La_Paz", "America/Lima",
            "Africa/Johannesburg", "Africa/Maputo", "Africa/Harare", "Africa/Windhoek",
            "Indian/Mauritius", "Indian/Reunion", "Atlantic/Stanley",
        )

        fun isSouthern(zoneId: String): Boolean = SOUTHERN_PREFIXES.any { zoneId.startsWith(it) }

        /**
         * Sunrise and sunset on [dayOfYear] (1 = 1 January) in a time zone [offsetMinutes] from
         * UTC, of which [dstMinutes] is daylight saving time.
         */
        fun compute(dayOfYear: Int, offsetMinutes: Int, dstMinutes: Int, southern: Boolean): SunTimes {
            val phi = Math.toRadians(if (southern) -LATITUDE_DEG else LATITUDE_DEG)
            val delta = Math.toRadians(-23.44) * cos(2.0 * Math.PI / 365.0 * (dayOfYear + 10))
            val b = 2.0 * Math.PI / 365.0 * (dayOfYear - 81)
            val equation = 9.87 * sin(2.0 * b) - 7.53 * cos(b) - 1.5 * sin(b)
            val rawCos = (sin(Math.toRadians(-0.833)) - sin(phi) * sin(delta)) / (cos(phi) * cos(delta))
            val cosOmega = rawCos.coerceIn(-1.0, 1.0)
            val halfDay = Math.toDegrees(acos(cosOmega)) * 4.0
            val longitude = (offsetMinutes - dstMinutes) / 4.0
            val noon = 720.0 - 4.0 * longitude - equation + offsetMinutes
            fun wrap(m: Double): Int = ((m.roundToInt() % DAY_MINUTES) + DAY_MINUTES) % DAY_MINUTES
            return SunTimes(
                sunrise = wrap(noon - halfDay),
                sunset = wrap(noon + halfDay),
            )
        }

        /** Sunrise and sunset for the date and time zone of [calendar]. */
        fun forCalendar(calendar: Calendar = Calendar.getInstance()): SunTimes {
            val tz: TimeZone = calendar.timeZone
            val offsetMin = tz.getOffset(calendar.timeInMillis) / 60_000
            val dstMin = offsetMin - tz.rawOffset / 60_000
            return compute(
                dayOfYear = calendar.get(Calendar.DAY_OF_YEAR),
                offsetMinutes = offsetMin,
                dstMinutes = dstMin,
                southern = isSouthern(tz.id),
            )
        }
    }
}
