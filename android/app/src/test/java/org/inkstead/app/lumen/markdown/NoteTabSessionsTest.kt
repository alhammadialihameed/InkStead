// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.library.NoteHandle
import org.inkstead.app.library.NoteSession
import org.inkstead.app.library.RemoteTextEdit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

/** The sessions behind the Lumen document tabs: no typed text is lost on a switch, a close, the limit or a lock. */
class NoteTabSessionsTest {
    /** A note as the core keeps it: text, an undo stack, what is on disk, and edits from another device. */
    private class FakeNote(private val path: String, text: String) : NoteHandle {
        var current = text
        var disk = text
        val undo = ArrayDeque<String>()
        val remote = ArrayList<RemoteTextEdit>()
        override fun path() = path
        override fun title() = path.removeSuffix(".md")
        override fun text() = current
        override fun replace(start: Int, len: Int, text: String) {
            undo.addLast(current)
            current = current.substring(0, start) + text + current.substring(start + len)
        }
        override fun setText(text: String) { undo.addLast(current); current = text }
        override fun undo(): Boolean { current = undo.removeLastOrNull() ?: return false; return true }
        override fun redo() = false
        override fun canUndo() = undo.isNotEmpty()
        override fun canRedo() = false
        override fun takeRemoteEdits(): List<RemoteTextEdit> = remote.toList().also { remote.clear() }
        override fun save() { disk = current }

        /** Another device types [text] at [at]: the core has it, and hands it to the session as a remote edit. */
        fun fromElsewhere(at: Int, text: String) {
            current = current.substring(0, at) + text + current.substring(at)
            remote += RemoteTextEdit(at, 0, text)
        }
    }

    /** Saves run when flushed or shut down, as the app's save thread does on leave and close. */
    private class Saver : SaveScheduler {
        val pending = LinkedHashMap<String, () -> Unit>()
        var down = false
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) {
            check(!down) { "save scheduled after shutdown" }
            pending[key] = task
        }
        override fun flush() {
            val tasks = pending.values.toList()
            pending.clear()
            tasks.forEach { it() }
        }
        override fun shutdown() { flush(); down = true }
    }

    private val notes = HashMap<String, FakeNote>()
    private val savers = HashMap<String, Saver>()
    private val closedPaths = ArrayList<String>()
    private var opens = 0

    private fun note(path: String, text: String = "# ${path.removeSuffix(".md")}\n") = FakeNote(path, text).also { notes[path] = it }

    private fun tabs(limit: Int = NoteTabSessions.LIMIT) = NoteTabSessions(
        open = { path ->
            val n = notes[path] ?: return@NoteTabSessions null
            opens++
            val saver = Saver().also { savers[path] = it }
            NoteTabSession(NoteSession(n, saver, saveDelayMs = 1_000), saver)
        },
        closed = { closedPaths += it },
        limit = limit,
    )

    @Test fun aTabSwitchSavesTheTypedTextAndKeepsTheSessionAndItsUndo() {
        note("Thesis outline.md"); note("Sourdough ratios.md")
        val tabs = tabs()
        val a = tabs.acquire("Thesis outline.md")!!
        a.session.edit("# Thesis outline\nChapter one")
        tabs.setPlace("Thesis outline.md", NoteTabPlace(27, 27, 140))
        tabs.leave("Thesis outline.md")
        // Saved on leave, before the other tab draws.
        assertEquals("# Thesis outline\nChapter one", notes.getValue("Thesis outline.md").disk)

        val b = tabs.acquire("Sourdough ratios.md")!!
        b.session.edit("# Sourdough ratios\n75% water")
        tabs.leave("Sourdough ratios.md")

        val back = tabs.acquire("Thesis outline.md")!!
        assertSame(a, back)
        assertEquals("# Thesis outline\nChapter one", back.session.text)
        assertTrue(back.session.canUndo)
        assertEquals(NoteTabPlace(27, 27, 140), tabs.place("Thesis outline.md"))
        back.session.undo()
        assertEquals("# Thesis outline\n", back.session.text)
        assertEquals(2, opens)
        assertTrue(closedPaths.isEmpty())
    }

    @Test fun closingATabSavesItAndClosesItsNote() {
        note("A.md"); note("B.md")
        val tabs = tabs()
        tabs.acquire("A.md")!!.session.edit("# A\nlast words")
        // The tab closes while its editor is still on screen: nothing closes until the editor leaves.
        tabs.keepOnly(listOf("B.md"))
        assertTrue(tabs.isHeld("A.md"))
        assertFalse(savers.getValue("A.md").down)
        tabs.leave("A.md")
        assertEquals("# A\nlast words", notes.getValue("A.md").disk)
        assertTrue(savers.getValue("A.md").down)
        assertEquals(listOf("A.md"), closedPaths)
        assertFalse("A.md" in tabs.openPaths)
        assertNull(tabs.place("A.md"))
    }

    @Test fun pastTheLimitTheNoteLeftLongestAgoIsSavedAndClosed() {
        val paths = (1..4).map { "N$it.md" }
        paths.forEach { note(it) }
        val tabs = tabs(limit = 3)
        paths.forEach { p ->
            tabs.acquire(p)!!.session.edit("# $p\ntyped")
            tabs.setPlace(p, NoteTabPlace(3, 3, 0))
            tabs.leave(p)
        }
        assertEquals(listOf("N1.md"), closedPaths)
        assertEquals("# N1.md\ntyped", notes.getValue("N1.md").disk)
        assertEquals(setOf("N2.md", "N3.md", "N4.md"), tabs.openPaths)
        // The tab stays: its place is kept, and its note opens again with the saved text.
        assertNotNull(tabs.place("N1.md"))
        assertEquals("# N1.md\ntyped", tabs.acquire("N1.md")!!.session.text)
    }

    @Test fun theLimitNeverClosesANoteAnEditorHolds() {
        note("A.md"); note("B.md")
        val tabs = tabs(limit = 1)
        val a = tabs.acquire("A.md")!!
        tabs.acquire("B.md")
        assertTrue(closedPaths.isEmpty())
        a.session.edit("# A\nstill here")
        tabs.leave("B.md")
        assertEquals(listOf("B.md"), closedPaths)
        assertFalse(savers.getValue("A.md").down)
    }

    @Test fun aLockClosesEncryptedNotesAndForgetsWhereTheyWere() {
        note("Diary.md.age"); note("Plain.md")
        val tabs = tabs()
        tabs.acquire("Diary.md.age")!!.session.edit("# Diary\nsecret")
        tabs.setPlace("Diary.md.age", NoteTabPlace(5, 5, 10))
        tabs.leave("Diary.md.age")
        tabs.acquire("Plain.md")
        tabs.releaseWhere { it.endsWith(".md.age") }
        assertEquals(listOf("Diary.md.age"), closedPaths)
        assertEquals("# Diary\nsecret", notes.getValue("Diary.md.age").disk)
        assertNull(tabs.place("Diary.md.age"))
        assertEquals(setOf("Plain.md"), tabs.openPaths)
    }

    @Test fun aLockWhileTheEncryptedNoteIsOnScreenClosesItWhenTheEditorLeaves() {
        note("Diary.md.age")
        val tabs = tabs()
        tabs.acquire("Diary.md.age")!!.session.edit("# Diary\ntyped before the lock")
        tabs.releaseWhere { it.endsWith(".md.age") }
        assertTrue(closedPaths.isEmpty())
        tabs.leave("Diary.md.age")
        assertEquals(listOf("Diary.md.age"), closedPaths)
        assertEquals("# Diary\ntyped before the lock", notes.getValue("Diary.md.age").disk)
    }

    @Test fun flushAllSavesTabsInTheBack() {
        note("A.md"); note("B.md")
        val tabs = tabs()
        val a = tabs.acquire("A.md")!!
        a.session.edit("# A\nthe app goes away")
        tabs.acquire("B.md")!!.session.edit("# B\ntoo")
        tabs.flushAll()
        assertEquals("# A\nthe app goes away", notes.getValue("A.md").disk)
        assertEquals("# B\ntoo", notes.getValue("B.md").disk)
    }

    @Test fun aKeptSessionCatchesUpWithEditsMadeWhileItsTabWasInTheBack() {
        val n = note("A.md", "Hello world")
        val tabs = tabs()
        val a = tabs.acquire("A.md")!!
        tabs.leave("A.md")
        n.fromElsewhere(0, ">> ")
        val place = NoteTabSessions.catchUp(a.session, NoteTabPlace(11, 11, 0))
        assertEquals(">> Hello world", a.session.text)
        assertEquals(NoteTabPlace(14, 14, 0), place)
        // The next edit is measured against the new text, so nothing written elsewhere is overwritten.
        a.session.edit(">> Hello world!")
        assertEquals(">> Hello world!", n.current)
    }

    @Test fun placesSurviveTheSavedState() {
        val places = mapOf("A.md" to NoteTabPlace(1, 4, 200), "Folder/B.md" to NoteTabPlace(0, 0, 0))
        assertEquals(places, NoteTabSessions.unflatten(NoteTabSessions.flatten(places)))
        assertEquals(emptyMap<String, NoteTabPlace>(), NoteTabSessions.unflatten(listOf("A.md", 1, "x", 3)))
        val tabs = tabs()
        tabs.setPlace("A.md", NoteTabPlace(9, 9, 9))
        tabs.restorePlaces(places)
        assertEquals(NoteTabPlace(9, 9, 9), tabs.place("A.md"))
        assertEquals(NoteTabPlace(0, 0, 0), tabs.place("Folder/B.md"))
    }

    @Test fun aNoteThatCannotOpenGivesNoSession() {
        val tabs = tabs()
        assertNull(tabs.acquire("Gone.md"))
        assertFalse(tabs.isHeld("Gone.md"))
    }
}
