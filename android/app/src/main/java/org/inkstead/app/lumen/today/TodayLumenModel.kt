// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.today

import kotlin.math.roundToInt
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.ReadingPlace
import org.inkstead.app.library.SyncState
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.tasks.TaskDisplay

internal data class AgendaDetails(
    val title: String,
    val place: String? = null,
    val projects: List<String> = emptyList(),
)

/**
 * The pure rules of the Lumen Today place (boards Phone-Today and Tablet-Today): what the hero card shows, when its
 * glow breathes, which tasks stay on screen after they are ticked, and when the place is empty.
 */
object TodayLumenModel {
    private val KNOWN_EXTENSIONS = listOf(".inkstead", ".epub", ".pdf", ".ink", ".md")

    /**
     * The hero card is the item opened last on this device: the one place where Today shows the blue light. Folders
     * never open from here, and an encrypted item would show its name before the lock asks, so neither is a hero.
     */
    fun hero(recent: List<LibraryItem>): LibraryItem? =
        recent.firstOrNull { it.kind != org.inkstead.app.library.ItemKind.Folder && !it.encrypted && !it.titleHidden }

    /**
     * The hero as shown after the user dismissed one: the dismissal is kept by path, so it hides only that item.
     * When another item becomes the one to continue, it shows again.
     */
    fun shownHero(hero: LibraryItem?, dismissedPath: String?): LibraryItem? = hero?.takeIf { it.path != dismissedPath }

    /** Document title for the Continue card without a known file extension (e.g. "Kinetic theory.pdf" -> "Kinetic theory"). */
    fun displayTitle(item: LibraryItem): String {
        val name = item.name
        val ext = KNOWN_EXTENSIONS.firstOrNull { name.endsWith(it, ignoreCase = true) && name.length > it.length }
        return if (ext != null) name.dropLast(ext.length) else name
    }

    /** Reading progress as an integer percentage 0..100 when the core reports a fraction or page/total. */
    fun percentRead(place: ReadingPlace?): Int? {
        if (place == null) return null
        place.progress?.let { return (it * 100.0).roundToInt().coerceIn(0, 100) }
        val page = place.pageNumber
        val total = place.total
        if (page != null && total != null && total > 0) return (page * 100.0 / total).roundToInt().coerceIn(0, 100)
        return null
    }

    /** Clean task title without raw todo.txt +project/@context tokens or markdown link syntax. */
    fun taskTitle(task: TaskItem): String = TaskDisplay.text(task)

    /**
     * Task subtitle matching the board: "Physics · todo.txt" for todo.txt items (never bare "todo"),
     * or "Thesis · Lab meeting 3 Dec" for markdown/notebook tasks.
     */
    fun taskSubtitle(task: TaskItem): String {
        if (task.source == "todotxt") {
            val file = LibraryPaths.fileName(task.path).ifEmpty { "todo.txt" }
            val parts = task.projects + task.contexts.map { "@$it" } + file
            return parts.joinToString(" · ")
        }
        val folder = TaskDisplay.folderName(task.path).takeIf { it.isNotEmpty() }
        val file = TaskDisplay.fileName(task.path)
        return listOfNotNull(folder, file.takeIf { it.isNotEmpty() }).joinToString(" · ")
    }

    /** Folder or project name used to look up the task's dot color. */
    fun taskFolderKey(task: TaskItem): String? =
        if (task.source == "todotxt") task.projects.firstOrNull()
        else TaskDisplay.folderName(task.path).takeIf { it.isNotEmpty() }

    /**
     * Whether the glow breathes: only while something is live. On Today that is the library syncing: connecting, or
     * online with changes the server has not taken yet. Idle, offline and off hold the light still.
     */
    fun live(status: SyncStatus): Boolean =
        status.state == SyncState.Connecting || (status.state == SyncState.Online && status.pending > 0)

    /**
     * The tasks Today lists after a reload. A task ticked here stays in its place, struck through, until the next
     * reload after its Undo has run out; [struck] holds those ids, and [previous] is what was on screen. A ticked task
     * the reload no longer returns keeps its row, now done.
     */
    fun merge(loaded: List<TaskItem>, previous: List<TaskItem>, struck: Set<String>): List<TaskItem> {
        if (struck.isEmpty()) return loaded
        val loadedIds = loaded.mapTo(HashSet()) { it.id }
        val result = loaded.map { if (it.id in struck) it.copy(done = true) else it }.toMutableList()
        previous.forEachIndexed { index, task ->
            if (task.id in struck && task.id !in loadedIds) result.add(index.coerceAtMost(result.size), task.copy(done = true))
        }
        return result
    }

    /**
     * The title of a calendar.txt item without its time: the core gives the item's whole text ("9:00-10:30 Lecture
     * 14 @B12"), and the agenda already shows the time in its own column.
     */
    fun agendaTitle(title: String, hasTime: Boolean): String =
        if (hasTime) title.replaceFirst(LEADING_TIME, "").ifEmpty { title } else title

    /**
     * Parses a calendar.txt entry into its clean title, optional @location, and +projects.
     */
    internal fun agendaDetails(title: String, hasTime: Boolean): AgendaDetails {
        val withoutTime = agendaTitle(title, hasTime)
        val words = withoutTime.split(Regex("\\s+")).filter { it.isNotEmpty() }
        var place: String? = null
        val projects = mutableListOf<String>()
        val kept = mutableListOf<String>()
        for (w in words) {
            when {
                w.length > 1 && w[0] == '@' && place == null -> place = w.substring(1).replace('_', ' ')
                w.length > 1 && w[0] == '+' -> projects += w.substring(1)
                else -> kept += w
            }
        }
        val clean = kept.joinToString(" ").trim().ifEmpty { withoutTime }
        return AgendaDetails(title = clean, place = place, projects = projects)
    }

    /**
     * A time or a time range as one left-to-right run. In an Arabic row the bidi algorithm would otherwise set
     * "09:00–10:30" from the right and show "10:30–09:00"; the isolate (U+2066 … U+2069) keeps start before end
     * without changing the direction of the text around it.
     */
    fun ltr(time: String): String = "\u2066$time\u2069"

    /** The agenda time of a calendar.txt item: start–end, start alone, or null for an item without a time. */
    fun timeRange(start: String?, end: String?): String? =
        listOfNotNull(start, end).joinToString("–").takeIf { it.isNotEmpty() }?.let(::ltr)

    private val LEADING_TIME = Regex("""^\d{1,2}(:\d{2})?(-\d{1,2}(:\d{2})?)?\s+""")

    /** The tasks still open, for the rolling count next to "Tasks for today". */
    fun openCount(tasks: List<TaskItem>, struck: Set<String>): Int = tasks.count { !it.done && it.id !in struck }

    /**
     * Nothing to show yet: no item to continue, no daily note today, no task due and nothing in the agenda. Today then
     * shows its empty state with the way to start today's note.
     */
    fun empty(hero: LibraryItem?, hasDailyNote: Boolean, tasks: List<TaskItem>, agendaCount: Int): Boolean =
        hero == null && !hasDailyNote && tasks.isEmpty() && agendaCount == 0
}
