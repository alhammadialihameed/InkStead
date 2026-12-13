// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import java.time.LocalDate
import org.inkstead.app.knowledge.TaskItem

/** Relative views follow the current day. A week selection stays on its specific date. */
internal data class TaskScope(val summary: TaskSummary? = null, val shortcut: TaskShortcut? = null) {
    val key: String? get() = when (shortcut) {
        is TaskShortcut.Day -> shortcut.date.toString()
        TaskShortcut.Reminders -> "Reminders"
        null -> summary?.name
    }

    fun includes(task: TaskItem, today: LocalDate, includeDone: Boolean) =
        shortcut?.includes(task) ?: summary?.includes(task, today) ?: (includeDone || !task.done)

    companion object {
        fun from(key: String?): TaskScope {
            if (key == "Reminders") return TaskScope(shortcut = TaskShortcut.Reminders)
            TaskSummary.entries.firstOrNull { it.name == key }?.let { return TaskScope(it) }
            val day = key?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
            return TaskScope(shortcut = day?.let { TaskShortcut.Day(it) })
        }
    }
}
