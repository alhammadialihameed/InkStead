// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.knowledge.knowledge
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.NoteHandle
import java.util.concurrent.atomic.AtomicLong

/*
 * How a limited quick note is saved. The page and the text field only hold what was written there. All reading and
 * writing of notes is here, on one save thread, and nothing read here ever goes to the screen.
 *
 * Before each write and each save, the note is checked. When it isn't the same note any more, or doesn't have exactly
 * what was last written from here, nothing more is written to it. What was written goes into a new note, and both stay.
 *
 * The core can't check and write in one step. So something can still come in right after a check:
 * - between the first check and the write. The second check sees that, and nothing is saved from here. But the write
 *   may then have changed the other text in memory, and whoever else has that note open can save it;
 * - between the second check and the save. The save then writes whatever the note has at that moment.
 */

/** Everything that was written in one quick note. */
internal sealed interface Written {
    data class Text(val text: String) : Written

    data class Ink(val strokes: List<OwnStroke>) : Written
}

/** The note isn't the one that was last written to, or it can't be told. Nothing was saved. */
internal class ChangedElsewhere : Exception("The note has changed elsewhere")

/** One note that is written to. On one thread at a time. */
internal interface NoteTarget {
    /** Makes the note hold [written], and saves it. Throws [ChangedElsewhere] when it isn't safe to write there. */
    fun write(written: Written)

    /** Whether the note that is there now holds just [written], as it was last written from here. */
    fun holdsJust(written: Written): Boolean
}

/**
 * Writes the text of [note]. [atPath] opens the note's path again and gives the text there, or null when there is none.
 * While [note] is still the note at its path, that gives the same text, also before it's saved.
 */
internal class TextTarget(private val note: NoteHandle, private val atPath: () -> String?) : NoteTarget {
    /** The text as it was last written from here. */
    private var last = note.text()

    private fun isStill(text: String) = note.text() == text && atPath() == text

    override fun write(written: Written) {
        val text = (written as Written.Text).text
        if (!isStill(last)) throw ChangedElsewhere()
        MarkdownEditing.diff(last, text)?.let { change ->
            try {
                note.replace(change.start, change.len, change.inserted)
            } catch (e: Exception) {
                // The text got shorter right after the check.
                throw ChangedElsewhere()
            }
            if (!isStill(text)) throw ChangedElsewhere()
            // Before the save: when that fails, this is still what was written from here.
            last = text
        }
        note.save()
    }

    override fun holdsJust(written: Written): Boolean = written is Written.Text && written.text == last && isStill(last)
}

/**
 * Writes the strokes of one page. [found] opens the notebook and page again and gives the ids of their strokes, or
 * null when they aren't where they were. Strokes from elsewhere stay as they are.
 */
internal class InkTarget(private val handle: InkPageHandle, private val found: () -> Set<String>?) : NoteTarget {
    /** The id in the note of each stroke that was written from here. */
    private val ids = HashMap<OwnStroke, String>()

    override fun write(written: Written) {
        val strokes = (written as Written.Ink).strokes
        if (found()?.containsAll(ids.values) != true) throw ChangedElsewhere()
        val gone = ids.filterKeys { it !in strokes }
        if (gone.isNotEmpty()) {
            handle.delete(gone.values.toList())
            ids -= gone.keys
        }
        val style = PenDefaults.defaultStyle(PenTool.Ballpoint)
        for (stroke in strokes) if (stroke !in ids) ids[stroke] = handle.addStroke(style, stroke.points).id
        val now = found()
        if (now == null || !now.containsAll(ids.values) || gone.values.any { it in now }) throw ChangedElsewhere()
        handle.save()
    }

    override fun holdsJust(written: Written): Boolean =
        written is Written.Ink && written.strokes.toSet() == ids.keys && found() == ids.values.toSet()
}

/** Opens and makes notes for quick capture. Not on the main thread, except to open a note that is already loaded. */
internal class CaptureNotes(private val repository: InkRepository, private val via: String) {
    private val library get() = repository.library

    /** A new note and its first page's size, which only a notebook has. */
    class Opened(val target: NoteTarget, val text: String?, val width: Float, val height: Float)

    /** Opens [item] only when it is still new and empty, so nothing from elsewhere is in it. Otherwise null. */
    fun openNew(item: LibraryItem): Opened? = if (item.notebookId == null) {
        val note = library.openNote(item.path)
        runCatching { note.takeRemoteEdits() }
        val text = note.text()
        if (isNewText(text, item.name)) Opened(textTarget(item, note), text, 0f, 0f) else null
    } else {
        val notebook = library.openNotebook(item.notebookId)
        val pages = notebook.pages()
        val handle = pages.singleOrNull()?.let { notebook.openPage(it.id) }
        if (handle == null || library.item(item.path).notebookId != item.notebookId || handle.strokes().isNotEmpty()) {
            null
        } else {
            val size = handle.summary()
            Opened(inkTarget(item, item.notebookId, handle, size.id), null, size.width, size.height)
        }
    }

    /** A note that was made but couldn't be opened yet, so each try doesn't make another one. */
    private var made: LibraryItem? = null

    /** Makes a new note for [written], still empty. */
    @Synchronized
    fun make(written: Written): Pair<LibraryItem, NoteTarget> {
        val item = made ?: repository.knowledge.quickCapture(if (written is Written.Ink) "notebook" else "note", via).also { made = it }
        val target = openNew(item)?.target
        made = null
        // Something else is in it already. It stays, and the next try makes another one.
        return item to (target ?: throw ChangedElsewhere())
    }

    private fun textTarget(item: LibraryItem, note: NoteHandle) = TextTarget(note) {
        // The stub core opens its own copy each time, so only the real one can say whether it's the same note.
        if (repository.core.isNative) runCatching { library.openNote(item.path).text() }.getOrNull() else note.text()
    }

    private fun inkTarget(item: LibraryItem, notebookId: String, handle: InkPageHandle, pageId: String) = InkTarget(handle) {
        runCatching {
            val isThere = library.item(item.path).notebookId == notebookId
            val notebook = library.openNotebook(notebookId)
            if (!isThere || notebook.pages().none { it.id == pageId }) null else notebook.openPage(pageId).strokes().map { it.id }.toSet()
        }.getOrNull()
    }

    companion object {
        /** A new note has nothing in it, or only its name as its title. Its file's name may have a number after that. */
        fun isNewText(found: String, name: String): Boolean {
            if (found.isBlank()) return true
            val title = found.removeSuffix("\n").removePrefix("# ")
            if (found.removeSuffix("\n") != "# $title" || '\n' in title) return false
            return title == name || Regex(Regex.escape(title) + " \\(?[0-9]+\\)?").matches(name)
        }
    }
}

/**
 * Writes to one note, and goes on in a new one ([make]) when that has changed elsewhere. The old one stays as it is.
 * [onMoved] gets the new note. Safe on any thread.
 */
internal class CaptureWriter(
    private var target: NoteTarget,
    private val make: (Written) -> Pair<LibraryItem, NoteTarget>,
    private val onMoved: (LibraryItem) -> Unit,
) {
    @Synchronized
    fun write(written: Written) {
        try {
            target.write(written)
        } catch (e: ChangedElsewhere) {
            val (item, next) = make(written)
            // From here on, also when this write fails: the next try goes on there, and doesn't make another one.
            target = next
            onMoved(item)
            next.write(written)
        }
    }

    @Synchronized
    fun holdsJust(written: Written): Boolean = target.holdsJust(written)
}

/**
 * Saves one note. Each change has a number, and a save only counts for the changes made before it began. So a failed
 * save is always tried again, also when an earlier one worked while the person was writing. [onSaved] gets whether
 * everything is saved now, on [onMain]. Main thread, but [write] runs on [saver], one at a time.
 */
internal class NumberedSaves(
    private val saver: SaveScheduler,
    private val write: () -> Unit,
    private val onMain: (() -> Unit) -> Unit,
    private val onSaved: (Boolean) -> Unit,
) {
    private val key = "capture-${numbers.incrementAndGet()}"

    @Volatile
    private var changes = 0

    @Volatile
    private var savedUpTo = 0

    fun changed() {
        changes++
        saveIn(SAVE_DELAY_MS)
    }

    private fun saveIn(delayMs: Long) = saver.schedule(key, delayMs) {
        val upTo = changes
        if (runCatching(write).isSuccess) savedUpTo = maxOf(savedUpTo, upTo)
        onMain { onSaved(savedUpTo == changes) }
    }

    /** Saves now. Also tries again after a failed save, and while one that may still fail is running. */
    fun save() {
        if (savedUpTo != changes) saveIn(0)
        saver.flush()
    }

    private companion object {
        const val SAVE_DELAY_MS = 500L
        val numbers = AtomicLong()
    }
}
