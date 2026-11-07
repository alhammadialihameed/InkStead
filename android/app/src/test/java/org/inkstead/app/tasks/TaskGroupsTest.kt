// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.knowledge.TaskFilter
import org.inkstead.app.knowledge.TaskItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class TaskGroupsTest {
    private val today = LocalDate.of(2026, 10, 27)

    private fun task(text: String, due: String? = null, scheduled: String? = null, done: Boolean = false, priority: Int = 0, path: String = "Notes/a.md") =
        TaskItem(id = text, path = path, source = "markdown", line = 0, text = text, done = done, due = due, scheduled = scheduled, priority = priority)

    @Test
    fun groupsByDate() {
        assertEquals(TaskGroup.Overdue, TaskGroups.groupOf(task("a", due = "2026-10-26"), today))
        assertEquals(TaskGroup.Today, TaskGroups.groupOf(task("a", due = "2026-10-27"), today))
        assertEquals(TaskGroup.Next7Days, TaskGroups.groupOf(task("a", due = "2026-11-03"), today))
        assertEquals(TaskGroup.Later, TaskGroups.groupOf(task("a", due = "2026-11-04"), today))
        assertEquals(TaskGroup.NoDate, TaskGroups.groupOf(task("a"), today))
        assertEquals(TaskGroup.Done, TaskGroups.groupOf(task("a", due = "2026-10-01", done = true), today))
    }

    @Test
    fun dueWinsOverScheduledAndBadDatesHaveNone() {
        assertEquals(LocalDate.of(2026, 10, 30), TaskGroups.dateOf(task("a", due = "2026-10-30", scheduled = "2026-10-28")))
        assertEquals(LocalDate.of(2026, 10, 28), TaskGroups.dateOf(task("a", scheduled = "2026-10-28 09:00")))
        assertNull(TaskGroups.dateOf(task("a", due = "soon")))
    }

    @Test
    fun sortsByDateThenPriorityThenText() {
        val groups = TaskGroups.group(
            listOf(
                task("b", due = "2026-10-27"),
                task("a", due = "2026-10-27"),
                task("high", due = "2026-10-27", priority = 1),
                task("old", due = "2026-10-20"),
            ),
            today,
        )
        assertEquals(listOf(TaskGroup.Overdue, TaskGroup.Today), groups.map { it.first })
        assertEquals(listOf("high", "a", "b"), groups[1].second.map { it.text })
    }

    @Test
    fun topLevelFolders() {
        val tasks = listOf(task("a", path = "Work/x.md"), task("b", path = "todo.txt"), task("c", path = "Work/y/z.md"))
        assertEquals(listOf("", "Work"), TaskGroups.folders(tasks))
    }

    @Test
    fun savedViewsRoundTrip() {
        val views = listOf(
            TaskGroups.SavedView("Work", TaskFilter(folders = listOf("Work"), tags = listOf("#urgent"), priorities = listOf(1, 2), query = "call \"Sam\"")),
            TaskGroups.SavedView("All", TaskFilter(includeDone = true), sources = listOf("todotxt", "notebook"), icon = "flag"),
        )
        assertEquals(views, TaskGroups.decode(TaskGroups.encode(views)))
    }

    @Test
    fun brokenSavedViewsAreEmpty() {
        assertTrue(TaskGroups.decode("not json").isEmpty())
        assertTrue(TaskGroups.decode("[]").isEmpty())
    }
}
