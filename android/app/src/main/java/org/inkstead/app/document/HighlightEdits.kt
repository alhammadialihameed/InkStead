// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

/**
 * Saving a highlight edited in the highlight dialog without undoing what another device
 * changed in the meantime.
 *
 * The core's `updateHighlight(id, color, note)` writes both fields. The dialog started from the
 * app's copy of the highlight; when only the color was changed and the note was edited on
 * another device since, writing the dialog's note would silently put the old note back. So
 * each field is written from the dialog only when the user changed it there, and otherwise
 * from the highlight as it is in the document right now.
 */
object HighlightEdits {
    /** The color and note to write: the user's change, else the document's current value. */
    fun resolve(shown: Highlight, current: Highlight?, color: String, note: String): Pair<String, String> {
        val base = current ?: shown
        val newColor = if (color != shown.color) color else base.color
        val newNote = if (note != shown.note) note else base.note
        return newColor to newNote
    }

    /** The highlight as the document has it now, for opening the dialog; [h] when it is gone. */
    fun fresh(doc: DocumentHandle, h: Highlight): Highlight =
        runCatching { doc.highlights().firstOrNull { it.id == h.id } }.getOrNull() ?: h

    /**
     * Reads the highlight again and writes the edit with [resolve]. Call off the main thread.
     * Returns the highlight as saved.
     */
    fun save(doc: DocumentHandle, shown: Highlight, color: String, note: String): Highlight {
        val current = doc.highlights().firstOrNull { it.id == shown.id }
        val (c, n) = resolve(shown, current, color, note)
        doc.updateHighlight(shown.id, c, n)
        return (current ?: shown).copy(color = c, note = n)
    }
}
