// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** AUD-23 in a Markdown note (as Apple #871): the editor takes the text the core changed, and Undo takes it back. */
class MarkdownViewsTest {
    private class NoSaver : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = Unit
        override fun flush() = Unit
        override fun shutdown() = Unit
    }

    @Test
    fun aViewCopiedToTheNoteIsTakenInAndUndoneInOneStep() {
        val lib = StubCore().openLibrary("md-views", null)
        val item = lib.createNote("", "Pendulum")
        val note = lib.openNote(item.path)
        val session = NoteSession(note, NoSaver())
        session.edit("# Pendulum\n\nThe period depends on length.")
        assertFalse("nothing changed yet", session.takeCoreEdit())
        // The core appends the view as a callout through the same open note.
        val before = session.text
        note.setText(before + "\n\n> [!note] Key points\n> The period depends on length.")
        assertTrue(session.takeCoreEdit())
        assertTrue(session.text.endsWith("depends on length."))
        assertTrue(session.text.contains("Key points"))
        session.undo()
        assertEquals(before, session.text)
    }
}
