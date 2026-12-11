// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The Lumen library's kind chips: only the kinds a listing has, and none for a listing of one kind. */
class LumenKindsTest {
    private fun item(path: String, kind: ItemKind) =
        LibraryItem(path = path, name = path, kind = kind, parent = "", modifiedMs = 0, createdMs = 0, size = 0)

    private val notebook = item("Lecture 14", ItemKind.Notebook)
    private val note = item("Thesis.md", ItemKind.Note)
    private val pdf = item("Ch 3.pdf", ItemKind.File)
    private val book = item("Overstory.epub", ItemKind.File)
    private val image = item("Board.PNG", ItemKind.File)
    private val other = item("data.csv", ItemKind.File)
    private val folder = item("Physics", ItemKind.Folder)

    @Test
    fun eachItemHasItsKind() {
        assertEquals(
            listOf(LumenKind.Notebook, LumenKind.Note, LumenKind.Pdf, LumenKind.Book, LumenKind.Image, LumenKind.File, LumenKind.Folder),
            listOf(notebook, note, pdf, book, image, other, folder).map { LumenKind.of(it) },
        )
    }

    @Test
    fun onlyKindsPresentShowInTheChipsOrder() {
        assertEquals(listOf(LumenKind.Notebook, LumenKind.Pdf, LumenKind.Folder), LumenKind.present(listOf(folder, pdf, notebook, pdf)))
    }

    @Test
    fun oneKindShowsNoChips() {
        assertTrue(LumenKind.present(listOf(notebook, notebook)).isEmpty())
        assertTrue(LumenKind.present(emptyList()).isEmpty())
    }

    @Test
    fun theFilterKeepsTheKindAndFallsBackToAll() {
        val all = listOf(notebook, note, pdf)
        assertEquals(all, LumenKind.filter(all, null))
        assertEquals(listOf(pdf), LumenKind.filter(all, LumenKind.Pdf))
        // A kind that left the listing (its last item moved away) shows everything, not an empty grid.
        assertEquals(all, LumenKind.filter(all, LumenKind.Book))
    }
}
