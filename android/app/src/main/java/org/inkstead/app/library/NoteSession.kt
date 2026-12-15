// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import java.util.concurrent.atomic.AtomicLong
import org.inkstead.app.ink.SaveScheduler

/**
 * The open Markdown note behind the editor. Edits arrive as whole new texts from the text field;
 * the session passes the smallest replacement to the core (one undo step each) and saves one
 * second after the last edit, on the save thread. Undo and redo come from the core, so they
 * never revert changes made elsewhere.
 *
 * Call [edit], [undo] and [redo] from one thread (the main thread in the app).
 */
class NoteSession(
    private val note: NoteHandle,
    private val saver: SaveScheduler,
    private val onSaveFailed: (Throwable) -> Unit = {},
    private val saveDelayMs: Long = SAVE_DELAY_MS,
) {
    init {
        // The text read next already holds everything other devices sent so far.
        note.takeRemoteEdits()
    }

    var text: String = note.text()
        private set

    val retiredByLock: Boolean get() = note.retiredByLock()

    fun clearAfterLock() {
        onSaved = {}
        text = ""
    }

    val path: String get() = note.path()

    val title: String get() = note.title()

    val canUndo: Boolean get() = note.canUndo()

    val canRedo: Boolean get() = note.canRedo()

    /** Called on the save thread after each save, for TalkBack's "Saved" (UI-20). */
    @Volatile
    var onSaved: () -> Unit = {}

    // A scheduled save belongs to the handle even if the core moves it before the timer fires.
    private val saveKey = note.path()
    private val editVersion = AtomicLong(0L)
    private val savedVersion = AtomicLong(0L)

    /** True after an edit until a save covering that edit has succeeded. */
    val dirty: Boolean get() = savedVersion.get() < editVersion.get()

    /** Applies the text field's new text. Returns false when nothing changed. */
    fun edit(newText: String): Boolean {
        val change = MarkdownEditing.diff(text, newText) ?: return false
        try {
            note.replace(change.start, change.len, change.inserted)
        } catch (e: Exception) {
            if (!retiredByLock) throw e
            clearAfterLock()
            return false
        }
        text = newText
        scheduleSave()
        return true
    }

    /**
     * Takes in what other devices changed since the last call and returns the new text and
     * selection for [selStart] and [selEnd], or null when nothing arrived. The cursor stays on
     * the same text (SYN-11). Unsaved local edits are already in the core, so nothing is lost.
     */
    fun applyRemote(selStart: Int, selEnd: Int): RemoteEdits.Result? {
        val edits = note.takeRemoteEdits()
        if (edits.isEmpty()) return null
        var result = RemoteEdits.apply(text, selStart, selEnd, edits)
        val actual = note.text()
        if (result.text != actual) {
            // The edits were made against a text this session never saw. Fall back to the
            // smallest difference, which keeps the cursor in place around it.
            val change = MarkdownEditing.diff(text, actual)
            result = if (change == null) {
                RemoteEdits.Result(actual, selStart.coerceAtMost(actual.length), selEnd.coerceAtMost(actual.length))
            } else {
                RemoteEdits.apply(text, selStart, selEnd, listOf(RemoteTextEdit(change.start, change.len, change.inserted)))
            }
        }
        text = result.text
        return result
    }

    /**
     * "Update the note" (DOC-16): the merged text from the web, applied part by part so highlights and handwriting
     * stay. One undo step; the core keeps the text from before as a version. Returns false when nothing changed.
     */
    fun setTextInParts(newText: String): Boolean {
        if (newText == text) return false
        note.setTextInParts(newText)
        text = note.text()
        scheduleSave()
        return true
    }

    /**
     * Takes in a change the core made to the open note itself (AUD-23: a view copied to its end, one undo step in the
     * note). Returns false when the text is the same.
     */
    fun takeCoreEdit(): Boolean = try {
        note.takeRemoteEdits()
        readCoreText()
    } catch (e: Exception) {
        if (!retiredByLock) onSaveFailed(e)
        false
    }

    /** The caller already consumed remote edits and handles a failed read. */
    internal fun readCoreText(): Boolean {
        val actual = note.text()
        if (actual == text) return false
        text = actual
        return true
    }

    /** Undoes the last edit; returns where the cursor goes, or null when there was nothing. */
    fun undo(): Int? = step { note.undo() }

    fun redo(): Int? = step { note.redo() }

    private fun step(action: () -> Boolean): Int? {
        if (!action()) return null
        val before = text
        text = note.text()
        scheduleSave()
        val change = MarkdownEditing.diff(before, text) ?: return null
        return change.start + change.inserted.length
    }

    private fun scheduleSave() {
        editVersion.incrementAndGet()
        saver.schedule(saveKey, saveDelayMs) { saveNow() }
    }

    /** Takes the note's text again after the core changed it (a restored version, ORG-12). */
    fun reload(): String {
        text = note.text()
        savedVersion.set(editVersion.get())
        return text
    }

    /** Keep delayed saves out of the interval between moving the file and rebasing its open core handle. */
    @Synchronized
    internal fun <T> relocate(from: String, operation: () -> T): T {
        check(!retiredByLock && path == from)
        if (dirty) saveNow()
        check(!dirty && !retiredByLock)
        return operation()
    }

    /** Saves on the calling thread. */
    @Synchronized
    fun saveNow() {
        if (retiredByLock) return
        val version = editVersion.get()
        try {
            note.save()
            savedVersion.updateAndGet { maxOf(it, version) }
            saver.saved(saveKey, true)
            onSaved()
        } catch (e: Exception) {
            if (retiredByLock) return
            saver.saved(saveKey, false)
            onSaveFailed(e)
        }
    }

    /** Runs the pending save now (on the save thread), retrying if a previous save failed. */
    fun flush() {
        if (dirty) saver.schedule(saveKey, 0) { saveNow() }
        saver.flush()
    }

    companion object {
        const val SAVE_DELAY_MS = 1000L
    }
}
