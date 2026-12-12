// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import java.time.LocalDate
import org.inkstead.app.knowledge.TaskItem
import org.junit.Assert.assertEquals
import org.junit.Test

class TaskSummaryTest {
    private val today = LocalDate.of(2026, 12, 12)
    private val task = TaskItem("id", "todo.txt", "todotxt", 0, text = "Read")

    @Test fun boardCountsOnlyOpenWorkOutsideDone() {
        val tasks = listOf(task, task.copy(priority = 3, due = today.toString()),
            task.copy(scheduled = today.minusDays(1).toString()), task.copy(start = today.plusDays(9).toString()),
            task.copy(done = true, priority = 1, due = today.toString()))
        assertEquals(listOf(2, 1, 1, 4, 1), TaskSummary.entries.map { tile -> tasks.count { tile.includes(it, today) } })
    }

    @Test fun unscheduledFlagBelongsToFlaggedAndAll() {
        assertEquals(listOf(TaskSummary.Flagged, TaskSummary.All), TaskSummary.entries.filter { it.includes(task.copy(priority = 5), today) })
    }

    @Test fun restoredSelectionResolvesOnlyAgainstCurrentVisibleRows() {
        val edited = task.copy(priority = 1)
        assertEquals(edited, visibleTask(task.id, listOf(edited)))
        assertEquals(null, visibleTask(task.id, null))
        assertEquals(null, visibleTask(task.id, emptyList()))
        assertEquals(null, visibleTask(task.id, listOf(task.copy(id = "other"))))
    }

    @Test fun weekCountsMatchOpenDayFilterAcrossYearBoundary() {
        val date = LocalDate.of(2027, 1, 1)
        val day = date.toString()
        val tasks = listOf(task, task.copy(due = day), task.copy(scheduled = day), task.copy(start = day),
            task.copy(due = day, done = true), task.copy(due = "bad"), task.copy(due = "2026-12-27"),
            task.copy(due = "2027-01-03", scheduled = day), task.copy(due = "2027-01-04"))
        val week = taskWeek(date, java.util.Locale.UK, tasks)
        assertEquals(LocalDate.of(2026, 12, 28), week.keys.first())
        assertEquals(listOf(0, 0, 0, 0, 3, 0, 1), week.values.toList())
        week.forEach { (d, count) -> assertEquals(count, tasks.count(TaskShortcut.Day(d)::includes)) }
        assertEquals(listOf(1, 0, 0, 0, 0, 3, 0), taskWeek(date, java.util.Locale.US, tasks).values.toList())
    }

    @Test fun remindersOnlyIncludeOpenTasksWithAReminder() {
        val reminder = task.copy(reminder = "2026-12-12T10:00")
        assertEquals(listOf(reminder), listOf(task, task.copy(reminder = ""), reminder, reminder.copy(done = true))
            .filter(TaskShortcut.Reminders::includes))
    }
}
