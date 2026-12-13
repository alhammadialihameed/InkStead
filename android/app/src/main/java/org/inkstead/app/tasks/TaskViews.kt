// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.inkstead.app.R
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.TaskFilter
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.knowledge.know
import org.inkstead.app.lumen.tasks.TaskScope

/**
 * The saved views of the Tasks overview and which one is open (flow 9). On a tablet they sit
 * under Tasks in the sidebar with their open counts, as in Main; the sidebar and the Tasks screen
 * share this state. The views live in the local settings.
 */
object TaskViews {
    var saved by mutableStateOf<List<TaskGroups.SavedView>>(emptyList())
        private set

    /** The name of the open view, or null for all tasks. */
    var current by mutableStateOf<String?>(null)

    /** Counts up when Tasks itself is opened from the sidebar: all tasks again, no filter. */
    var resets by mutableStateOf(0)

    /** Open tasks in all, and per saved view; null until read. */
    var openCount by mutableStateOf<Int?>(null)
        private set
    var counts by mutableStateOf<Map<String, Int>>(emptyMap())
        private set

    private var loaded = false

    fun load(context: Context) {
        if (loaded) return
        loaded = true
        saved = TaskGroups.decode(KnowledgeSettings.forApp(context)[KnowledgeSettings.SAVED_TASK_FILTERS])
    }

    fun store(context: Context, views: List<TaskGroups.SavedView>) {
        saved = views
        KnowledgeSettings.forApp(context).set(KnowledgeSettings.SAVED_TASK_FILTERS, TaskGroups.encode(views))
        update(last)
    }

    private var last: List<TaskItem>? = null

    fun view(name: String?): TaskGroups.SavedView? = name?.let { n -> saved.firstOrNull { it.name == n } }

    /** Counts the open tasks again, for the sidebar. */
    suspend fun refresh(repository: InkRepository) {
        val open = runCatching { repository.know { tasks(TaskFilter()) } }.getOrNull() ?: return
        update(open)
    }

    fun update(all: List<TaskItem>?) {
        last = all
        if (all == null) {
            openCount = null
            counts = emptyMap()
            return
        }
        val open = all.filter { !it.done }
        openCount = open.size
        counts = viewCounts(saved, open, java.time.LocalDate.now())
    }

    /** The phone also has completed items available for a saved Done list. */
    internal fun viewCounts(views: List<TaskGroups.SavedView>, tasks: List<TaskItem>, today: java.time.LocalDate): Map<String, Int> =
        views.associate { view ->
            val scope = TaskScope.from(view.scope)
            val filter = view.filter.copy(includeDone = true)
            view.name to tasks.count { scope.includes(it, today, view.filter.includeDone) && TaskFilters.matches(it, filter, view.sources) }
        }

    /** The drawable of a saved view's icon. */
    fun iconRes(icon: String): Int = when (icon) {
        "flag" -> R.drawable.ic_kb_flag
        "pen" -> R.drawable.ic_kb_pen
        "home" -> R.drawable.ic_home
        "book" -> R.drawable.ic_book
        else -> R.drawable.ic_bookmark
    }
}
