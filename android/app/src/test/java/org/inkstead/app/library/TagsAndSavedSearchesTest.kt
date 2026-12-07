// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.inkstead.app.ink.StubCore
import org.inkstead.app.ui.Place
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class TagsAndSavedSearchesTest {

    @Test
    fun tagActionsCleanValidateAndMergeTargets() {
        assertEquals("physics/lab", TagActions.clean("  #physics/lab/ "))
        assertTrue(TagActions.isValid("physics/lab"))
        assertFalse(TagActions.isValid(""))
        assertFalse(TagActions.isValid("#"))
        assertFalse(TagActions.isValid("has space"))
        assertFalse(TagActions.isValid("a//b"))

        val all = listOf(
            TagCount("course", 3),
            TagCount("course/bio", 2),
            TagCount("course/bio/lab", 1),
            TagCount("project", 4),
            TagCount("archive", 1),
        )
        val targets = TagActions.mergeTargets("course/bio", all)
        assertEquals(listOf("archive", "course", "project"), targets.map { it.tag })
    }

    @Test
    fun stubLibraryRenameMergeAndRemoveTags() {
        val core = StubCore()
        val lib = core.openLibrary("tags-test", null)

        val n1 = lib.createNote("", "Lecture 1")
        lib.openNote(n1.path).apply {
            setText("# Lecture 1\nNotes for #bio and #bio/lab\n")
            save()
        }
        val n2 = lib.createNote("", "Lecture 2")
        lib.openNote(n2.path).apply {
            setText("# Lecture 2\nTopics: #bio #science\n")
            save()
        }

        val renameReport = lib.renameTag("bio", "biology")
        assertEquals(2, renameReport.changedNotes)
        assertEquals(0, renameReport.skippedLockedNotes)
        assertTrue(lib.openNote(n1.path).text().contains("#biology"))
        assertTrue(lib.openNote(n1.path).text().contains("#biology/lab"))
        assertFalse(lib.openNote(n1.path).text().contains("#bio "))

        val mergeReport = lib.mergeTags("biology", "science")
        assertEquals(2, mergeReport.changedNotes)
        val n2Text = lib.openNote(n2.path).text()
        assertEquals(1, Regex("#science\\b").findAll(n2Text).count())
        assertTrue(lib.openNote(n1.path).text().contains("#science/lab"))

        // Remove exact tag leaves nested child tag intact
        assertTrue(lib.removeTagFromNote(n1.path, "science"))
        val afterRemove = lib.openNote(n1.path).text()
        assertFalse(Regex("#science(?!/|\\w)").containsMatchIn(afterRemove))
        assertTrue(afterRemove.contains("#science/lab"))
        assertFalse(lib.removeTagFromNote(n1.path, "nonexistent"))

        assertThrows(IllegalArgumentException::class.java) {
            lib.mergeTags("science", "science/lab")
        }
    }

    @Test
    fun savedSearchRoundTripAndCrud() {
        val fullQuery = "mitosis type:note path:Biology/Cells tag:#exam"
        val draft = SavedSearchHelper.fromQuery("Biology Exam", fullQuery)
        assertEquals("", draft.id)
        assertEquals("Biology Exam", draft.name)
        assertEquals("mitosis", draft.query)
        assertEquals("Biology/Cells", draft.folder)
        assertEquals("exam", draft.tag)
        assertEquals("note", draft.kind)

        val rebuilt = SavedSearchHelper.toQuery(draft)
        assertEquals("note", SearchSyntax.kindOf(rebuilt))
        assertEquals("Biology/Cells", SearchSyntax.folderOf(rebuilt))
        assertEquals("exam", SearchSyntax.tagOf(rebuilt))
        assertEquals("mitosis", SearchSyntax.withoutFilters(rebuilt))
        assertTrue(SavedSearchHelper.summary(draft).contains("#exam"))

        val lib = StubCore().openLibrary("saved-search-test", null)
        assertTrue(lib.savedSearches().isEmpty())

        val created = lib.saveSearch(draft)
        assertTrue(created.id.isNotBlank())
        assertEquals(1, lib.savedSearches().size)

        val renamed = lib.saveSearch(created.copy(name = "Cell Division Exam"))
        assertEquals(created.id, renamed.id)
        assertEquals(1, lib.savedSearches().size)
        assertEquals("Cell Division Exam", lib.savedSearches().single().name)

        lib.deleteSavedSearch(created.id)
        assertTrue(lib.savedSearches().isEmpty())

        assertThrows(IllegalArgumentException::class.java) {
            lib.saveSearch(draft.copy(name = "   "))
        }
    }

    @Test
    fun placeTagBoardViewNavigationCodec() {
        val listPlace = Place.Tag("physics/lab")
        assertEquals("tag:physics/lab", listPlace.encode())
        assertEquals(listPlace, Place.decode(listPlace.encode()))

        val boardPlace = Place.Tag("physics/lab", board = true)
        assertEquals("tag-board:physics/lab", boardPlace.encode())
        assertEquals(boardPlace, Place.decode(boardPlace.encode()))
    }
}
