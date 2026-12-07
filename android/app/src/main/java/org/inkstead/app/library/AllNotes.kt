// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.inkstead.app.ink.InkLibraryHandle

/**
 * All notes (flow 1, decided by Ali on 2026-11-26): every notebook, note and file in the library, from every folder,
 * not the top folder's listing. The core has no flat listing, so this walks the folders, bounded so that a huge
 * library never makes All notes slow, then sorts the whole as the view asks, pinned items first (they "stay on top of
 * All notes" with their badge). Runs off the main thread.
 */
object AllNotes {
    /** At most this many folders are walked, and the walk stops at [ITEM_LIMIT] items. */
    const val FOLDER_LIMIT = 500
    const val ITEM_LIMIT = 10_000

    /** The notes, and how many folders the library has (an All notes with folders but no notes is not "empty"). */
    class Listing(val items: List<LibraryItem>, val folders: Int)

    fun collect(sort: SortOrder, includeFolders: Boolean = false, list: (String) -> List<LibraryItem>): Listing {
        val items = mutableListOf<LibraryItem>()
        val queue = ArrayDeque(listOf(""))
        var visited = 0
        var folders = 0
        while (queue.isNotEmpty() && visited < FOLDER_LIMIT && items.size < ITEM_LIMIT) {
            val folder = queue.removeFirst()
            visited++
            for (entry in list(folder)) {
                if (entry.kind == ItemKind.Folder) {
                    folders++
                    queue.addLast(entry.path)
                }
                if (includeFolders || entry.kind != ItemKind.Folder) items.add(entry)
            }
        }
        return Listing(items.sortedWith(comparator(sort)), folders)
    }

    /** Pinned first, then by the field, in the view's direction. */
    fun comparator(sort: SortOrder): Comparator<LibraryItem> {
        val byField: Comparator<LibraryItem> = when (sort.field) {
            SortField.Name -> compareBy(String.CASE_INSENSITIVE_ORDER) { it.name }
            SortField.Modified -> compareBy { it.modifiedMs }
            SortField.Created -> compareBy { it.createdMs }
            SortField.Size -> compareBy { it.size }
            SortField.Kind -> compareBy<LibraryItem> { it.kind.ordinal }.thenBy(String.CASE_INSENSITIVE_ORDER) { it.name }
        }
        val directed = if (sort.ascending) byField else byField.reversed()
        return compareByDescending<LibraryItem> { it.pinned }.then(directed)
    }
}

/** Move here also offers folders, except those that already contain the destination. */
internal fun InkLibraryHandle.moveHereCandidates(target: String): List<LibraryItem> =
    AllNotes.collect(SortOrder.Default, includeFolders = true) { listFolder(it, SortOrder.Default) }.items
        .filter { it.parent != target && !LibraryPaths.isInside(target, it.path) }
