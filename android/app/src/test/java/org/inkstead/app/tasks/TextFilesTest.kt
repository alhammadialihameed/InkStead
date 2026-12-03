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

    /** Runs every save at once, on the caller's thread. */
    private object Now : org.inkstead.app.ink.SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
        override fun flush() = Unit
        override fun shutdown() = Unit
    }

    private fun TextFiles.TypedText.saveNow(text: String): TextFiles.SaveResult {
        var result: TextFiles.SaveResult? = null
        save(text, 0) { result = it }
        return result!!
    }

    private fun TextFiles.TypedText.replaceNow(file: String, text: String): TextFiles.SaveResult {
        var result: TextFiles.SaveResult? = null
        replace(file, text) { result = it }
        return result!!
    }

    @Test
    fun typingIsKeptAfterTheFileChangedElsewhereAndCanReplaceIt() {
        TextFiles.unsaved.clear()
        val file = FakeFile("a")
        val typed = TextFiles.TypedText("t.txt", file, "a", Now)
        assertEquals(TextFiles.SaveResult.Saved, typed.saveNow("ab"))
        // Changed on another device: every save from the old text is refused, and the typing is kept by path.
        file.text = "x"
        assertEquals(TextFiles.SaveResult.Refused("x"), typed.saveNow("abc"))
        assertEquals(TextFiles.SaveResult.Refused("x"), typed.saveNow("abcd"))
        assertEquals("x", file.text)
        assertEquals("abcd", TextFiles.unsaved["t.txt"])
        // Replace with mine, over the file's text that was shown.
        assertEquals(TextFiles.SaveResult.Saved, typed.replaceNow("x", "abcd"))
        assertEquals("abcd", file.text)
        assertFalse(TextFiles.unsaved.containsKey("t.txt"))
        // It changed once more after it was shown: refused again, nothing written.
        file.text = "y"
        assertEquals(TextFiles.SaveResult.Refused("y"), typed.replaceNow("x", "mine"))
        assertEquals("y", file.text)
        // Show the file's text: that is the base now, and the typing is let go.
        typed.takeFile("y")
        assertFalse(TextFiles.unsaved.containsKey("t.txt"))
        assertEquals(TextFiles.SaveResult.Saved, typed.saveNow("y and more"))
    }

    @Test
    fun anOlderSaveNeverWins() {
        TextFiles.unsaved.clear()
        val saves = ExecutorSaveScheduler()
        val file = FakeFile("start")
        val typed = TextFiles.TypedText("todo.txt", file, "start", saves)
        val results = java.util.Collections.synchronizedList(ArrayList<TextFiles.SaveResult>())
        val done = CountDownLatch(1)
        // A slower save of older text, then the newer text: only the newer one runs, and nothing is refused.
        typed.save("older", 300) { results += it }
        typed.save("newer", 0) {
            results += it
            done.countDown()
        }
        assertTrue(done.await(2, TimeUnit.SECONDS))
        Thread.sleep(500)
        saves.shutdown()
        assertEquals("newer", file.text)
        assertEquals(listOf<TextFiles.SaveResult>(TextFiles.SaveResult.Saved), results.toList())
        assertFalse(TextFiles.unsaved.containsKey("todo.txt"))
    }

    /** Adding a task or a day, or archiving, goes through the core, which would make a file it can't find. */
    @Test
    fun aCoreWriteNeedsAFileThatCanBeReadOrIsCertainlyMissing() {
        refused { TextFiles.requireReadable(FakeStore(mutableListOf(null)), "todo.txt") }
        TextFiles.requireReadable(FakeStore(mutableListOf(null), missing = { true }), "todo.txt")
        TextFiles.requireReadable(FakeStore(mutableListOf(FakeFile("x"))), "todo.txt")
    }

    @Test
    fun aFileIsCertainlyMissingOnlyWhenEverythingAgrees() {
        val settled = TextFiles.CloudState(reachable = true, checking = false, bringing = false)
        assertTrue(TextFiles.certainlyMissing(false, arrayOf("done.txt"), "todo.txt", null))
        assertTrue(TextFiles.certainlyMissing(false, emptyArray(), "todo.txt", settled))
        // The core finds it, or the folder can't be listed.
        assertFalse(TextFiles.certainlyMissing(true, emptyArray(), "todo.txt", null))
        assertFalse(TextFiles.certainlyMissing(false, null, "todo.txt", null))
        // The name is there in another case or another Unicode form.
        assertFalse(TextFiles.certainlyMissing(false, arrayOf("TODO.TXT"), "todo.txt", null))
        assertFalse(TextFiles.certainlyMissing(false, arrayOf("cafe\u0301.txt"), "caf\u00e9.txt", null))
        // A cloud folder that is unreachable, still checking or still bringing files.
        assertFalse(TextFiles.certainlyMissing(false, emptyArray(), "todo.txt", settled.copy(reachable = false)))
        assertFalse(TextFiles.certainlyMissing(false, emptyArray(), "todo.txt", settled.copy(checking = true)))
        assertFalse(TextFiles.certainlyMissing(false, emptyArray(), "todo.txt", settled.copy(bringing = true)))
    }
}
