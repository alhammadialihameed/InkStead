// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class RecordingFilterTest {
    private val book = LibraryItem("Lab", "Lab", ItemKind.Notebook, "", 0, 0, 0)
    private val other = book.copy(path = "Other")
    private val books = listOf(book, other)

    @Test
    fun recordingsOverlapNotebooksWithoutChangingTheirKind() {
        val audio = setOf(book.path)
        assertEquals(listOf(LumenKind.Notebook, LumenKind.Recordings), LumenKind.present(books, audio))
        assertEquals(books, LumenKind.filter(books, LumenKind.Notebook, audio))
        assertEquals(listOf(book), LumenKind.filter(books, LumenKind.Recordings, audio))
    }

    @Test
    fun movingOrLockingTheLastRecordedBookDropsTheFilter() {
        assertTrue(LumenKind.present(books, setOf("Elsewhere")).isEmpty())
        assertTrue(LumenKind.present(listOf(book.copy(titleHidden = true), other), setOf(book.path)).isEmpty())
        assertEquals(books, LumenKind.filter(books, LumenKind.Recordings, emptySet()))
    }
}
