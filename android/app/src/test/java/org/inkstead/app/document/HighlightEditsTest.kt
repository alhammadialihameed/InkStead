// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Test

/** Editing a highlight never puts back a note another device changed in the meantime. */
class HighlightEditsTest {
    private val library = StubCore().openLibrary("test", null)
    private val doc = StubDocuments().openDocument(library, "Papers/Chapter3.pdf")

    private fun added(): Highlight =
        doc.addHighlight(0, listOf(DocRect(0f, 0f, 10f, 10f)), null, "quote", HighlightColor.Green.hex, "old note")

    @Test
    fun onlyTheColorChangedKeepsTheNoteFromAnotherDevice() {
        val shown = added()
        // Another device changes the note while the dialog is open.
        doc.updateHighlight(shown.id, shown.color, "note from the iPad")
        val saved = HighlightEdits.save(doc, shown, HighlightColor.Pink.hex, shown.note)
        val now = doc.highlights().single()
        assertEquals("note from the iPad", now.note)
        assertEquals(HighlightColor.Pink.hex, now.color)
        assertEquals(now.note, saved.note)
    }

    @Test
    fun aNoteTypedHereWins() {
        val shown = added()
        doc.updateHighlight(shown.id, shown.color, "note from the iPad")
        HighlightEdits.save(doc, shown, shown.color, "my note")
        assertEquals("my note", doc.highlights().single().note)
    }

    @Test
    fun onlyTheNoteChangedKeepsTheColorFromAnotherDevice() {
        val shown = added()
        doc.updateHighlight(shown.id, HighlightColor.Pink.hex, shown.note)
        HighlightEdits.save(doc, shown, shown.color, "my note")
        val now = doc.highlights().single()
        assertEquals(HighlightColor.Pink.hex, now.color)
        assertEquals("my note", now.note)
    }

    @Test
    fun theDialogOpensWithTheCurrentNote() {
        val shown = added()
        doc.updateHighlight(shown.id, shown.color, "note from the iPad")
        assertEquals("note from the iPad", HighlightEdits.fresh(doc, shown).note)
    }

    @Test
    fun resolveFallsBackToWhatWasShownWhenTheHighlightIsGone() {
        val shown = added()
        assertEquals(shown.color to "new", HighlightEdits.resolve(shown, null, shown.color, "new"))
    }
}
