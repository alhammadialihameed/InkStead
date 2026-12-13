// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import java.io.File
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenTasksModelTest {
    @After
    fun reset() {
        LumenFlags.allForThisRun = false
        LumenFlags.onForThisRun = emptySet()
    }

    @Test
    fun tasksCanBeEnabledAloneOrWithAllAreas() {
        val flags = LumenFlags({ "false" }, { _, _ -> }, debugBuild = true)
        assertFalse(flags.tasks)
        assertEquals("lumen.tasks", LumenArea.Tasks.key)
        LumenFlags.onForThisRun = LumenFlags.areasIn("tasks")
        assertTrue(flags.tasks)
        assertFalse(flags.today)
        LumenFlags.onForThisRun = emptySet()
        LumenFlags.allForThisRun = true
        assertTrue(flags.tasks)
    }

    @Test
    fun isolateOnlyTheTimeOrRangeAfterTheWeekday() {
        assertEquals("الأحد \u20669:٠٥\u2069", reminderText("الأحد 9:٠٥"))
        assertEquals("\u206609:30–10:15\u2069", reminderText("09:30–10:15"))
        assertEquals("Tomorrow", reminderText("Tomorrow"))
    }

    @Test
    fun fileAndLineAreReadBeforeTheFolder() {
        assertEquals("Biology, line 7 · \u2068Quizzes\u2069", taskSource("Biology, line 7", "Quizzes"))
        assertEquals("todo.txt, line 2", taskSource("todo.txt, line 2", ""))
    }

    @Test
    fun presentationLeavesStorageSchedulingAndKeysToTheHost() {
        val source = File("src/main/java/org/inkstead/app/lumen/tasks/LumenTasks.kt").readText()
        for (api in listOf(
            "InkRepository", "KnowledgeSettings", "TaskViews", "todoAdd(", ".know {", "setTaskDone(", "setTaskFields(",
            "Reminders.", "AlarmManager", "WorkManager", "PendingIntent", "NotificationManager", "SecretStore",
            "KeyStore", "KeyGenerator", "java.io.", "java.nio.file", "SharedPreferences", "SQLite", "androidx.room",
        )) assertFalse(api, api in source)
    }
}
