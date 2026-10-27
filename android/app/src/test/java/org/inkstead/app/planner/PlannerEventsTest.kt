// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.planner

import org.inkstead.app.ink.DaySlot
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.inkstead.app.knowledge.AgendaItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale

class PlannerEventsTest {
    private val zone = ZoneId.of("Europe/Amsterdam")

    private fun at(date: String, hour: Int, minute: Int = 0) =
        LocalDate.parse(date).atTime(hour, minute).atZone(zone).toInstant().toEpochMilli()

    @Test
    fun aDayPageLaysEventsOnTheTimeline() {
        val slot = DaySlot("2027-03-10", InkRect(40f, 100f, 500f, 600f))
        val events = listOf(
            PlannerEvent(1, "Lab", at("2027-03-10", 9, 30), at("2027-03-10", 11), false),
            PlannerEvent(2, "Holiday", at("2027-03-10", 0), at("2027-03-11", 0), true),
            PlannerEvent(3, "Other day", at("2027-03-12", 9), at("2027-03-12", 10), false),
        )
        val boxes = PlannerEvents.place(events, listOf(slot), zone, timeline = true)
        assertEquals(listOf("Holiday", "09:30 Lab"), boxes.map { it.label })
        val lab = boxes[1].rect
        assertEquals(100f + 150f / 900f * 600f, lab.y, 0.5f)
        assertEquals(60f, lab.height, 0.5f)
    }

    @Test
    fun weekPagesStackEventsPerDay() {
        val slots = (8..14).map { DaySlot("2027-03-%02d".format(it), InkRect(40f + (it - 8) * 70f, 100f, 70f, 120f)) }
        val events = listOf(PlannerEvent(1, "Trip", at("2027-03-09", 8), at("2027-03-11", 18), false))
        val boxes = PlannerEvents.place(events, slots, zone, timeline = false)
        assertEquals(3, boxes.size)
    }

    @Test
    fun rangesAndTodayKeys() {
        val (from, to) = PlannerEvents.range("2027-W10", zone)!!
        assertEquals(at("2027-03-08", 0), from)
        assertEquals(at("2027-03-15", 0), to)
        assertNotNull(PlannerEvents.range("2027-03", zone))
        assertEquals(listOf("2027-03-10", "2027-W10", "2027-03", "2027"), PlannerEvents.todayKeys(LocalDate.parse("2027-03-10")))
    }

    @Test
    fun putOnPageWritesATextBox() {
        val box = EventBox(PlannerEvent(1, "Lab", 0, 0, false), InkRect(10f, 20f, 100f, 14f), "09:30 Lab")
        val m = Json.obj(PlannerEvents.textBoxJson(box))
        assertEquals("text", m["type"])
        assertEquals("09:30 Lab", m["md"])
    }

    @Test
    fun defaultsFollowTheRegion() {
        assertEquals("sunday", PlannerDefaults.weekStart(Locale.US))
        assertEquals("monday", PlannerDefaults.weekStart(Locale.forLanguageTag("nl-NL")))
        assertEquals("ar", PlannerDefaults.language(Locale.forLanguageTag("ar-IQ")))
        assertEquals("2027-09-01" to "2028-08-31", PlannerDefaults.period("2027-09", 12))
    }

    @Test
    fun aStubPlannerHasLinkedPagesForEveryDay() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val canvasLib = StubCanvas.library(lib)!!
        val spec = PlannerDefaults.spec("2027", 2027, Locale.UK)
        val started = System.nanoTime()
        val item = canvasLib.createPlanner("", spec)
        val ms = (System.nanoTime() - started) / 1_000_000
        val nb = lib.openNotebook(item.notebookId!!)
        val canvasNb = StubCanvas.notebook(nb)!!
        val pages = canvasNb.pages()
        assertTrue("pages: ${pages.size}", pages.size in 420..460)
        assertTrue("took $ms ms", ms < 5000)
        val day = canvasNb.plannerPage("2027-03-10")!!
        val art = canvasNb.templateArt(day)!!
        assertTrue(art.hotspots.isNotEmpty())
        assertTrue(art.hotspots.all { h -> pages.any { it.id == h.pageId } })
    }

    @Test
    fun agendaItemsBecomeEventsOnTheirDay() {
        val items = listOf(
            AgendaItem(date = "2027-03-10", start = "09:00", end = "10:30", title = "Lecture", source = "calendar", path = "calendar.txt", line = 3),
            AgendaItem(date = "2027-03-10", start = "14:00", title = "Call", source = "markdown", path = "Plan.md", line = 1),
            AgendaItem(date = "2027-03-11", title = "Essay due", source = "markdown", path = "Plan.md", line = 2),
            AgendaItem(date = "not a date", title = "Broken", source = "calendar", path = "calendar.txt", line = 9),
        )
        val events = AgendaEvents.of(items, zone)
        assertEquals(3, events.size)
        assertEquals(at("2027-03-10", 9), events[0].startMs)
        assertEquals(at("2027-03-10", 10, 30), events[0].endMs)
        assertEquals(at("2027-03-10", 14, 30), events[1].endMs)
        assertTrue(events[2].allDay)
        assertTrue(events.all { it.id < 0 })
        val week = PlannerEvents.range("2027-W10", zone)!!
        assertEquals("2027-03-08" to "2027-03-14", AgendaEvents.dates(week, zone))
    }
}
