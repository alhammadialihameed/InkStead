// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.knowledge.TaskFields
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TaskLineTest {
    @Test
    fun readsTasksEmoji() {
        val p = TaskLine.parse("- [ ] Hand in biology report ⏫ 📅 2026-10-31 (@2026-10-30 19:00)")!!
        assertEquals("Hand in biology report", p.text)
        assertEquals(2, p.fields.priority)
        assertEquals("2026-10-31", p.fields.due)
        assertEquals("2026-10-30 19:00", p.fields.reminder)
        assertEquals(false, p.done)
    }

    @Test
    fun readsRecurrenceAndDone() {
        val p = TaskLine.parse("  - [x] Water the plants 🔁 every week 📅 2026-10-27 ✅ 2026-10-27")!!
        assertEquals("every week", p.fields.recurrence)
        assertEquals("2026-10-27", p.doneDate)
        assertEquals(true, p.done)
        assertEquals("  - [x] ", p.prefix)
    }

    @Test
    fun readsDataviewFields() {
        val p = TaskLine.parse("- [ ] Call [due:: 2026-11-02] [repeat:: every month] [priority:: low]")!!
        assertEquals("Call", p.text)
        assertEquals("2026-11-02", p.fields.due)
        assertEquals("every month", p.fields.recurrence)
        assertEquals(4, p.fields.priority)
    }

    @Test
    fun reminderWithZone() {
        val p = TaskLine.parse("- [ ] Flight (@2026-10-30 09:00 Europe/Amsterdam)")!!
        assertEquals("2026-10-30 09:00 Europe/Amsterdam", p.fields.reminder)
    }

    @Test
    fun writesInTheTasksOrder() {
        val p = TaskLine.parse("- [ ] Compare the results with Lab 3")!!
        val line = TaskLine.write(p, TaskFields(due = "2026-10-27", reminder = "2026-10-27 09:00", priority = 4))
        assertEquals("- [ ] Compare the results with Lab 3 🔽 📅 2026-10-27 (@2026-10-27 09:00)", line)
    }

    @Test
    fun roundTripsEveryPriority() {
        for (priority in 0..5) {
            val p = TaskLine.parse("- [ ] Thing")!!
            val written = TaskLine.write(p, TaskFields(due = "2026-01-02", recurrence = "every day", priority = priority))
            val again = TaskLine.parse(written)!!
            assertEquals(priority, again.fields.priority)
            assertEquals("every day", again.fields.recurrence)
            assertEquals("Thing", again.text)
            assertEquals(written, TaskLine.write(again, again.fields))
        }
    }

    @Test
    fun dataviewRoundTrip() {
        val p = TaskLine.parse("- [ ] Thing")!!
        val written = TaskLine.write(p, TaskFields(due = "2026-01-02", scheduled = "2026-01-01", priority = 1), dataview = true)
        assertEquals("- [ ] Thing [priority:: highest] [scheduled:: 2026-01-01] [due:: 2026-01-02]", written)
        assertEquals(TaskFields(due = "2026-01-02", scheduled = "2026-01-01", priority = 1), TaskLine.parse(written)!!.fields)
    }

    @Test
    fun checkingAddsTheDoneDate() {
        assertEquals("- [x] Call the dentist ✅ 2026-10-24", TaskLine.setDone("- [ ] Call the dentist", true, "2026-10-24"))
        assertEquals("- [ ] Call the dentist", TaskLine.setDone("- [x] Call the dentist ✅ 2026-10-24", false, "2026-10-25"))
        assertNull(TaskLine.parse("Just text"))
    }
}
