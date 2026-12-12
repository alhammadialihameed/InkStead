// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import org.inkstead.app.encryption.AppLockBridge
import org.inkstead.app.encryption.EncryptionBridge
import org.inkstead.app.encryption.EncryptionStatus
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.AllNotes
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.SortOrder

/** Take one lock snapshot before reading any titles, including paths from history and audio. */
internal fun InkLibraryHandle.shelfAccess(): ShelfAccess {
    val status = checkNotNull(EncryptionBridge.support?.service(this)).status()
    val locked = checkNotNull(AppLockBridge.support?.locks(this)).lockedPaths()
    return ShelfAccess(status.copy(lockedNotebooks = locked))
}

internal class ShelfAccess(status: EncryptionStatus) {
    private val unlocked = status.unlocked
    private val folders = if (unlocked) emptySet() else status.encryptedFolders.toSet()
    private val hidden = status.lockedNotebooks.toSet() + if (unlocked) emptyList() else status.encryptedNotes

    fun allows(path: String): Boolean = path !in hidden &&
        folders.none { path == it || LibraryPaths.isInside(path, it) }

    fun visible(item: LibraryItem): Boolean =
        !item.titleHidden && (!item.encrypted || unlocked) && allows(item.path)
}

internal data class LibraryShelves(val listing: AllNotes.Listing, val roots: List<LibraryItem> = emptyList())

/** Reuse the bounded flat walk. Counts belong to visible direct children, never to the raw directory. */
internal fun ShelfAccess.shelves(sort: SortOrder, list: (String) -> List<LibraryItem>): LibraryShelves {
    var roots = emptyList<LibraryItem>()
    val counts = mutableMapOf<String, Int>()
    val listing = AllNotes.collect(sort) { path ->
        val children = list(path).filter(::visible)
        if (path.isEmpty()) roots = children.filter { it.kind == ItemKind.Folder }
        else counts[path] = children.size
        children
    }
    return LibraryShelves(listing, roots.sortedWith(AllNotes.comparator(sort)).map {
        it.copy(childCount = counts[it.path] ?: -1)
    })
}
