// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.display

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

/** Flow 8 (`8:pick-schedule`): sunset-to-sunrise estimation and DisplaySettings coupling. */
class SunTimesTest {

    @Test
    fun computesReasonableNorthernAndSouthernSolsticeTimes() {
        // 21 June (day 172), UTC+0, northern hemisphere: long day (early sunrise, late sunset).
        val northSummer = SunTimes.compute(dayOfYear = 172, offsetMinutes = 0, dstMinutes = 0, southern = false)
        assertTrue("Expected sunrise before 05:30, got ${northSummer.sunrise}", northSummer.sunrise in 240..330)
        assertTrue("Expected sunset after 19:00, got ${northSummer.sunset}", northSummer.sunset in 1140..1260)

        // 21 June (day 172), UTC+0, southern hemisphere: short day (late sunrise, early sunset).
        val southWinter = SunTimes.compute(dayOfYear = 172, offsetMinutes = 0, dstMinutes = 0, southern = true)
        assertTrue("Expected southern winter sunrise after 07:00, got ${southWinter.sunrise}", southWinter.sunrise in 420..510)
        assertTrue("Expected southern winter sunset before 17:30, got ${southWinter.sunset}", southWinter.sunset in 960..1050)
    }

    @Test
    fun recognisesSouthernTimeZones() {
        assertTrue(SunTimes.isSouthern("Australia/Sydney"))
        assertTrue(SunTimes.isSouthern("Pacific/Auckland"))
        assertTrue(SunTimes.isSouthern("America/Argentina/Buenos_Aires"))
        assertFalse(SunTimes.isSouthern("Europe/Amsterdam"))
        assertFalse(SunTimes.isSouthern("America/New_York"))
    }

    @Test
    fun effectiveEyeComfortUsesSunsetToSunriseOnlyWhenScheduledAndEnabled() {
        val display = DisplaySettings(null) { PlainDisplayRules }
        val cal = Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
            set(2026, Calendar.DECEMBER, 21, 12, 0, 0)
        }
        val expectedSun = SunTimes.forCalendar(cal)

        // Unscheduled: fixed times stay even if eyeComfortSunset is toggled on.
        display.updateEyeComfort(EyeComfort(on = true, scheduled = false, fromMinute = 21 * 60, toMinute = 7 * 60))
        display.updateEyeComfortSunset(true)
        assertEquals(21 * 60, display.effectiveEyeComfort(cal).fromMinute)
        assertEquals(7 * 60, display.effectiveEyeComfort(cal).toMinute)

        // Scheduled + Sunset to sunrise: replaces from/to with today's sunset/sunrise.
        display.updateEyeComfort(EyeComfort(on = true, scheduled = true, fromMinute = 21 * 60, toMinute = 7 * 60))
        val effective = display.effectiveEyeComfort(cal)
        assertEquals(expectedSun.sunset, effective.fromMinute)
        assertEquals(expectedSun.sunrise, effective.toMinute)

        // Restore defaults resets sunset schedule to false.
        display.restoreDefaults()
        assertFalse(display.eyeComfortSunset)
    }
}
