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

    fun groupOf(task: TaskItem, today: LocalDate): TaskGroup = groupOf(task.done, dateOf(task), today)

    private fun groupOf(done: Boolean, date: LocalDate?, today: LocalDate): TaskGroup {
        if (done) return TaskGroup.Done
        if (date == null) return TaskGroup.NoDate
        return when {
            date.isBefore(today) -> TaskGroup.Overdue
            date == today -> TaskGroup.Today
            !date.isAfter(today.plusDays(7)) -> TaskGroup.Next7Days
            else -> TaskGroup.Later
        }
    }

    /** Tasks by group, each group sorted by date, then priority (1 first, none last), then text. */
    fun group(tasks: List<TaskItem>, today: LocalDate, byPriority: Boolean = false): List<Pair<TaskGroup, List<TaskItem>>> {
        // A sort compares each row many times. Parse the date and fold the title once per row.
        class Row(val item: TaskItem) {
            val date = dateOf(item)
            val priority = if (item.priority == 0) 9 else item.priority
            val title = item.text.lowercase()
        }
        val byGroup = tasks.asSequence().map(::Row).groupBy { groupOf(it.item.done, it.date, today) }
        val byDate = compareBy<Row>({ it.date ?: LocalDate.MAX }, { it.priority }, { it.title })
        val order = if (byPriority) compareBy<Row> { it.priority }.then(byDate) else byDate
        return TaskGroup.entries.mapNotNull { group ->
            byGroup[group]?.sortedWith(order)?.let { rows -> group to rows.map { it.item } }
        }
    }

    /** Where a task comes from, for the source filter: "markdown", "todotxt" or "notebook". */
    fun sources(tasks: List<TaskItem>): List<String> = tasks.map { it.source }.distinct().sorted()

    /** The top-level folders the tasks live in ("" for the library root). */
    fun folders(tasks: List<TaskItem>): List<String> =
        tasks.map { it.path.substringBefore('/', "") }.distinct().sorted()

    fun tags(tasks: List<TaskItem>): List<String> = tasks.flatMap { it.tags }.distinct().sorted()

    /**
     * A saved view (flow 9): its name, filter, the sources it shows (all when empty) and the
     * icon beside it under Tasks in the sidebar; as JSON for the local settings.
     */
    data class SavedView(
        val name: String,
        val filter: TaskFilter,
        val sources: List<String> = emptyList(),
        val icon: String = ICONS[0],
        val scope: String? = null,
    )

    /** The icons a saved view can have, as Main's Save view offers them. */
    val ICONS = listOf("bookmark", "flag", "pen", "home", "book")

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
                    .put("sources", JSONArray(v.sources))
                    .put("icon", v.icon)
                    .put("scope", v.scope),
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
                // Views saved before flow 9b kept one source.
                sources = strings("sources").ifEmpty { listOfNotNull(o.optString("source").ifEmpty { null }) },
                scope = o.optString("scope").ifBlank { null },
                icon = o.optString("icon").takeIf { it in ICONS } ?: ICONS[0],
            )
        }
    }.getOrDefault(emptyList())
}
