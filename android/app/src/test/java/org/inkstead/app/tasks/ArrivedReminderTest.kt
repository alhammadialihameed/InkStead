// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.knowledge.KnowledgeLibrary
import org.inkstead.app.knowledge.Reminder
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.tasks.ArrivedReminder.Asked
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.lang.reflect.Proxy

/** Any app can send a reminder's open intent, so its bar shows only what the library says, and writes only there. */
class ArrivedReminderTest {
    private val task = TaskItem("t1", "Week.md", "markdown", 4, text = "Hand in the report")
    private val reminder = Reminder("r1", "t1", "Hand in the report", "Week", "Week.md", 4, 5_000L)

    /** A library with only these tasks and reminders. */
    private fun library(tasks: List<TaskItem> = listOf(task), reminders: List<Reminder> = listOf(reminder)): KnowledgeLibrary =
        Proxy.newProxyInstance(javaClass.classLoader, arrayOf(KnowledgeLibrary::class.java)) { _, method, args ->
            when (method.name) {
                "tasks" -> tasks
                "reminders" -> reminders.filter { it.fireAtMs >= args[0] as Long }
                else -> error("not used: ${method.name}")
            }
        } as KnowledgeLibrary

    @Test
    fun theBarComesFromTheLibrary() {
        val arrival = ArrivedReminder.arrivalFor(library(), Asked("t1", 5_000L), "Week.md")!!
        assertEquals("t1", arrival.task)
        assertEquals("Hand in the report", arrival.title)
        assertEquals("Week.md", arrival.path)
        assertEquals(4, arrival.line)
        assertEquals(5_000L, arrival.atMs)
    }

    @Test
    fun anUnknownTaskOrAnotherItemShowsNothing() {
        assertNull(ArrivedReminder.arrivalFor(library(), Asked("made-up", 5_000L), "Week.md"))
        assertNull(ArrivedReminder.arrivalFor(library(), Asked("t1", 5_000L), "Other.md"))
        // A task that isn't in a file is not an item to open.
        assertNull(ArrivedReminder.arrivalFor(library(listOf(task.copy(path = ""))), Asked("t1", 5_000L), ""))
    }

    @Test
    fun aTimeTheLibraryDoesNotHaveIsNotShown() {
        assertEquals(0L, ArrivedReminder.arrivalFor(library(), Asked("t1", 4_000L), "Week.md")!!.atMs)
        // Another task's reminder at that time doesn't count.
        val other = reminder.copy(taskId = "t2")
        assertEquals(0L, ArrivedReminder.arrivalFor(library(reminders = listOf(other)), Asked("t1", 5_000L), "Week.md")!!.atMs)
    }

    @Test
    fun doneAndLaterCheckTheTaskAgain() {
        val arrival = ArrivedReminder.arrivalFor(library(), Asked("t1", 5_000L), "Week.md")!!
        assertTrue(ArrivedReminder.mayWrite(library(), arrival, appLocked = false))
        assertFalse(ArrivedReminder.mayWrite(library(), arrival, appLocked = true))
        assertFalse(ArrivedReminder.mayWrite(library(tasks = emptyList()), arrival, appLocked = false))
        assertFalse(ArrivedReminder.mayWrite(library(listOf(task.copy(path = "Moved.md"))), arrival, appLocked = false))
    }
}
