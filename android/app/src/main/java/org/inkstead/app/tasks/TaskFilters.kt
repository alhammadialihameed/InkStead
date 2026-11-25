// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.knowledge.TaskFilter
import org.inkstead.app.knowledge.TaskItem

/**
 * The filter chips of the Tasks overview (flow 9, Filters A1): sources, folders, tags (with
 * todo.txt projects and contexts) and priority, each a menu where several can be ticked, with the
 * number of open tasks beside each choice. The list filters on the app side, so the counts and
 * the list always agree.
 */
object TaskFilters {
    /** The sources in the menu's order: notebooks, notes, todo.txt. */
    val sources = listOf("notebook", "markdown", "todotxt")

    /** The priority choices of flow 9 and the stored priorities (1 highest to 5 lowest) they cover. */
    enum class Band(val priorities: List<Int>) {
        High(listOf(1, 2)),
        Medium(listOf(3)),
        Low(listOf(4, 5)),
        None(listOf(0)),
    }

    fun bandOf(priority: Int): Band = Band.entries.firstOrNull { priority in it.priorities } ?: Band.None

    /** The bands [filter] picks. */
    fun bands(filter: TaskFilter): List<Band> = Band.entries.filter { b -> b.priorities.any { it in filter.priorities } }

    /** [filter] with [band] ticked or cleared. */
    fun toggle(filter: TaskFilter, band: Band): TaskFilter {
        val on = band in bands(filter)
        val rest = filter.priorities.filter { it !in band.priorities }
        return filter.copy(priorities = if (on) rest else (rest + band.priorities).sorted())
    }

    /** A tag menu entry as shown: "#lab", "+Arabic" or "@store". */
    fun tagKeys(task: TaskItem): List<String> = task.tags.map { "#$it" } + task.projects.map { "+$it" } + task.contexts.map { "@$it" }

    /** Every tag, project and context of [tasks], tags first, each group sorted. */
    fun tagKeys(tasks: List<TaskItem>): List<String> {
        val all = tasks.flatMap { tagKeys(it) }.distinct()
        return all.filter { it.startsWith("#") }.sorted() + all.filter { it.startsWith("+") }.sorted() + all.filter { it.startsWith("@") }.sorted()
    }

    /** The keys [filter] picks, in the same form as [tagKeys]. */
    fun pickedTags(filter: TaskFilter): List<String> = filter.tags.map { "#$it" } + filter.projects.map { "+$it" } + filter.contexts.map { "@$it" }

    /** [filter] with the tag, project or context [key] ticked or cleared. */
    fun toggleTag(filter: TaskFilter, key: String): TaskFilter {
        val name = key.drop(1)
        fun flip(list: List<String>) = if (name in list) list - name else list + name
        return when (key.firstOrNull()) {
            '#' -> filter.copy(tags = flip(filter.tags))
            '+' -> filter.copy(projects = flip(filter.projects))
            '@' -> filter.copy(contexts = flip(filter.contexts))
            else -> filter
        }
    }

    /** The top folder a task lives in, "" at the library root. */
    fun folderOf(task: TaskItem): String = task.path.substringBefore('/', "")

    fun folders(tasks: List<TaskItem>): List<String> = tasks.map { folderOf(it) }.filter { it.isNotEmpty() }.distinct().sorted()

    /** True when [task] passes [filter] and comes from one of [sources] (all when empty). */
    fun matches(task: TaskItem, filter: TaskFilter, sources: List<String>): Boolean =
        (filter.includeDone || !task.done) &&
            (sources.isEmpty() || task.source in sources) &&
            (filter.folders.isEmpty() || folderOf(task) in filter.folders) &&
            (filter.tags.isEmpty() && filter.projects.isEmpty() && filter.contexts.isEmpty() || tagKeys(task).any { it in pickedTags(filter) }) &&
            (filter.priorities.isEmpty() || task.priority in filter.priorities) &&
            (filter.query.isBlank() || task.text.contains(filter.query, ignoreCase = true))

    /** True when anything but "show done" narrows the list. */
    fun active(filter: TaskFilter, sources: List<String>): Boolean = sources.isNotEmpty() || filter.copy(includeDone = false) != TaskFilter()

    /**
     * What a chip says (Main): its name when nothing is picked, the one pick ("From Notebooks",
     * "School", "High priority"), or how many ("2 tags"). [one] words a single pick, [many] a count.
     */
    /**
     * What a filter menu chip shows once set (filter-menu-chip.json, as on HarmonyOS): its [name] and the first value
     * ("Priority: High"), then how many more ("Priority: High, +1"); null while nothing is picked.
     */
    fun shown(name: String, picked: List<String>, one: (String, String) -> String, more: (String, Int) -> String): String? = when (picked.size) {
        0 -> null
        1 -> one(name, picked[0])
        else -> more(one(name, picked[0]), picked.size - 1)
    }

    fun chipLabel(picked: List<String>, base: String, one: (String) -> String, many: (Int) -> String): String = when (picked.size) {
        0 -> base
        1 -> one(picked[0])
        else -> many(picked.size)
    }
}
