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
    private class FakeFile(var body: String) : NoteHandle {
        var writes = 0
        override fun path() = "todo.txt"
        override fun title() = "todo"
        override fun text() = body
        override fun replace(start: Int, len: Int, text: String) {
            this.body = this.body.substring(0, start) + text + this.body.substring(start + len)
            writes++
        }
        override fun setText(text: String) {
            this.body = text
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
        assertEquals("(A) Call the bank\nBuy milk", later.body)
        assertEquals(0, later.writes)
        assertEquals(0, store.created)
    }

    @Test
    fun aLineThatChangedIsRefused() {
        val file = FakeFile("(A) Call the bank\nBuy milk")
        refused { TextFiles.setLine(FakeStore(mutableListOf(file)), "todo.txt", 1, "Buy bread", "Buy bread and eggs") }
        assertEquals("(A) Call the bank\nBuy milk", file.body)
        assertEquals(0, file.writes)
    }

    @Test
    fun theLineThatWasShownIsChanged() {
        val file = FakeFile("(A) Call the bank\r\nBuy milk")
        TextFiles.setLine(FakeStore(mutableListOf(file)), "todo.txt", 1, "Buy milk", "Buy milk and eggs")
        assertEquals("(A) Call the bank\r\nBuy milk and eggs", file.body)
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
        val typed = TextFiles.TypedText(TextFiles.keyOf("/lib/a", "t.txt"), file, "a", Now)
        assertEquals(TextFiles.SaveResult.Saved, typed.saveNow("ab"))
        // Changed on another device: every save from the old text is refused, and the typing is kept by path.
        file.body = "x"
        assertEquals(TextFiles.SaveResult.Refused("x"), typed.saveNow("abc"))
        assertEquals(TextFiles.SaveResult.Refused("x"), typed.saveNow("abcd"))
        assertEquals("x", file.body)
        assertEquals("abcd", TextFiles.unsaved[TextFiles.keyOf("/lib/a", "t.txt")]?.text)
        // Replace with mine, over the file's text that was shown.
        assertEquals(TextFiles.SaveResult.Saved, typed.replaceNow("x", "abcd"))
        assertEquals("abcd", file.body)
        assertFalse(TextFiles.unsaved.containsKey(TextFiles.keyOf("/lib/a", "t.txt")))
        // It changed once more after it was shown: refused again, nothing written.
        file.body = "y"
        assertEquals(TextFiles.SaveResult.Refused("y"), typed.replaceNow("x", "mine"))
        assertEquals("y", file.body)
        // Show the file's text: that is the base now, and the typing is let go.
        typed.takeFile("y")
        assertFalse(TextFiles.unsaved.containsKey(TextFiles.keyOf("/lib/a", "t.txt")))
        assertEquals(TextFiles.SaveResult.Saved, typed.saveNow("y and more"))
    }

    @Test
    fun anOlderSaveNeverWins() {
        TextFiles.unsaved.clear()
        val saves = ExecutorSaveScheduler()
        val file = FakeFile("start")
        val typed = TextFiles.TypedText(TextFiles.keyOf("/lib/a", "todo.txt"), file, "start", saves)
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
        assertEquals("newer", file.body)
        assertEquals(listOf<TextFiles.SaveResult>(TextFiles.SaveResult.Saved), results.toList())
        assertFalse(TextFiles.unsaved.containsKey(TextFiles.keyOf("/lib/a", "todo.txt")))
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

    @Test
    fun keptTypingBelongsToItsLibraryAndKeepsWhatItWasRefusedAgainst() {
        TextFiles.unsaved.clear()
        val file = FakeFile("a")
        val key = TextFiles.keyOf("/lib/a", "todo.txt")
        val typed = TextFiles.TypedText(key, file, "a", Now)
        file.body = "x"
        assertEquals(TextFiles.SaveResult.Refused("x"), typed.saveNow("a and mine"))
        // Another library with a file at the same path doesn't see it.
        assertEquals(TextFiles.Opened("other", "other", null), TextFiles.reopen(TextFiles.keyOf("/lib/b", "todo.txt"), "other"))
        // Reopened here: the typing comes back with its old base, so a keystroke is still refused.
        val shown = TextFiles.reopen(key, "x")
        assertEquals(TextFiles.Opened("a and mine", "a", "x"), shown)
        val again = TextFiles.TypedText(key, file, shown.base, Now)
        assertEquals(TextFiles.SaveResult.Refused("x"), again.saveNow("a and mine, more"))
        assertEquals("x", file.body)
        // Only Replace with mine writes it.
        assertEquals(TextFiles.SaveResult.Saved, again.replaceNow("x", "a and mine, more"))
        assertEquals("a and mine, more", file.body)
    }

    @Test
    fun aLineIsFoundAgainOnlyByItsExactText() {
        val text = "(A) Call Sam\nBuy milk\nWrite report"
        assertEquals(1, TextFiles.findLine(text, 1, "Buy milk"))
        // A line added above: found at its new place.
        assertEquals(2, TextFiles.findLine("New task\n$text", 1, "Buy milk"))
        // Changed elsewhere, or gone: not certain, never another task.
        assertEquals(null, TextFiles.findLine("(A) Call Sam\nBuy oat milk\nWrite report", 1, "Buy milk"))
        // There twice somewhere else: not certain either.
        assertEquals(null, TextFiles.findLine("Buy milk\nx\nWrite report\nBuy milk", 1, "Buy milk"))
    }

    @Test
    fun aChoiceSaveIsRefusedWhenTheFileChangedAndThenReplaces() {
        val file = FakeFile("views:\n  - name: Theirs\n")
        val r = TextFiles.saveOver(FakeStore(mutableListOf(file, file)), "t.base", "views: []\n", "views:\n  - name: Mine\n")
        assertEquals(TextFiles.SaveResult.Refused("views:\n  - name: Theirs\n"), r)
        assertEquals(0, file.writes)
        val again = TextFiles.saveOver(FakeStore(mutableListOf(file)), "t.base", "views:\n  - name: Theirs\n", "views:\n  - name: Mine\n")
        assertEquals(TextFiles.SaveResult.Saved, again)
        assertEquals("views:\n  - name: Mine\n", file.body)
    }
}
