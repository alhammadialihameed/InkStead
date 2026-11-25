// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.ink.InkRect
import org.inkstead.app.knowledge.Reminder
import org.inkstead.app.knowledge.TaskFilter
import org.inkstead.app.knowledge.TaskItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime

/** Dates, filters, missed reminders, Later and handwritten lines of flow 9. */
class TaskFlow9Test {
    private val today = LocalDate.of(2026, 10, 25)
    private fun md(date: LocalDate) = "${date.dayOfWeek.name.take(3).lowercase().replaceFirstChar { it.uppercase() }}, ${date.month.name.take(3).lowercase().replaceFirstChar { it.uppercase() }} ${date.dayOfMonth}"

    @Test
    fun datesAsMainWritesThem() {
        assertEquals("Today", TaskDates.dueLabel(today, today, "Today", "Tomorrow", ::md))
        assertEquals("Tomorrow", TaskDates.dueLabel(today.plusDays(1), today, "Today", "Tomorrow", ::md))
        assertEquals("Fri, Oct 23", TaskDates.dueLabel(LocalDate.of(2026, 10, 23), today, "Today", "Tomorrow", ::md))
        assertEquals("Tue, Oct 27", TaskDates.dueLabel(LocalDate.of(2026, 10, 27), today, "Today", "Tomorrow", ::md))
    }

    @Test
    fun reminderLabels() {
        val wd = { d: LocalDate -> d.dayOfWeek.name.take(3).lowercase().replaceFirstChar { it.uppercase() } }
        assertEquals("16:00", TaskDates.reminderLabel("2026-10-25 16:00", today, wd))
        assertEquals("9:00", TaskDates.reminderLabel("2026-10-25 09:00", today, wd))
        // On another day than the task's date: the weekday in front.
        assertEquals("Fri 19:00", TaskDates.reminderLabel("2026-10-30 19:00", LocalDate.of(2026, 10, 31), wd))
        assertEquals(null, TaskDates.reminderLabel("soon", today, wd))
    }

    @Test
    fun quickDays() {
        assertEquals(
            listOf(today, LocalDate.of(2026, 10, 26), LocalDate.of(2026, 10, 27), LocalDate.of(2026, 11, 2)),
            TaskDates.quickDays(today, DayOfWeek.MONDAY),
        )
        // On a Wednesday next week is the coming Monday.
        assertEquals(LocalDate.of(2026, 11, 2), TaskDates.quickDays(LocalDate.of(2026, 10, 28), DayOfWeek.MONDAY)[3])
    }

    @Test
    fun laterTimes() {
        val now = LocalDateTime.of(2026, 10, 25, 16, 0, 30)
        assertEquals(LocalDateTime.of(2026, 10, 25, 16, 10), TaskDates.laterTime(now, TaskDates.Later.Minutes10))
        assertEquals(LocalDateTime.of(2026, 10, 25, 17, 0), TaskDates.laterTime(now, TaskDates.Later.Hour1))
        assertEquals(LocalDateTime.of(2026, 10, 26, 9, 0), TaskDates.laterTime(now, TaskDates.Later.Tomorrow9))
        // Late at night, an hour later is tomorrow.
        assertEquals(LocalDateTime.of(2026, 10, 26, 0, 20), TaskDates.laterTime(LocalDateTime.of(2026, 10, 25, 23, 20), TaskDates.Later.Hour1))
        assertEquals("16:05", TaskDates.clock(LocalTime.of(16, 5)))
    }

    private fun r(id: String, at: Long) = Reminder(id, "t-$id", id, "", "a.md", 0, at)

    @Test
    fun missedReminders() {
        val list = listOf(r("a", 1_000), r("b", 5_000), r("c", 200_000), r("d", 500))
        // The first run has nothing to compare with.
        assertTrue(MissedReminders.pick(list, 0, 300_000, emptySet()).isEmpty())
        // Due since the last run, over a minute ago, not shown: oldest first.
        assertEquals(listOf("a", "b", "c"), MissedReminders.pick(list, 900, 300_000, emptySet()).map { it.id })
        assertEquals(listOf("b", "c"), MissedReminders.pick(list, 900, 300_000, setOf("a")).map { it.id })
        // Inside the last minute it still rings as usual.
        assertEquals(listOf("a", "b"), MissedReminders.pick(list, 900, 200_000 + MissedReminders.GRACE_MS, emptySet()).map { it.id })
        assertEquals(MissedReminders.Kind.Summary, MissedReminders.kind(listOf(list[0], list[1])))
        assertEquals(MissedReminders.Kind.One, MissedReminders.kind(listOf(list[0])))
        assertEquals(MissedReminders.Kind.None, MissedReminders.kind(emptyList()))
    }

    private fun task(id: String, source: String, path: String, priority: Int = 0, tags: List<String> = emptyList(), projects: List<String> = emptyList(), done: Boolean = false) =
        TaskItem(id = id, path = path, source = source, line = 0, text = id, priority = priority, tags = tags, projects = projects, done = done)

    @Test
    fun filterMenus() {
        val a = task("a", "notebook", "School/Physics lab.ink", priority = 2, tags = listOf("physics"))
        val b = task("b", "markdown", "School/The pendulum.md", priority = 3, tags = listOf("lab"))
        val c = task("c", "todotxt", "todo.txt", projects = listOf("Arabic"))
        val d = task("d", "markdown", "Home/Chores.md", priority = 5, done = true)
        val all = listOf(a, b, c, d)
        assertEquals(listOf("School", "Home").sorted(), TaskFilters.folders(all))
        assertEquals(listOf("#lab", "#physics", "+Arabic"), TaskFilters.tagKeys(all))
        assertEquals(listOf(a, c), all.filter { TaskFilters.matches(it, TaskFilter(), listOf("notebook", "todotxt")) })
        val tags = TaskFilters.toggleTag(TaskFilters.toggleTag(TaskFilter(), "#lab"), "+Arabic")
        assertEquals(listOf(b, c), all.filter { TaskFilters.matches(it, tags, emptyList()) })
        var p = TaskFilters.toggle(TaskFilter(), TaskFilters.Band.High)
        assertEquals(listOf(1, 2), p.priorities)
        p = TaskFilters.toggle(p, TaskFilters.Band.None)
        assertEquals(listOf(a, c), all.filter { TaskFilters.matches(it, p, emptyList()) })
        assertEquals(listOf(TaskFilters.Band.High, TaskFilters.Band.None), TaskFilters.bands(p))
        assertEquals(listOf(0), TaskFilters.toggle(p, TaskFilters.Band.High).priorities)
        // Done tasks only with Show done.
        assertFalse(TaskFilters.matches(d, TaskFilter(), emptyList()))
        assertTrue(TaskFilters.matches(d, TaskFilter(includeDone = true, priorities = listOf(4, 5)), emptyList()))
        assertFalse(TaskFilters.active(TaskFilter(includeDone = true), emptyList()))
        assertTrue(TaskFilters.active(TaskFilter(), listOf("todotxt")))
        assertEquals("Tag", TaskFilters.chipLabel(emptyList(), "Tag", { it }, { "$it tags" }))
        assertEquals("From Notebooks", TaskFilters.chipLabel(listOf("Notebooks"), "All sources", { "From $it" }, { "$it sources" }))
        assertEquals("2 tags", TaskFilters.chipLabel(listOf("#lab", "+Arabic"), "Tag", { it }, { "$it tags" }))
        // What a filter menu chip shows once set, as on HarmonyOS: "Priority: High", then "Priority: High, +1".
        val one = { n: String, v: String -> "$n: $v" }
        val more = { s: String, k: Int -> "$s, +$k" }
        assertEquals(null, TaskFilters.shown("Priority", emptyList(), one, more))
        assertEquals("Priority: High", TaskFilters.shown("Priority", listOf("High"), one, more))
        assertEquals("Priority: High, +1", TaskFilters.shown("Priority", listOf("High", "Low"), one, more))
    }

    @Test
    fun oldSavedViewsKeepTheirSource() {
        val old = """[{"name":"Errands","folders":[],"tags":["home"],"projects":[],"contexts":["store"],"priorities":[],"includeDone":false,"query":"","source":"todotxt"}]"""
        val v = TaskGroups.decode(old).single()
        assertEquals(listOf("todotxt"), v.sources)
        assertEquals("bookmark", v.icon)
        assertEquals(listOf("#home", "@store"), TaskFilters.pickedTags(v.filter))
    }

    @Test
    fun taskText() {
        val t = TaskItem(id = "x", path = "School/The pendulum.md", source = "markdown", line = 19, text = "Compare the results with [[Lab 3: springs]] #lab")
        assertEquals("Compare the results with Lab 3: springs", TaskDisplay.text(t))
        assertEquals("Read the paper", TaskDisplay.text(t.copy(text = "Read [the paper](https://x.org) #reading")))
        assertEquals("See it", TaskDisplay.text(t.copy(text = "See [[Notes/Other|it]]")))
        assertEquals("#lab", TaskDisplay.text(t.copy(text = "#lab")))
        val todo = t.copy(source = "todotxt", text = "Review Arabic vocabulary +Arabic @desk", projects = listOf("Arabic"), contexts = listOf("desk"))
        assertEquals("Review Arabic vocabulary", TaskDisplay.text(todo))
        assertEquals(listOf("+Arabic", "@desk"), TaskDisplay.extras(todo))
        assertEquals("The pendulum", TaskDisplay.fileName(t.path))
        assertEquals("School", TaskDisplay.folderName(t.path))
        assertEquals(20, TaskDisplay.lineNumber(t.line))
    }

    @Test
    fun handwrittenLine() {
        val box = InkRect(100f, 400f, 20f, 20f)
        val strokes = listOf(
            InkRect(130f, 398f, 60f, 26f), // the words beside the box
            InkRect(200f, 402f, 40f, 18f), // more words
            InkRect(130f, 460f, 60f, 26f), // the next line
            InkRect(20f, 400f, 60f, 20f), // before the box
            InkRect(900f, 400f, 60f, 20f), // too far away
        )
        assertEquals(listOf(0, 1), TaskInk.lineStrokes(box, strokes))
        assertEquals(listOf(3), TaskInk.lineStrokes(box, strokes, rtl = true))
    }
}
