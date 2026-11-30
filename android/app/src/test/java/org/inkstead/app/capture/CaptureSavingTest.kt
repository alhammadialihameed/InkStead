// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import org.inkstead.app.ink.Geometry
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.NoteHandle
import org.inkstead.app.library.RemoteTextEdit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException

/** A limited note never changes what someone else put in a note, and never loses what was written in it. */
class CaptureSavingTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val library = StubCore().openLibrary("memory", null)
    private var items = 0
    private fun newItem(): LibraryItem = library.createNote("", "Note ${++items}")

    /** As in the core: every handle of a note shares one text in memory, and saving writes that to its file. */
    private class SharedNote(var text: String = "") {
        var file = text
        var failsToSave = false
        var saves = 0

        /** Runs once, right before the next change or right before the next save. */
        var beforeReplace = {}
        var beforeSave = {}

        val handle = object : NoteHandle {
            override fun path() = "Inbox/Note.md"
            override fun title() = "Note"
            override fun text() = text
            override fun replace(start: Int, len: Int, text: String) {
                beforeReplace.also { beforeReplace = {} }.invoke()
                val old = this@SharedNote.text
                require(start >= 0 && start + len <= old.length) { "Range out of bounds" }
                this@SharedNote.text = old.substring(0, start) + text + old.substring(start + len)
            }
            override fun setText(text: String) { this@SharedNote.text = text }
            override fun undo() = false
            override fun redo() = false
            override fun canUndo() = false
            override fun canRedo() = false
            override fun takeRemoteEdits(): List<RemoteTextEdit> = emptyList()
            override fun save() {
                beforeSave.also { beforeSave = {} }.invoke()
                if (failsToSave) throw IOException("disk full")
                saves++
                file = text
            }
        }
    }

    /** A writer on [first], and the notes it made after that. */
    private inner class Writing(val first: SharedNote, atPath: () -> String? = { first.text }) {
        val made = ArrayList<SharedNote>()
        val moved = ArrayList<LibraryItem>()
        val writer = CaptureWriter(
            TextTarget(first.handle, atPath),
            make = {
                val next = SharedNote("# New\n").also { made += it }
                newItem() to TextTarget(next.handle) { next.text }
            },
            onMoved = { moved += it },
        )

        fun write(text: String) = writer.write(Written.Text(text))
    }

    @Test
    fun typingIsSavedToTheSameNote() {
        val writing = Writing(SharedNote("# Title\n"))
        for (text in listOf("# Title\nA", "A \uD83D\uDE42 b", "A \uD83D\uDE43 b", "")) {
            writing.write(text)
            assertEquals(text, writing.first.file)
            assertTrue(writing.writer.holdsJust(Written.Text(text)))
        }
        assertEquals(0, writing.made.size)
    }

    /**
     * AQ-10: someone else changes the note before, after or over where the person types, also with emoji. Their text must
     * stay exactly as it is, and the person's text must be whole in a new note.
     */
    @Test
    fun textFromElsewhereStaysExactlyAsItIs() {
        val typed = "One two three"
        for ((where, other) in mapOf(
            "before" to "CANARY \uD83D\uDE42 One two",
            "after" to "One two CANARY \uD83D\uDE42",
            "over" to "One CANARY",
            "shorter" to "O",
            "all of it" to "\uD83D\uDE42",
        )) {
            val writing = Writing(SharedNote())
            writing.write("One two")
            writing.first.text = other
            writing.first.file = other
            assertFalse(where, writing.writer.holdsJust(Written.Text("One two")))
            writing.write(typed)
            assertEquals(where, other, writing.first.text)
            assertEquals(where, other, writing.first.file)
            assertEquals(where, typed, writing.made.single().file)
            assertEquals(where, 1, writing.moved.size)
            // It goes on in the new note, and only there.
            writing.write("$typed four")
            assertEquals(where, "$typed four", writing.made.single().file)
            assertEquals(where, other, writing.first.file)
        }
    }

    /** It changes right between the check and the write. Nothing may be saved from here, and the person's text is whole. */
    @Test
    fun aChangeRightAfterTheCheckIsNotSavedFromHere() {
        for (other in listOf("CANARY One two", "One two CANARY", "One", "")) {
            val writing = Writing(SharedNote())
            writing.write("One two")
            val saves = writing.first.saves
            writing.first.beforeReplace = {
                writing.first.text = other
                writing.first.file = other
            }
            writing.write("One two three")
            assertEquals(other, saves, writing.first.saves)
            assertEquals("the file is the other one's", other, writing.first.file)
            assertEquals("One two three", writing.made.single().file)
        }
    }

    /** Deleted, or another note took its place: an old handle must not write to that path. */
    @Test
    fun aDeletedOrReplacedNoteIsNeverWrittenTo() {
        for (there in listOf(null, "CANARY", "# Title\n")) {
            var now: () -> String? = { null }
            val first = SharedNote("# Title\n")
            val writing = Writing(first) { now() }
            now = { first.text }
            writing.write("Written")
            now = { there }
            val saves = first.saves
            writing.write("Written here")
            assertEquals("$there", saves, first.saves)
            assertEquals("$there", "Written", first.file)
            assertEquals("$there", "Written here", writing.made.single().file)
        }
        // One with the same text at that path is seen after the write, and before the save.
        val first = SharedNote("# Title\n")
        val writing = Writing(first) { "# Title\n" }
        writing.write("Written here")
        assertEquals(0, first.saves)
        assertEquals("Written here", writing.made.single().file)
    }

    /** A full disk isn't a change from elsewhere: the next try goes to the same note. */
    @Test
    fun aFailedSaveIsTriedAgainInTheSameNote() {
        val writing = Writing(SharedNote())
        writing.first.failsToSave = true
        for (text in listOf("One", "One two")) assertTrue(runCatching { writing.write(text) }.exceptionOrNull() is IOException)
        writing.first.failsToSave = false
        writing.write("One two")
        assertEquals("One two", writing.first.file)
        assertEquals(0, writing.made.size)
    }

    @Test
    fun aNewNoteThatCantBeSavedYetIsNotMadeAgain() {
        val writing = Writing(SharedNote())
        writing.write("One")
        writing.first.text = "CANARY"
        val made = ArrayList<SharedNote>()
        val writer = CaptureWriter(
            TextTarget(writing.first.handle) { "CANARY, but not from here" },
            make = {
                val next = SharedNote().apply { failsToSave = true }.also { made += it }
                newItem() to TextTarget(next.handle) { next.text }
            },
            onMoved = {},
        )
        repeat(3) { assertTrue(runCatching { writer.write(Written.Text("Mine")) }.isFailure) }
        assertEquals(1, made.size)
        made.single().failsToSave = false
        writer.write(Written.Text("Mine"))
        assertEquals("Mine", made.single().file)
        assertEquals("CANARY", writing.first.text)
    }

    // Ink.

    private fun stroke(y: Float): OwnStroke {
        val points = List(5) { InkPoint(20f + it * 10f, y, 0.5f, Float.NaN, Float.NaN, it * 10) }
        return OwnStroke(points, Geometry.simpleOutline(style, points))
    }

    private val style = PenDefaults.defaultStyle(PenTool.Ballpoint)

    private fun newPage(): InkPageHandle {
        val notebook = library.openNotebook(library.createNotebook("Captured").id)
        return notebook.openPage(notebook.pages().first().id)
    }

    private fun InkPageHandle.ids() = strokes().map { it.id }.toSet()

    @Test
    fun inkIsSavedErasedAndPutBackById() {
        val page = newPage()
        val target = InkTarget(page) { page.ids() }
        val (a, b) = stroke(50f) to stroke(200f)
        target.write(Written.Ink(listOf(a, b)))
        assertEquals(2, page.strokes().size)
        target.write(Written.Ink(listOf(b)))
        assertEquals(1, page.strokes().size)
        target.write(Written.Ink(listOf(a, b)))
        assertEquals(2, page.strokes().size)
        assertTrue(target.holdsJust(Written.Ink(listOf(a, b))))
        assertFalse(target.holdsJust(Written.Ink(listOf(a))))
    }

    /** Another window drew on the same page, which shares one undo history with it. Its stroke must stay. */
    @Test
    fun inkFromElsewhereStays() {
        val page = newPage()
        val target = InkTarget(page) { page.ids() }
        val mine = stroke(50f)
        target.write(Written.Ink(listOf(mine)))
        val other = page.addStroke(style, stroke(50f).points).id
        assertFalse("it isn't only ours any more", target.holdsJust(Written.Ink(listOf(mine))))
        // The person undoes and erases all they drew.
        target.write(Written.Ink(emptyList()))
        assertEquals(setOf(other), page.ids())
        target.write(Written.Ink(listOf(mine)))
        assertEquals(2, page.strokes().size)
        assertTrue(other in page.ids())
    }

    @Test
    fun inkGoesToANewNotebookWhenItsOwnIsGoneOrChanged() {
        for (why in listOf("gone", "our stroke was erased elsewhere")) {
            val page = newPage()
            val next = newPage()
            var isThere = true
            var saves = 0
            val counted = java.lang.reflect.Proxy.newProxyInstance(javaClass.classLoader, arrayOf(InkPageHandle::class.java)) { _, method, args ->
                if (method.name == "save") saves++
                method.invoke(page, *(args ?: emptyArray()))
            } as InkPageHandle
            val writer = CaptureWriter(
                InkTarget(counted) { if (isThere) page.ids() else null },
                make = { newItem() to InkTarget(next) { next.ids() } },
                onMoved = {},
            )
            val (a, b) = stroke(50f) to stroke(200f)
            writer.write(Written.Ink(listOf(a)))
            assertEquals(1, saves)
            if (why == "gone") isThere = false else page.delete(page.ids().toList())
            writer.write(Written.Ink(listOf(a, b)))
            assertEquals(why, 1, saves)
            assertEquals("$why: all of it is in the new one", 2, next.strokes().size)
        }
    }

    // New notes.

    @Test
    fun onlyAnEmptyNoteOrJustItsTitleIsNew() {
        for (own in listOf("", "\n", "# Monday 9.41\n", "# Monday 9.41")) assertTrue(own, CaptureNotes.isNewText(own, "Monday 9.41"))
        for (name in listOf("Monday 9.41 (2)", "Monday 9.41 2")) assertTrue(name, CaptureNotes.isNewText("# Monday 9.41\n", name))
        for (other in listOf("CANARY", "# CANARY\n", "# Monday 9.41\nCANARY", "# Monday 9.41\n\n", "# ", "Monday 9.41", "# Monday 9x41\n")) {
            assertFalse(other, CaptureNotes.isNewText(other, "Monday 9.41"))
        }
    }

    // Saving at the right moment.

    /** Runs saves when the test says so. */
    private class Saver : SaveScheduler {
        var task: (() -> Unit)? = null
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) {
            this.task = task
        }
        override fun flush() {
            val now = task
            task = null
            now?.invoke()
        }
        override fun shutdown() = flush()
    }

    private class Disk {
        var saves = 0
        var fails = false
        var during: () -> Unit = {}
        fun write() {
            saves++
            val failed = fails
            val now = during
            during = {}
            now()
            check(!failed) { "disk full" }
        }
    }

    @Test
    fun aFailedSaveIsTriedAgainAndTheMessageGoes() {
        val disk = Disk()
        val told = ArrayList<Boolean>()
        val saves = NumberedSaves(Saver(), disk::write, { it() }, { told += it })
        saves.save()
        assertEquals("nothing changed yet", 0, disk.saves)
        disk.fails = true
        saves.changed()
        saves.save()
        assertEquals(1, disk.saves)
        disk.fails = false
        saves.save()
        assertEquals(listOf(false, true), told)
        saves.save()
        assertEquals("nothing is left to save", 2, disk.saves)
    }

    /** The first save works while the second change is made, and the save of that change fails. */
    @Test
    fun anOlderSaveThatWorksDoesNotCountForALaterChange() {
        val disk = Disk()
        val told = ArrayList<Boolean>()
        val saves = NumberedSaves(Saver(), disk::write, { it() }, { told += it })
        saves.changed()
        disk.during = { saves.changed() }
        saves.save()
        assertEquals("the second change isn't saved", listOf(false), told)
        disk.fails = true
        saves.save()
        disk.fails = false
        saves.save()
        assertEquals(3, disk.saves)
        assertEquals(listOf(false, false, true), told)
    }

    // Copies of what couldn't be saved.

    private val drafts by lazy { CaptureDrafts(File(folder.root, "captures")) }
    private val fails: (Written) -> Unit = { throw IOException("disk full") }

    private fun assertSame(expected: Written, found: Written) {
        if (expected is Written.Ink && found is Written.Ink) {
            // InkPoint's equals compares NaN as equal, as boxed values do.
            assertEquals(expected.strokes.map { it.points }, found.strokes.map { it.points })
        } else {
            assertEquals(expected, found)
        }
    }

    @Test
    fun whatCantBeSavedIsThereAgainAfterARestartAndBecomesOneNote() {
        for (written in listOf(
            Written.Text("ink\nOne\n\n\uD83D\uDE42 "),
            Written.Text(""),
            Written.Ink(listOf(stroke(50f), stroke(200f))),
            Written.Ink(emptyList()),
        )) {
            val id = drafts.newId()
            assertTrue(runCatching { drafts.around(id, written, fails) }.exceptionOrNull() is IOException)
            assertEquals("not while this app still has it", 0, drafts.fromBefore().size)
            assertSame(written, drafts.fromBefore("another run").single().second)

            // The new note can't be saved either: the copy stays.
            drafts.recover("another run") { throw IOException("disk full") }
            assertEquals(1, drafts.fromBefore("another run").size)
            val saved = ArrayList<Written>()
            val target = object : NoteTarget {
                override fun write(written: Written) { saved += written }
                override fun holdsJust(written: Written) = false
            }
            repeat(2) { drafts.recover("another run") { target } }
            assertSame(written, saved.single())
            assertEquals(0, drafts.fromBefore("another run").size)
        }
    }

    @Test
    fun aCopyHoldsTheLatestAndGoesOnceItIsSaved() {
        val id = drafts.newId()
        assertNotEquals(id, drafts.newId())
        for (text in listOf("One", "One two")) runCatching { drafts.around(id, Written.Text(text), fails) }
        assertEquals(Written.Text("One two"), drafts.fromBefore("another run").single().second)
        drafts.around(id, Written.Text("One two")) {}
        assertEquals(emptyList<String>(), File(folder.root, "captures").list()!!.toList())
    }

    @Test
    fun aCopyThatCantBeReadOrIsOnlyHalfThereIsLeftAlone() {
        val dir = File(folder.root, "captures").apply { mkdirs() }
        File(dir, "old-1").writeText("something else")
        File(dir, "old-2.new").writeText("text\nhalf")
        File(dir, "old-3").writeText("ink\n1,2,3")
        drafts.recover("another run") { error("there is nothing to make") }
        assertEquals(setOf("old-1", "old-2.new", "old-3"), dir.list()!!.toSet())
    }
}
