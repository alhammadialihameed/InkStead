// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.inkstead.app.ink.StubCore
import org.inkstead.app.ui.LibrarySelection
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LibraryParityTest {
    private val library = StubCore().openLibrary("library-parity", null)

    @Test
    fun clearingRecentKeepsNotesAndLetsThemBecomeRecentAgain() {
        val note = library.createNote("", "Biology")
        val book = library.createNotebookIn("", "Physics")
        library.markOpened(note.path)
        library.markOpened(book.path)

        library.clearRecent()

        assertEquals(emptyList<LibraryItem>(), library.recent(20))
        assertEquals(emptyList<LibraryItem>(), library.quickSwitch("", 20))
        assertEquals(note, library.item(note.path))
        assertEquals(book, library.item(book.path))
        library.markOpened(note.path)
        assertEquals(listOf(note.path), library.recent(20).map { it.path })
    }

    @Test
    fun moveHereFindsItemsFromOtherFoldersAndSkipsTheDestination() {
        val source = library.createFolder("", "Source")
        val ancestor = library.createFolder("", "Ancestor")
        val target = library.createFolder(ancestor.path, "Target")
        val book = library.createNotebookIn("", "Book")
        val note = library.createNote(source.path, "Note")
        library.createNote(target.path, "Already there")

        val candidates = library.moveHereCandidates(target.path)
        assertEquals(setOf(book.path, note.path, source.path), candidates.map { it.path }.toSet())
        val selection = LibrarySelection().toggleForMove(note.path).toggleForMove(source.path).toggleForMove(book.path)
        assertEquals(setOf(source.path, book.path), selection.picked)
        candidates.filter { it.path in selection.picked }.forEach { library.moveItem(it.path, target.path) }
        assertEquals(
            setOf("Already there", "Book", "Source"),
            library.listFolder(target.path, SortOrder.Default).map { it.name }.toSet(),
        )
        assertEquals("${target.path}/Source/Note.md", library.item("${target.path}/Source/Note.md").path)
    }

    @Test
    fun folderClashOffersTheFirstFreeNameInItsOwnFolder() {
        val parent = library.createFolder("", "Classes")
        library.createFolder(parent.path, "Biology")
        library.createFolder(parent.path, "BIOLOGY (2)")
        library.createFolder("", "Biology (3)")

        val siblings = library.listFolder(parent.path, SortOrder.Default)
        assertEquals("biology (3)", LibraryNaming.clash(" biology ", ItemKind.Folder, siblings))
        assertEquals(2, siblings.size)
    }

    @Test
    fun renameIgnoresItselfAndChecksTheNoteNameWithoutItsExtension() {
        val note = library.createNote("", "Botany")
        library.createNote("", "Biology")
        library.createFolder("", "Biology (2)")
        val siblings = library.listFolder("", SortOrder.Default)

        assertNull(LibraryNaming.clash("BOTANY", ItemKind.Note, siblings, note.path))
        assertEquals("Biology (2)", LibraryNaming.clash("Biology.md", ItemKind.Note, siblings, note.path))
    }

    @Test
    fun renameSuggestsAFileNameThatKeepsItsExtension() {
        val file = LibraryItem("Lecture.pdf", "Lecture.pdf", ItemKind.File, "", 0, 0, 0)
        val other = file.copy(path = "Biology.pdf", name = "Biology.pdf")
        val used = other.copy(path = "Biology (2).pdf", name = "Biology (2).pdf")
        assertEquals(
            "Biology (3).pdf",
            LibraryNaming.clash("Biology", ItemKind.File, listOf(file, other, used), file.path),
        )
    }
}
