// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.NoteSession
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** DOC-16: a web page as a note, as Apple's WebNoteTests (#866) and HarmonyOS's WebNote.test (#885). */
class WebNoteTest {
    private val note = "---\nsource: https://en.wikipedia.org/wiki/Pendulum\nsite: Wikipedia\nsaved: 2026-11-16\n---\n# Pendulum\n\nA weight hung from a fixed point.\n"

    @Test
    fun aNoteSavedFromTheWebIsKnownByItsSource() {
        assertTrue(WebNoteText.isWebNote(note))
        assertEquals("https://en.wikipedia.org/wiki/Pendulum", WebNoteText.source(note))
        assertEquals("2026-11-16", WebNoteText.saved(note))
        assertFalse(WebNoteText.isWebNote("# Pendulum\n\nsource: https://example.com\n"))
        assertFalse("a source that isn't a page", WebNoteText.isWebNote("---\nsource: my notebook\n---\n"))
        assertEquals("example.com/a", WebNoteText.source("---\r\nsource: \"example.com/a\"\r\n---\r\n"))
    }

    @Test
    fun theChangesPastTheListedOnesAreCounted() {
        assertEquals(20, WebNoteText.unlisted(differ = 120, listed = 100))
        assertEquals(0, WebNoteText.unlisted(differ = 3, listed = 3))
    }

    @Test
    fun theCoresErrorsSayWhatComesNext() {
        assertEquals(WebNoteText.Failure.NoReadablePart, WebNoteText.failure("no-readable-part: mostly script"))
        assertEquals(WebNoteText.Failure.Offline, WebNoteText.failure("network: timed out"))
        assertTrue(WebNoteText.failure("disk full") is WebNoteText.Failure.Other)
    }

    @Test
    fun theAddressIsShownWithoutSchemeAndCheckedBeforeSave() {
        assertEquals("en.wikipedia.org/wiki/Pendulum", WebNoteText.shown("https://en.wikipedia.org/wiki/Pendulum"))
        assertEquals("example.com", WebNoteText.shown("  http://www.example.com "))
        assertEquals("https://example.com/page", WebNoteText.normalized("example.com/page"))
        assertEquals("http://example.com", WebNoteText.normalized("http://example.com"))
        assertNull(WebNoteText.normalized("not a page"))
        assertNull(WebNoteText.normalized("localhost"))
        assertNull(WebNoteText.normalized(""))
    }

    @Test
    fun aSharedSentenceGivesItsLink() {
        assertEquals("https://example.com/a", WebNoteText.linkIn("Look at this: https://example.com/a."))
        assertNull(WebNoteText.linkIn("no link here"))
    }

    private class ManualSaver : SaveScheduler {
        val tasks = LinkedHashMap<String, () -> Unit>()
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) {
            tasks[key] = task
        }
        override fun flush() {
            val run = tasks.values.toList()
            tasks.clear()
            run.forEach { it() }
        }
        override fun shutdown() = flush()
    }

    @Test
    fun updateTheNoteIsOneUndoStepAndSaved() {
        val lib = StubCore().openLibrary("web-note", null)
        val item = lib.createNote("", "Pendulum")
        val saver = ManualSaver()
        val session = NoteSession(lib.openNote(item.path), saver)
        session.edit(note)
        saver.flush()
        val merged = note.replace("A weight hung from a fixed point.", "A weight hung from a fixed pivot.")
        assertTrue(session.setTextInParts(merged))
        assertFalse("nothing changed the second time", session.setTextInParts(merged))
        assertEquals(merged, session.text)
        saver.flush()
        assertEquals(merged, lib.openNote(item.path).text())
        session.undo()
        assertEquals(note, session.text)
    }
}
