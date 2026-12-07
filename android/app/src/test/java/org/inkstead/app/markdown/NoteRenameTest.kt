// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import org.inkstead.app.library.LinkRef
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class NoteRenameTest {
    @Test
    fun unchangedNameDoesNotLookUpLinks() {
        assertNull(prepareNoteRename("Books/Old.md", "Old") { error("Unexpected backlink lookup") })
        assertNull(prepareNoteRename("Books/Old.md.age", "Old") { error("Unexpected backlink lookup") })
    }

    @Test
    fun linkedNotesRequireConfirmationAndCountDistinctSources() {
        val refs = listOf(
            LinkRef("A.md", "A", 0, ""),
            LinkRef("A.md", "A", 5, ""),
            LinkRef("B.md", "B", 2, ""),
        )
        val rename = requireNotNull(prepareNoteRename("Old.md", "New") { refs })
        assertEquals("Old", rename.oldName)
        assertEquals("New", rename.newName)
        assertTrue(rename.requiresConfirmation)
        assertEquals(3, rename.links)
        assertEquals(2, rename.sourceNotes)
        assertFalse(requireNotNull(prepareNoteRename("Old.md", "New") { emptyList() }).requiresConfirmation)
    }
}
