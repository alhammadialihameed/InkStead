// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.display

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneId

/** Owner-kept rows, flow 8: Eye comfort's sunset to sunrise, from the time zone alone. */
class SunTimesTest {
    private val amsterdam = ZoneId.of("Europe/Amsterdam")
    private val sydney = ZoneId.of("Australia/Sydney")

    private fun daylight(at: String, zone: ZoneId): Int = SunTimes.times(Instant.parse(at), zone).let { (rise, set) -> set - rise }

    @Test
    fun summerDaysAreLongerAndTheSouthIsMirrored() {
        assertTrue(daylight("2026-06-21T12:00:00Z", amsterdam) > daylight("2026-12-21T12:00:00Z", amsterdam))
        assertTrue(daylight("2026-12-21T02:00:00Z", sydney) > daylight("2026-06-21T02:00:00Z", sydney))
        // Amsterdam in June: up before 6, down after 20 (summer time), within the estimate's quarter hour.
        val (rise, set) = SunTimes.times(Instant.parse("2026-06-21T12:00:00Z"), amsterdam)
        assertTrue("sunrise $rise", rise in 4 * 60 + 45..6 * 60)
        assertTrue("sunset $set", set in 20 * 60..22 * 60)
    }

    @Test
    fun theWindowFollowsTheSunOnlyWhenAsked() {
        val comfort = EyeComfort(on = true, scheduled = true, fromMinute = 21 * 60, toMinute = 7 * 60)
        val at = Instant.parse("2026-06-21T12:00:00Z")
        assertEquals(comfort, SunTimes.schedule(comfort, sunset = false, instant = at, zone = amsterdam))
        val (rise, set) = SunTimes.times(at, amsterdam)
        assertEquals(comfort.copy(fromMinute = set, toMinute = rise), SunTimes.schedule(comfort, sunset = true, instant = at, zone = amsterdam))
        // Not scheduled: nothing to move.
        assertEquals(comfort.copy(scheduled = false), SunTimes.schedule(comfort.copy(scheduled = false), sunset = true, instant = at, zone = amsterdam))
    }
}
