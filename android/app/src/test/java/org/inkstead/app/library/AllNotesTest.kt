// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.junit.Assert.assertEquals
import org.junit.Test

/** All notes (flow 1): every note from every folder, pinned first, then the view's sort. */
class AllNotesTest {
    private fun item(path: String, kind: ItemKind = ItemKind.Note, modified: Long = 0, pinned: Boolean = false) = LibraryItem(
        path = path,
        name = path.substringAfterLast('/'),
        kind = kind,
        parent = path.substringBeforeLast('/', ""),
        modifiedMs = modified,
        createdMs = modified,
        size = modified,
        pinned = pinned,
    )

    private val tree = mapOf(
        "" to listOf(item("Physics", ItemKind.Folder), item("Loose", modified = 5)),
        "Physics" to listOf(item("Physics/Lab", modified = 9), item("Physics/Exam", ItemKind.Folder)),
        "Physics/Exam" to listOf(item("Physics/Exam/Review", modified = 1, pinned = true)),
    )

    @Test
    fun everyNoteFromEveryFolderAndNoFolders() {
        val listing = AllNotes.collect(SortOrder(SortField.Name, ascending = true, foldersFirst = true)) { tree[it].orEmpty() }
        assertEquals(listOf("Physics/Exam/Review", "Physics/Lab", "Loose"), listing.items.map { it.path })
        assertEquals(2, listing.folders)
    }

    @Test
    fun pinnedFirstThenNewestFirst() {
        val listing = AllNotes.collect(SortOrder(SortField.Modified, ascending = false, foldersFirst = true)) { tree[it].orEmpty() }
        assertEquals(listOf("Physics/Exam/Review", "Physics/Lab", "Loose"), listing.items.map { it.path })
    }

    @Test
    fun aToZIgnoresCase() {
        val flat = mapOf("" to listOf(item("beta"), item("Alpha"), item("gamma")))
        val listing = AllNotes.collect(SortOrder(SortField.Name, ascending = true, foldersFirst = false)) { flat[it].orEmpty() }
        assertEquals(listOf("Alpha", "beta", "gamma"), listing.items.map { it.name })
    }
}
