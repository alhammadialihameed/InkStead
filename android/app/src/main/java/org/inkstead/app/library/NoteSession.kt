// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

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
    var text: String = note.text()
        private set

    val path: String get() = note.path()

    val title: String get() = note.title()

    val canUndo: Boolean get() = note.canUndo()

    val canRedo: Boolean get() = note.canRedo()

    /** True after an edit until the next save has run. */
    @Volatile
    var dirty: Boolean = false
        private set

    /** Applies the text field's new text. Returns false when nothing changed. */
    fun edit(newText: String): Boolean {
        val change = MarkdownEditing.diff(text, newText) ?: return false
        note.replace(change.start, change.len, change.inserted)
        text = newText
        scheduleSave()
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
        dirty = true
        saver.schedule(note.path(), saveDelayMs) { saveNow() }
    }

    /** Saves on the calling thread. */
    fun saveNow() {
        try {
            note.save()
            dirty = false
        } catch (e: Exception) {
            onSaveFailed(e)
        }
    }

    /** Runs the pending save now (on the save thread), as when the app goes to the background. */
    fun flush() = saver.flush()

    companion object {
        const val SAVE_DELAY_MS = 1000L
    }
}
