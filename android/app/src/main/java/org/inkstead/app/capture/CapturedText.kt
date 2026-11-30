// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.library.NoteHandle
import org.inkstead.app.library.NoteSession

/**
 * [OneText] over one note. It reads the note once, when it is made, so nothing that sync adds later shows. [onText] gets
 * the text after each edit, and [onSaved] whether all of it is saved, on [onMain]. Failed saves are tried again, as
 * [NumberedSaves] does. Main thread. Closing saves what is left.
 */
internal class CapturedText(
    private val note: NoteHandle,
    saver: SaveScheduler,
    onMain: (() -> Unit) -> Unit,
    private val onText: (String) -> Unit,
    onSaved: (Boolean) -> Unit,
) : OneText {
    /** Only for the edits: the saving is done here. */
    private val session = NoteSession(
        note,
        object : SaveScheduler {
            override fun schedule(key: String, delayMs: Long, task: () -> Unit) = Unit
            override fun flush() = Unit
            override fun shutdown() = Unit
        },
    )
    private val saves = NumberedSaves(saver, note::save, onMain, onSaved)

    override val text: String get() = session.text

    override fun edit(text: String) {
        if (!session.edit(text)) return
        onText(session.text)
        saves.changed()
    }

    fun save() = saves.save()

    fun close() = saves.close()
}
