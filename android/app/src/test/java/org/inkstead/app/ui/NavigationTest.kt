// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class NavigationTest {

    @Test
    fun placesRoundTrip() {
        val places = listOf(
            Place.AllNotes,
            Place.Folder("School/Lab notes"),
            Place.Tag("physics/mechanics"),
            Place.Search,
            Place.Recent,
            Place.Pinned,
            Place.Tags,
            Place.VoiceNotes,
            Place.Study,
            Place.Tasks,
            Place.Trash,
            Place.Home,
        )
        places.forEach { assertEquals(it, Place.decode(it.encode())) }
        assertEquals(Place.AllNotes, Place.decode(null))
        assertEquals(Place.AllNotes, Place.decode("something else"))
    }

    @Test
    fun documentsRoundTrip() {
        val docs = listOf(
            OpenDoc.Notebook("b-01J"),
            OpenDoc.Notebook("b-01J", path = "School/Biology|2.inkn", pageId = "p-7"),
            OpenDoc.Notebook("b-01J", path = "Biology.inkn"),
            OpenDoc.Note("A/B: notes.md"),
            OpenDoc.Note("Plan.md", line = 12),
            OpenDoc.Document("Papers/Chapter: 3.pdf"),
            OpenDoc.Document("Book.epub", page = 11),
        )
        docs.forEach { assertEquals(it, OpenDoc.decode(it.encode())) }
        assertNull(OpenDoc.decode(null))
        assertNull(OpenDoc.decode("nonsense"))
    }
}
