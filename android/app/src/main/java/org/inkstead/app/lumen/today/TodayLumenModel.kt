// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.today

import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SyncState
import org.inkstead.app.library.SyncStatus

/**
 * The pure rules of the Lumen Today place (boards Phone-Today and Tablet-Today): what the hero card shows, when its
 * glow breathes, which tasks stay on screen after they are ticked, and when the place is empty.
 */
object TodayLumenModel {
    /**
     * The hero card is the item opened last on this device: the one place where Today shows the blue light. Folders
     * never open from here, and an encrypted item would show its name before the lock asks, so neither is a hero.
     */
    fun hero(recent: List<LibraryItem>): LibraryItem? =
        recent.firstOrNull { it.kind != org.inkstead.app.library.ItemKind.Folder && !it.encrypted && !it.titleHidden }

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
