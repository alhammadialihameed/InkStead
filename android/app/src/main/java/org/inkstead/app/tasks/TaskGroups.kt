// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.knowledge.TaskFilter
import org.inkstead.app.knowledge.TaskItem
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

/** The groups of the Tasks overview (LRN-01), in order. */
enum class TaskGroup { Overdue, Today, Next7Days, Later, NoDate, Done }

object TaskGroups {
    /** The date a task is planned for: due, else scheduled, else start. */
    fun dateOf(task: TaskItem): LocalDate? =
        (task.due ?: task.scheduled ?: task.start)?.let { runCatching { LocalDate.parse(it.take(10)) }.getOrNull() }

    fun groupOf(task: TaskItem, today: LocalDate): TaskGroup {
        if (task.done) return TaskGroup.Done
        val date = dateOf(task) ?: return TaskGroup.NoDate
        return when {
            date.isBefore(today) -> TaskGroup.Overdue
            date == today -> TaskGroup.Today
            !date.isAfter(today.plusDays(7)) -> TaskGroup.Next7Days
            else -> TaskGroup.Later
        }
    }

    /** Tasks by group, each group sorted by date, then priority (1 first, none last), then text. */
    fun group(tasks: List<TaskItem>, today: LocalDate, byPriority: Boolean = false): List<Pair<TaskGroup, List<TaskItem>>> {
        val byGroup = tasks.groupBy { groupOf(it, today) }
        val byDate = compareBy<TaskItem>({ dateOf(it) ?: LocalDate.MAX }, { if (it.priority == 0) 9 else it.priority }, { it.text.lowercase() })
        // Flow 9: "Sorted by priority" puts the priority before the date inside a group.
        val order = if (byPriority) compareBy<TaskItem> { if (it.priority == 0) 9 else it.priority }.then(byDate) else byDate
        return TaskGroup.entries.mapNotNull { g -> byGroup[g]?.sortedWith(order)?.let { g to it } }
    }

    /** Where a task comes from, for the source filter: "markdown", "todotxt" or "notebook". */
    fun sources(tasks: List<TaskItem>): List<String> = tasks.map { it.source }.distinct().sorted()

    /** The top-level folders the tasks live in ("" for the library root). */
    fun folders(tasks: List<TaskItem>): List<String> =
        tasks.map { it.path.substringBefore('/', "") }.distinct().sorted()

    fun tags(tasks: List<TaskItem>): List<String> = tasks.flatMap { it.tags }.distinct().sorted()

    /** A saved view: its name and filter, as JSON for the local settings. */
    data class SavedView(val name: String, val filter: TaskFilter, val source: String? = null)

    fun encode(views: List<SavedView>): String = JSONArray().apply {
        views.forEach { v ->
            put(
                JSONObject()
                    .put("name", v.name)
                    .put("folders", JSONArray(v.filter.folders))
                    .put("tags", JSONArray(v.filter.tags))
                    .put("projects", JSONArray(v.filter.projects))
                    .put("contexts", JSONArray(v.filter.contexts))
                    .put("priorities", JSONArray(v.filter.priorities))
                    .put("includeDone", v.filter.includeDone)
                    .put("query", v.filter.query)
                    .put("source", v.source ?: ""),
            )
        }
    }.toString()

    fun decode(json: String): List<SavedView> = runCatching {
        val a = JSONArray(json)
        (0 until a.length()).map { i ->
            val o = a.getJSONObject(i)
            fun strings(key: String) = o.optJSONArray(key)?.let { arr -> (0 until arr.length()).map { arr.getString(it) } }.orEmpty()
            SavedView(
                name = o.getString("name"),
                filter = TaskFilter(
                    folders = strings("folders"),
                    tags = strings("tags"),
                    projects = strings("projects"),
                    contexts = strings("contexts"),
                    priorities = o.optJSONArray("priorities")?.let { arr -> (0 until arr.length()).map { arr.getInt(it) } }.orEmpty(),
                    includeDone = o.optBoolean("includeDone"),
                    query = o.optString("query"),
                ),
                source = o.optString("source").ifEmpty { null },
            )
        }
    }.getOrDefault(emptyList())
}
