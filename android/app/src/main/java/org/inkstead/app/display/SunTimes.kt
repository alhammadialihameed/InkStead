// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.display

import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime
import kotlin.math.PI
import kotlin.math.acos
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * Eye comfort's "Sunset to sunrise" (owner-kept rows, flow 8, `8:pick-schedule`), as Apple's and HarmonyOS's SunTimes:
 * sunrise and sunset estimated from the time zone alone, with no location. The zone's standard offset stands for its
 * longitude, latitude 45° (south for zones south of the equator), and the usual short forms of the sun's declination
 * and the equation of time. Good to a quarter of an hour or so in most places, which is enough for a screen tint.
 */
object SunTimes {
    /** The latitude used everywhere, in degrees. */
    const val LATITUDE = 45.0

    /** Time zones south of the equator, by the start of their identifier. */
    val southern = listOf(
        "Australia/", "Antarctica/", "Pacific/Auckland", "Pacific/Chatham", "Pacific/Fiji", "Pacific/Tongatapu",
        "America/Argentina", "America/Santiago", "America/Sao_Paulo", "America/Montevideo", "America/Asuncion",
        "America/La_Paz", "America/Lima", "Africa/Johannesburg", "Africa/Maputo", "Africa/Harare", "Africa/Windhoek",
        "Indian/Mauritius", "Indian/Reunion", "Atlantic/Stanley",
    )

    /** Minutes after local midnight of sunrise and sunset on the day of [instant] in [zone]. */
    fun times(instant: Instant, zone: ZoneId): Pair<Int, Int> {
        val local = ZonedDateTime.ofInstant(instant, zone)
        val day = local.dayOfYear.toDouble()
        val south = southern.any { zone.id.startsWith(it) }
        val phi = (if (south) -LATITUDE else LATITUDE) * PI / 180
        val delta = -23.44 * PI / 180 * cos(2 * PI / 365 * (day + 10))
        val b = 2 * PI / 365 * (day - 81)
        val equation = 9.87 * sin(2 * b) - 7.53 * cos(b) - 1.5 * sin(b)
        val cosOmega = ((sin(-0.833 * PI / 180) - sin(phi) * sin(delta)) / (cos(phi) * cos(delta))).coerceIn(-1.0, 1.0)
        val halfDay = acos(cosOmega) * 180 / PI * 4
        // The middle of the time zone: its standard offset in degrees.
        val rules = zone.rules
        val offset = rules.getOffset(instant).totalSeconds / 60.0
        val standard = rules.getStandardOffset(instant).totalSeconds / 60.0
        val longitude = standard / 4
        val noon = 720 - 4 * longitude - equation + offset
        fun wrap(m: Double) = ((m.roundToInt() % 1440) + 1440) % 1440
        return wrap(noon - halfDay) to wrap(noon + halfDay)
    }

    /** [comfort] with today's sunset and sunrise as its window while the schedule follows the sun; else as it is. */
    fun schedule(comfort: EyeComfort, sunset: Boolean, instant: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): EyeComfort {
        if (!sunset || !comfort.scheduled) return comfort
        val (rise, set) = times(instant, zone)
        return comfort.copy(fromMinute = set, toMinute = rise)
    }
}
