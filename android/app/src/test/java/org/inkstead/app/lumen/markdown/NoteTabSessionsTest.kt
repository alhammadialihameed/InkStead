// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import java.io.IOException
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import org.inkstead.app.ink.ExecutorSaveScheduler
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
    private class FakeNote(var path: String, text: String) : NoteHandle {
        @Volatile var current = text
        @Volatile var disk = text
        @Volatile var failSave = false
        var retired = false
        var failRemote = false
        override fun retiredByLock() = retired
        @Volatile var onSaveEntered: (() -> Unit)? = null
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
        override fun takeRemoteEdits(): List<RemoteTextEdit> {
            if (failRemote) throw IOException("remote unavailable")
            return remote.toList().also { remote.clear() }
        }
        override fun save() {
            onSaveEntered?.invoke()
            if (failSave) throw IOException("disk unavailable")
            disk = current
        }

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

    @Test fun repeatedRenameMoveAndUndoKeepOneSessionAndItsPlace() {
        val n = note("A.md")
        val tabs = tabs()
        val tab = tabs.acquire(n.path)!!
        val place = NoteTabPlace(2, 4, 17)
        tabs.setPlace(n.path, place, tab.session)
        for (next in listOf("B.md", "C.md", "Folder/C.md", "C.md", "B.md")) {
            val old = n.path
            tab.session.edit("edited before moving to $next")
            tab.session.relocate(old) { n.path = next }
            tabs.relocated(old, next, tab.session)
            assertSame(tab, tabs.acquire(next))
            tabs.leave(old, tab.session)
            tabs.setPlace(old, NoteTabPlace(0, 0, 0), tab.session)
            tabs.keepOnly(listOf(next))
            assertEquals(setOf(next), tabs.openPaths)
            assertEquals(mapOf(next to place), tabs.places())
            assertEquals(tab.session.text, n.disk)
            assertTrue(tab.session.canUndo)
            assertTrue(tabs.isHeld(next))
        }
        tabs.leave(n.path)
        tabs.releaseAll()
        assertEquals(listOf("B.md"), closedPaths)
        assertEquals(1, opens)
    }

    @Test fun failedSaveOrMoveKeepsEditsAndLockPreventsRelocation() {
        val n = note("A.md")
        val tabs = tabs()
        val session = tabs.acquire(n.path)!!.session
        session.edit("pending")
        n.failSave = true
        var attempted = false
        assertTrue(runCatching { session.relocate(n.path) { attempted = true } }.isFailure)
        assertFalse(attempted)
        assertTrue(session.dirty)
        n.failSave = false
        assertTrue(runCatching { session.relocate(n.path) { throw IOException() } }.isFailure)
        assertEquals("pending", n.disk)
        assertEquals("pending", session.text)
        assertEquals(setOf("A.md"), tabs.openPaths)
        n.retired = true
        assertTrue(runCatching { session.relocate(n.path) { attempted = true } }.isFailure)
        assertFalse(attempted)
        tabs.relocated(n.path, "B.md", session)
        assertTrue(tabs.openPaths.isEmpty())
        assertEquals("", session.text)
    }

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

    /** A test main-thread queue so async ExecutorSaveScheduler completions run deterministically. */
    private class MainQueue {
        private val queue = ConcurrentLinkedQueue<() -> Unit>()
        fun post(task: () -> Unit) { queue.add(task) }
        fun drainUntil(timeoutMs: Long = 3_000, done: () -> Boolean) {
            val deadline = System.currentTimeMillis() + timeoutMs
            while (System.currentTimeMillis() < deadline) {
                while (true) {
                    val next = queue.poll() ?: break
                    next()
                }
                if (done()) return
                Thread.sleep(5)
            }
            while (true) {
                val next = queue.poll() ?: break
                next()
            }
        }
    }

    private fun asyncTabs(
        main: MainQueue,
        limit: Int = NoteTabSessions.LIMIT,
        fallbackSaveFailed: (Throwable) -> Unit = {},
    ): NoteTabSessions {
        lateinit var holder: NoteTabSessions
        holder = NoteTabSessions(
            open = { path ->
                val n = notes[path] ?: return@NoteTabSessions null
                opens++
                val saver = ExecutorSaveScheduler()
                NoteTabSession(NoteSession(n, saver, onSaveFailed = { e -> main.post { holder.onSaveFailed(e) } }, saveDelayMs = 1_000), saver)
            },
            closed = { closedPaths += it },
            limit = limit,
            dispatch = main::post,
            fallbackSaveFailed = fallbackSaveFailed,
        )
        return holder
    }

    @Test fun asyncCloseWaitsForFlushAndRapidReopenKeepsSessionAndEdits() {
        val main = MainQueue()
        val a = note("A.md", "# A\n")
        val saveStarted = CountDownLatch(1)
        val allowSave = CountDownLatch(1)
        val armed = AtomicBoolean(true)
        a.onSaveEntered = {
            if (armed.compareAndSet(true, false)) {
                saveStarted.countDown()
                assertTrue(allowSave.await(3, TimeUnit.SECONDS))
            }
        }
        val tabs = asyncTabs(main)
        val first = tabs.acquire("A.md")!!
        first.session.edit("# A\nwritten before close")
        tabs.keepOnly(emptyList())
        tabs.leave("A.md")

        // The async save is still running: the tab stays live and closed() has not fired yet.
        assertTrue(saveStarted.await(3, TimeUnit.SECONDS))
        assertTrue("A.md" in tabs.openPaths)
        assertTrue(closedPaths.isEmpty())

        // Rapid reopen while the close flush is in flight returns the exact same session without reopening from disk.
        val reopened = tabs.acquire("A.md")!!
        assertSame(first, reopened)
        assertEquals(1, opens)
        allowSave.countDown()

        // Even after the in-flight flush finishes, the cancelled close must not shut down the reopened session.
        main.drainUntil { !reopened.session.dirty }
        assertTrue("A.md" in tabs.openPaths)
        assertTrue(closedPaths.isEmpty())
        reopened.session.edit("# A\nwritten before close\nand after reopen")
        tabs.keepOnly(emptyList())
        tabs.leave("A.md")
        main.drainUntil { "A.md" in closedPaths }
        assertEquals("# A\nwritten before close\nand after reopen", a.disk)
        assertFalse("A.md" in tabs.openPaths)
    }

    @Test fun asyncLateSaveFailureOnCloseKeepsDirtySessionUntilRetrySucceeds() {
        val main = MainQueue()
        val a = note("A.md", "# A\n")
        a.failSave = true
        val errors = ArrayList<Throwable>()
        val tabs = asyncTabs(main, fallbackSaveFailed = { errors += it })

        val session = tabs.acquire("A.md")!!
        session.session.edit("# A\nunsaved words")
        tabs.keepOnly(emptyList())
        tabs.leave("A.md")

        main.drainUntil { errors.isNotEmpty() }
        // Late save failure must not drop the session or run closed() on stale disk content.
        assertTrue("A.md" in tabs.openPaths)
        assertTrue("A.md" in tabs.unsavedPaths)
        assertTrue(closedPaths.isEmpty())
        assertEquals("# A\n", a.disk)

        // Reopening returns the same dirty session with its text and undo intact.
        val reopened = tabs.acquire("A.md")!!
        assertSame(session, reopened)
        assertEquals("# A\nunsaved words", reopened.session.text)
        assertTrue(reopened.session.canUndo)
        tabs.keepOnly(emptyList())
        tabs.leave("A.md")
        main.drainUntil { errors.size >= 2 }
        assertTrue("A.md" in tabs.openPaths)

        // Once storage recovers, flushAll() retries the save, persists the edit, and finishes closing.
        a.failSave = false
        tabs.flushAll()
        main.drainUntil { "A.md" in closedPaths }
        assertEquals("# A\nunsaved words", a.disk)
        assertFalse("A.md" in tabs.openPaths)
        assertTrue(tabs.unsavedPaths.isEmpty())
    }

    @Test fun asyncLateSaveFailureOnEvictionKeepsDirtySessionAndNeverDropsEdits() {
        val main = MainQueue()
        val n1 = note("N1.md", "# N1\n")
        note("N2.md", "# N2\n")
        note("N3.md", "# N3\n")
        n1.failSave = true
        val errors = ArrayList<Throwable>()
        val tabs = asyncTabs(main, limit = 2, fallbackSaveFailed = { errors += it })

        val s1 = tabs.acquire("N1.md")!!
        s1.session.edit("# N1\ncritical draft")
        tabs.leave("N1.md")
        main.drainUntil { errors.isNotEmpty() }

        tabs.acquire("N2.md")!!
        tabs.leave("N2.md")
        tabs.acquire("N3.md")!!
        tabs.leave("N3.md")
        main.drainUntil { errors.size >= 2 }

        // Eviction could not save N1, so N1 stays live and its edits are not silently lost.
        assertTrue("N1.md" in tabs.openPaths)
        assertTrue("N1.md" in tabs.unsavedPaths)
        assertTrue(closedPaths.isEmpty())
        assertSame(s1, tabs.acquire("N1.md"))
        tabs.leave("N1.md")

        // Recovery via flushAll() saves N1 and evicts cleanly down to the limit.
        n1.failSave = false
        tabs.flushAll()
        main.drainUntil { closedPaths.size == 1 }
        assertEquals("# N1\ncritical draft", n1.disk)
        assertEquals(2, tabs.openPaths.size)
        assertTrue(tabs.unsavedPaths.isEmpty())
    }

    @Test fun asyncRapidReopenDuringEvictionCancelsEvictionAndPreservesUndo() {
        val main = MainQueue()
        val n1 = note("N1.md", "# N1\n")
        note("N2.md", "# N2\n")
        note("N3.md", "# N3\n")
        val tabs = asyncTabs(main, limit = 2)

        val s1 = tabs.acquire("N1.md")!!
        s1.session.edit("# N1\nfirst draft")
        tabs.leave("N1.md")
        main.drainUntil { !s1.session.dirty }

        val evictStarted = CountDownLatch(1)
        val allowEvict = CountDownLatch(1)
        val armed = AtomicBoolean(true)
        n1.onSaveEntered = {
            if (armed.compareAndSet(true, false)) {
                evictStarted.countDown()
                assertTrue(allowEvict.await(3, TimeUnit.SECONDS))
            }
        }
        // Dirty N1 again without waiting so its eviction flush blocks on the latch.
        tabs.acquire("N1.md")!!.session.edit("# N1\nsecond draft")
        // Leave without blocking: make N1 the eldest after N2 and N3.
        tabs.leave("N1.md")
        assertTrue(evictStarted.await(3, TimeUnit.SECONDS))
        tabs.acquire("N2.md")!!
        tabs.leave("N2.md")
        tabs.acquire("N3.md")!!
        tabs.leave("N3.md")

        // Rapidly reopen N1 while its eviction flush is still running.
        val back = tabs.acquire("N1.md")!!
        assertSame(s1, back)
        assertTrue(back.session.canUndo)
        allowEvict.countDown()
        main.drainUntil { !back.session.dirty }
        assertTrue("N1.md" in tabs.openPaths)
        assertFalse("N1.md" in closedPaths)
        back.session.undo()
        assertEquals("# N1\nfirst draft", back.session.text)
        tabs.leave("N1.md")
        tabs.releaseAll()
        main.drainUntil { tabs.openPaths.isEmpty() }
    }

    @Test fun remoteEditWhileInBackWithLocalUnsavedEditPreservesBothAndUndo() {
        val n = note("A.md", "Hello world")
        n.failSave = true
        val tabs = tabs()
        val a = tabs.acquire("A.md")!!
        a.session.edit("Hello world!")
        tabs.setPlace("A.md", NoteTabPlace(12, 12, 50))
        tabs.leave("A.md")
        assertTrue(a.session.dirty)

        // Another device inserts a prefix while tab A is in the back.
        n.fromElsewhere(0, ">> ")
        val place = NoteTabSessions.catchUp(a.session, tabs.place("A.md"))
        assertEquals(">> Hello world!", a.session.text)
        assertEquals(NoteTabPlace(15, 15, 50), place)

        // Storage recovers and saves cleanly with both remote and local edits.
        n.failSave = false
        tabs.flushAll()
        assertEquals(">> Hello world!", n.disk)
        assertFalse(a.session.dirty)
    }

    @Test fun aSettingsChangeCannotDropADirtyLiveHandle() {
        val path = "Diary.md.age"
        val secret = note(path)
        secret.failSave = true
        val tabs = tabs()
        val session = tabs.acquire(path)!!.session
        session.edit("private")
        tabs.leave(path)
        tabs.releaseWhere { it == path }
        assertEquals(setOf(path), tabs.unsavedPaths)
        secret.failSave = false
        tabs.flushAll()
        assertEquals("private", secret.disk)
        assertTrue(tabs.openPaths.isEmpty())
    }

    @Test fun aRetiredHandleClearsImmediatelyAndLateLeaveCannotReleaseTheNewEditor() {
        val path = "Diary.md.age"
        val secret = note(path)
        val tabs = tabs()
        val session = tabs.acquire(path)!!.session
        session.edit("private")
        tabs.setPlace(path, NoteTabPlace(1, 1, 12))
        secret.retired = true
        secret.onSaveEntered = { error("saving after lock") }
        tabs.releaseWhere { it == path }
        assertEquals("", session.text)
        assertNull(tabs.place(path))
        assertTrue(tabs.openPaths.isEmpty())
        assertTrue(closedPaths.isEmpty())
        note(path, "recovered")
        val fresh = tabs.acquire(path)!!
        tabs.leave(path, session)
        assertTrue(tabs.isHeld(path))
        assertEquals("recovered", fresh.session.text)
    }

    @Test fun aStaleCompletionCannotConsumeANewerCloseOfTheSameSession() {
        val path = "A.md"
        val saver = Saver()
        val tab = NoteTabSession(NoteSession(note(path), saver), saver)
        val callbacks = ArrayDeque<() -> Unit>()
        val tabs = NoteTabSessions(open = { tab }, dispatch = { callbacks.addLast(it) })
        repeat(2) {
            tabs.acquire(path)
            tabs.leave(path)
            tabs.release(path)
        }
        callbacks.removeFirst()()
        assertFalse(saver.down)
        callbacks.removeFirst()()
        assertTrue(saver.down)
    }

    @Test(expected = IOException::class)
    fun catchUpReportsUnreadableRemoteChanges() {
        val n = note("A.md")
        val session = tabs().acquire("A.md")!!.session
        n.failRemote = true
        NoteTabSessions.catchUp(session, null)
    }

    @Test fun concurrentEditDuringAsyncSaveKeepsSessionDirtyUntilLatestSaves() {
        val n = note("A.md", "# A\n")
        val firstSaveEntered = CountDownLatch(1)
        val allowFirstSave = CountDownLatch(1)
        val armed = AtomicBoolean(true)
        n.onSaveEntered = {
            if (armed.compareAndSet(true, false)) {
                firstSaveEntered.countDown()
                assertTrue(allowFirstSave.await(3, TimeUnit.SECONDS))
            }
        }
        val saver = ExecutorSaveScheduler()
        val session = NoteSession(n, saver, saveDelayMs = 1_000)
        session.edit("# A\nv1")
        session.flush()
        assertTrue(firstSaveEntered.await(3, TimeUnit.SECONDS))

        // Second edit arrives while the first save is still running.
        session.edit("# A\nv2")
        allowFirstSave.countDown()
        // Wait for the first save to finish; session must stay dirty until v2 is flushed.
        val doneFirst = CountDownLatch(1)
        saver.afterFlush { doneFirst.countDown() }
        assertTrue(doneFirst.await(3, TimeUnit.SECONDS))
        assertEquals("# A\nv2", n.disk)
        assertFalse(session.dirty)
        saver.shutdown()
    }
}
