// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.library.NoteHandle
import org.inkstead.app.library.RemoteTextEdit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** A text file that can't be read is never empty, and an edit is refused when the file changed since it was read. */
class TextFilesTest {
    private class FakeFile(var text: String) : NoteHandle {
        var writes = 0
        override fun path() = "todo.txt"
        override fun title() = "todo"
        override fun text() = text
        override fun replace(start: Int, len: Int, text: String) {
            this.text = this.text.substring(0, start) + text + this.text.substring(start + len)
            writes++
        }
        override fun setText(text: String) {
            this.text = text
            writes++
        }
        override fun undo() = false
        override fun redo() = false
        override fun canUndo() = false
        override fun canRedo() = false
        override fun takeRemoteEdits(): List<RemoteTextEdit> = emptyList()
        override fun save() = Unit
    }

    /** [opens] answers each open in turn: a file, or null for an error. */
    private class FakeStore(
        private val opens: MutableList<FakeFile?>,
        private val missing: () -> Boolean = { false },
    ) : TextFiles.Store {
        var created = 0
        override fun open(path: String): NoteHandle = opens.removeAt(0) ?: throw java.io.IOException("can't read")
        override fun certainlyMissing(path: String): Boolean = missing()
        override fun create(path: String): NoteHandle {
            created++
            return FakeFile("")
        }
    }

    private fun refused(block: () -> Unit) {
        try {
            block()
            fail("it wrote")
        } catch (e: TextFiles.Refused) {
            // Nothing was written.
        }
    }

    @Test
    fun aFailedReadIsNeverEmptyAndWritesNothing() {
        val later = FakeFile("(A) Call the bank\nBuy milk")
        // The first open fails; a second one would work.
        val store = FakeStore(mutableListOf(null, later))
        refused { TextFiles.setLine(store, "todo.txt", 0, "(A) Call the bank", null) }
        assertEquals("(A) Call the bank\nBuy milk", later.text)
        assertEquals(0, later.writes)
        assertEquals(0, store.created)
    }

    @Test
    fun aLineThatChangedIsRefused() {
        val file = FakeFile("(A) Call the bank\nBuy milk")
        refused { TextFiles.setLine(FakeStore(mutableListOf(file)), "todo.txt", 1, "Buy bread", "Buy bread and eggs") }
        assertEquals("(A) Call the bank\nBuy milk", file.text)
        assertEquals(0, file.writes)
    }

    @Test
    fun theLineThatWasShownIsChanged() {
        val file = FakeFile("(A) Call the bank\r\nBuy milk")
        TextFiles.setLine(FakeStore(mutableListOf(file)), "todo.txt", 1, "Buy milk", "Buy milk and eggs")
        assertEquals("(A) Call the bank\r\nBuy milk and eggs", file.text)
    }

    @Test
    fun aLookupErrorIsUnreadableAndMakesNothing() {
        val store = FakeStore(mutableListOf(null, null), missing = { throw IllegalStateException("lookup failed") })
        assertTrue(TextFiles.read(store, "todo.txt") is TextFiles.Read.Unreadable)
        refused { TextFiles.openForEditing(store, "todo.txt") }
        assertEquals(0, store.created)
    }

    @Test
    fun anUncertainAnswerIsUnreadable() {
        val store = FakeStore(mutableListOf(null, null), missing = { false })
        assertTrue(TextFiles.read(store, "todo.txt") is TextFiles.Read.Unreadable)
        refused { TextFiles.write(store, "todo.txt", "", "Buy milk") }
        assertEquals(0, store.created)
    }

    @Test
    fun onlyACertainlyMissingFileIsMade() {
        val store = FakeStore(mutableListOf(null, null), missing = { true })
        assertEquals(TextFiles.Read.Missing, TextFiles.read(store, "todo.txt"))
        TextFiles.write(store, "todo.txt", "", "Buy milk")
        assertEquals(1, store.created)
    }

    @Test
    fun aWholeWriteIsRefusedWhenTheFileChanged() {
        val file = FakeFile("views:\n  - name: All\n")
        refused { TextFiles.write(FakeStore(mutableListOf(file)), "t.base", "views: []\n", "views:\n  - name: Mine\n") }
        assertEquals(0, file.writes)
        refused { TextFiles.saveWhole(file, null, "anything") }
        assertEquals(0, file.writes)
    }

    @Test
    fun anOlderSaveNeverWins() {
        val saves = ExecutorSaveScheduler()
        val file = FakeFile("start")
        val older = CountDownLatch(1)
        val started = CountDownLatch(1)
        // The older save starts and is held; the newer one is scheduled meanwhile on the same thread.
        saves.schedule("a", 0) {
            started.countDown()
            older.await(2, TimeUnit.SECONDS)
            file.setText("older")
        }
        assertTrue(started.await(2, TimeUnit.SECONDS))
        val newer = CountDownLatch(1)
        saves.schedule("a", 0) {
            file.setText("newer")
            newer.countDown()
        }
        older.countDown()
        assertTrue(newer.await(2, TimeUnit.SECONDS))
        saves.shutdown()
        assertEquals("newer", file.text)
        assertFalse(file.text == "older")
    }
}
