// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.LibraryItem
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class RecentHistoryTest {
    @get:Rule
    val temporary = TemporaryFolder()

    @Test
    fun clearPersistsPerLibraryAndOnlyReopenedItemsReturn() {
        val library = StubCore().openLibrary("native-index-fixture", null)
        val old = library.createNote("", "Old")
        val reopened = library.createNote("", "Reopened")
        library.markOpened(old.path)
        library.markOpened(reopened.path)
        val cache = temporary.newFolder("library-index").path
        val history = RecentHistory("first-library").apply { attach(cache) }
        assertEquals(listOf(reopened, old), history.items(10, library::recent))

        history.clear()
        val afterRestart = RecentHistory("first-library").apply { attach(cache) }
        assertEquals(emptyList<LibraryItem>(), afterRestart.items(10, library::recent))
        afterRestart.markOpened(reopened.path)
        val reopenedHistory = RecentHistory("first-library").apply { attach(cache) }
        assertEquals(listOf(reopened), reopenedHistory.items(10, library::recent))

        val otherLibrary = RecentHistory("other-library").apply { attach(cache) }
        assertEquals(listOf(reopened, old), otherLibrary.items(10, library::recent))
    }

    @Test
    fun clearOnDiskDoesNotWaitForIndexAttachment() {
        val cache = temporary.newFolder("startup-index").path
        val library = StubCore().openLibrary("startup-index-fixture", null)
        val old = library.createNote("", "Old")
        library.markOpened(old.path)
        RecentHistory("startup-library").clear(cache)

        assertEquals(emptyList<LibraryItem>(), RecentHistory("startup-library").apply { attach(cache) }.items(10, library::recent))
    }

    @Test
    fun renameOfAReopenedItemsFolderKeepsItInRecent() {
        val library = StubCore().openLibrary("native-index-move-fixture", null)
        val folder = library.createFolder("", "Botany")
        val note = library.createNote(folder.path, "Field notes")
        val history = RecentHistory("move-library").apply {
            attach(temporary.newFolder("index").path)
            clear()
        }
        library.markOpened(note.path)
        history.markOpened(note.path)
        val renamed = library.renameItem(folder.path, "Biology")
        history.relocate(folder.path, renamed.path)

        assertEquals(listOf("Biology/Field notes.md"), history.items(1, library::recent).map { it.path })
    }

    @Test
    fun aClearBeforeIndexAttachmentOverridesStoredHistory() {
        val cache = temporary.newFolder("late-index").path
        val library = StubCore().openLibrary("late-index-fixture", null)
        val old = library.createNote("", "Old")
        val opened = library.createNote("", "Opened")
        library.markOpened(old.path)
        RecentHistory("late-library").apply {
            attach(cache)
            clear()
            markOpened(old.path)
        }

        val beforeAttachment = RecentHistory("late-library").apply {
            clear()
            library.markOpened(opened.path)
            markOpened(opened.path)
            attach(cache)
        }
        assertEquals(listOf(opened), beforeAttachment.items(10, library::recent))
        assertEquals(listOf(opened), RecentHistory("late-library").apply { attach(cache) }.items(10, library::recent))
    }
}
