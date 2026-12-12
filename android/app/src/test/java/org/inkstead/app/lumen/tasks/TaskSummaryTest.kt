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
}
