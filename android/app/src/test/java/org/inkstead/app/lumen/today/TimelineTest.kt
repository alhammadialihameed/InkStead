// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.today

import java.time.LocalDate
import java.time.ZoneId
import org.inkstead.app.knowledge.AgendaItem
import org.inkstead.app.planner.PlannerEvent
import org.junit.Assert.*
import org.junit.Test

class TimelineTest {
    @Test fun timedEntriesFromBothSourcesKeepTheirOrderAndOwner() {
        val zone = ZoneId.of("Europe/Brussels")
        val date = LocalDate.of(2026, 3, 29)
        val start = date.atTime(11, 0).atZone(zone).toInstant().toEpochMilli()
        val events = listOf(PlannerEvent(1, "Lunch", start, start + 3600000, false),
            PlannerEvent(2, "Holiday", start, start, true))
        val notes = listOf("15:00", "9:00").map { AgendaItem(date.toString(), it, null, "$it Lab", "calendar", "calendar.txt", 1) }
        val rows = timeline(notes, events, date, zone)
        assertEquals(listOf("Holiday", "Lab", "Lunch", "Lab"), rows.map { it.title })
        assertEquals("12:00", rows[2].end)
        assertSame(notes.last(), rows[1].note)
        assertSame(events.first(), rows[2].event)
    }
}
