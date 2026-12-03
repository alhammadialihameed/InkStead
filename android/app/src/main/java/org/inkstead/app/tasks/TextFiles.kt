// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.cloudfolder.CloudFolderSync
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.knowledge.StubKnowledgeLibrary
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.NoteHandle
import java.io.File
import java.text.Normalizer

/**
 * Plain text files of the library (todo.txt, done.txt, calendar.txt). The core opens them like
 * notes, so edits merge with other devices; the stub keeps them in memory. Call off the main thread.
 *
 * A file that can't be read is never treated as empty, and nothing is written to it. A file is
 * only made when it's certain that there is none ([Read.Missing]). An edit names the text it was
 * made from and is refused when the file changed since; it never opens the file a second time to write.
 */
object TextFiles {
    /** What a read found. */
    sealed interface Read {
        data class Text(val text: String) : Read

        /** Certainly no file there: the core, the folder on disk and the cloud folder agree. */
        data object Missing : Read

        /** Anything else: it may be there. Never shown or written as empty. */
        data class Unreadable(val error: Throwable?) : Read
    }

    /** Nothing was written: the file couldn't be read, or it changed since the screen read it. */
    class Refused(message: String) : IllegalStateException(message)

    /** What these functions need from the library; tests use a fake. */
    internal interface Store {
        /** Opens the file at [path], or throws. */
        fun open(path: String): NoteHandle

        /** True only when it's certain that no file is at [path]. False when it is there, or when that can't be told. */
        fun certainlyMissing(path: String): Boolean

        /** Makes an empty file at [path] and opens it, or throws. */
        fun create(path: String): NoteHandle
    }

    /** One save thread for every text file: a save that started finishes before the next one runs. */
    val saves: ExecutorSaveScheduler by lazy { ExecutorSaveScheduler() }

    /** Typing that wasn't saved: the [text], and the file's text it was refused against ([base], null if never read). */
    data class Kept(val base: String?, val text: String)

    /**
     * Text typed in the text view that isn't in the file yet, by library and path ([keyOf]). It stays when the view
     * closes and is offered again on the next open, so leaving never throws typing away; another library never sees
     * it. Kept in memory only, for as long as the app runs.
     */
    val unsaved = java.util.concurrent.ConcurrentHashMap<String, Kept>()

    /** The [unsaved] key of [path] in the library at [library] (its folder). */
    fun keyOf(library: String, path: String): String = library + "\u0000" + path

    /** What the text view shows when it opens: the [text], the [base] its saves are made from, and [fileNow] if kept. */
    data class Opened(val text: String, val base: String?, val fileNow: String?)

    /**
     * Opening [key] with the file's text [opened]: kept typing comes back with the base it was refused against, never
     * [opened], so a keystroke can't write it over another device's change (only Replace with mine can).
     */
    fun reopen(key: String, opened: String): Opened {
        val kept = unsaved[key]?.takeIf { it.text != opened }
        if (kept == null) {
            unsaved.remove(key)
            return Opened(opened, opened, null)
        }
        return Opened(kept.text, kept.base, opened)
    }

    /** What a save of typed text did. */
    sealed interface SaveResult {
        data object Saved : SaveResult

        /** Nothing was written; [fileNow] is what the file has now, null when that can't be read. */
        data class Refused(val fileNow: String?) : SaveResult
    }

    /**
     * The text view's saves of one open file. Each save names the text it was made from ([base] at first) and is
     * refused when the file changed since; a refused one keeps the typed text, with what it was refused against, in
     * [unsaved]. After a refusal the person chooses: the file's text ([takeFile]) or theirs over it ([replace],
     * refused again if the file changed once more).
     */
    class TypedText internal constructor(
        private val key: String,
        private val handle: NoteHandle,
        base: String?,
        private val scheduler: org.inkstead.app.ink.SaveScheduler,
    ) {
        constructor(key: String, handle: NoteHandle, base: String?) : this(key, handle, base, saves)

        private val saved = java.util.concurrent.atomic.AtomicReference(base)

        /** Saves [text] after [delayMs], on the save thread; [done] runs there too. */
        fun save(text: String, delayMs: Long, done: (SaveResult) -> Unit) =
            scheduler.schedule(key, delayMs) { done(write(saved.get(), text)) }

        /** "Replace with mine": [text] over [fileText], the file's text that was shown. */
        fun replace(fileText: String, text: String, done: (SaveResult) -> Unit) =
            scheduler.schedule(key, 0) { done(write(fileText, text)) }

        /** "Show the file's text": the file's text is the base from now on, and the typed text is let go. */
        fun takeFile(fileText: String) {
            saved.set(fileText)
            unsaved.remove(key)
        }

        private fun write(expected: String?, text: String): SaveResult = try {
            saveWhole(handle, expected, text)
            saved.set(text)
            unsaved.remove(key)
            SaveResult.Saved
        } catch (e: Exception) {
            unsaved[key] = Kept(expected, text)
            SaveResult.Refused(runCatching { handle.text() }.getOrNull())
        }
    }

    /** Writes [text] over [expected] once, without throwing: the result, with the file's text when refused. */
    fun saveOver(repository: InkRepository, path: String, expected: String?, text: String): SaveResult =
        saveOver(store(repository), path, expected, text)

    internal fun saveOver(store: Store, path: String, expected: String?, text: String): SaveResult = try {
        if (expected == null) throw Refused("not read")
        write(store, path, expected, text)
        SaveResult.Saved
    } catch (e: Exception) {
        SaveResult.Refused((read(store, path) as? Read.Text)?.text)
    }

    /**
     * Where the line [old], shown at [index], is in [text] now: [index] when it is still there, or the one other line
     * with exactly that text. Null when it's gone or appears more than once elsewhere, so it can't be told for certain.
     */
    internal fun findLine(text: String, index: Int, old: String): Int? {
        val lines = text.split('\n').map { it.removeSuffix("\r") }
        val wanted = old.removeSuffix("\r")
        if (lines.getOrNull(index) == wanted) return index
        return lines.indices.filter { lines[it] == wanted }.singleOrNull()
    }

    /** The line [old] that was shown at [index], found again by its exact text; null when that isn't certain. */
    fun locateLine(repository: InkRepository, path: String, index: Int, old: String): Int? =
        (read(repository, path) as? Read.Text)?.let { findLine(it.text, index, old) }

    /** What [certainlyMissing] needs to know about a cloud folder; null for a library that isn't in one. */
    internal data class CloudState(val reachable: Boolean, val checking: Boolean, val bringing: Boolean)

    /**
     * True only when it's certain that no file named [name] is there: the core's lookup failed ([coreFinds] false),
     * a fresh listing of its folder worked ([names] not null) without that name in any form, and a cloud folder is
     * reachable, settled and not still bringing files.
     */
    internal fun certainlyMissing(coreFinds: Boolean, names: Array<String>?, name: String, cloud: CloudState?): Boolean {
        if (coreFinds) return false
        if (names == null) return false
        val wanted = nfc(name)
        if (names.any { nfc(it).equals(wanted, ignoreCase = true) }) return false
        if (cloud != null && (!cloud.reachable || cloud.checking || cloud.bringing)) return false
        return true
    }

    private fun nfc(s: String): String = Normalizer.normalize(s, Normalizer.Form.NFC)

    internal fun store(repository: InkRepository): Store =
        LibraryStore(repository.library, File(repository.libraryRoot), repository.inCloudFolder)

    fun read(repository: InkRepository, path: String): Read = read(store(repository), path)

    internal fun read(store: Store, path: String): Read = try {
        Read.Text(store.open(path).text())
    } catch (e: Exception) {
        if (runCatching { store.certainlyMissing(path) }.getOrDefault(false)) Read.Missing else Read.Unreadable(e)
    }

    /** The file's text: empty when there is certainly none, null when it couldn't be read. */
    fun textOrNull(repository: InkRepository, path: String): String? = when (val r = read(repository, path)) {
        is Read.Text -> r.text
        Read.Missing -> ""
        is Read.Unreadable -> null
    }

    /**
     * Refuses (throws [Refused]) unless the file can be read or there's certainly none, before a core call that
     * writes to it and would make it when it isn't found (adding a task or a day, archiving).
     */
    fun requireReadable(repository: InkRepository, path: String) = requireReadable(store(repository), path)

    internal fun requireReadable(store: Store, path: String) {
        if (read(store, path) is Read.Unreadable) throw Refused("can't read $path")
    }

    /** Opens the file for editing, making it only when there is certainly none. Throws [Refused] otherwise. */
    fun openForEditing(repository: InkRepository, path: String): NoteHandle = openForEditing(store(repository), path)

    internal fun openForEditing(store: Store, path: String): NoteHandle = try {
        store.open(path)
    } catch (e: Exception) {
        if (!runCatching { store.certainlyMissing(path) }.getOrDefault(false)) throw Refused("can't read $path")
        store.create(path)
    }

    /**
     * Writes [text] as the file's whole content, if it still has the [expected] text (empty for a file
     * that isn't there yet); the core turns it into small edits. Throws [Refused] and writes nothing otherwise.
     */
    fun write(repository: InkRepository, path: String, expected: String, text: String) =
        write(store(repository), path, expected, text)

    internal fun write(store: Store, path: String, expected: String, text: String) {
        val handle = openForEditing(store, path)
        saveWhole(handle, expected, text)
    }

    /** Saves [text] on [handle] if it still has [expected]. Throws [Refused] and writes nothing otherwise. */
    fun saveWhole(handle: NoteHandle, expected: String?, text: String) {
        val now = handle.text()
        if (expected == null || now != expected) throw Refused("the file changed")
        if (now == text) return
        handle.setText(text)
        handle.save()
    }

    /**
     * Replaces line [line] (from 0) with [text]; null removes it. The line must still be [expected], the line the
     * screen showed. Throws [Refused] and writes nothing otherwise.
     */
    fun setLine(repository: InkRepository, path: String, line: Int, expected: String, text: String?) =
        setLine(store(repository), path, line, expected, text)

    internal fun setLine(store: Store, path: String, line: Int, expected: String, text: String?) {
        val handle = try {
            store.open(path)
        } catch (e: Exception) {
            throw Refused("can't read $path")
        }
        val before = handle.text()
        val lines = before.split('\n').toMutableList()
        if (line !in lines.indices || lines[line].removeSuffix("\r") != expected.removeSuffix("\r")) throw Refused("the line changed")
        if (text == null) lines.removeAt(line) else lines[line] = text
        val after = lines.joinToString("\n")
        if (after == before) return
        handle.setText(after)
        handle.save()
    }

    /**
     * Once opened here the file stays open in the core, and the core's own edits to it (todoAdd,
     * calendarAdd, completing a task) arrive as queued updates. Apply them, or the screens read the
     * text from before the edit until the app restarts.
     */
    private fun catchUp(handle: NoteHandle) {
        runCatching { handle.takeRemoteEdits() }
    }

    private class LibraryStore(private val library: InkLibraryHandle, private val root: File, private val cloud: Boolean) : Store {
        private val stub = KnowledgeBridge.library(library) as? StubKnowledgeLibrary

        override fun open(path: String): NoteHandle {
            stub?.let { return it.textFile(path, create = false) ?: throw java.io.FileNotFoundException(path) }
            return library.openNote(path).also(::catchUp)
        }

        override fun certainlyMissing(path: String): Boolean {
            stub?.let { return !it.hasTextFile(path) }
            val coreFinds = runCatching { library.item(path) }.isSuccess
            val names = if (coreFinds) null else File(root, LibraryPaths.parentOf(path)).list()
            val state = if (!cloud) {
                null
            } else {
                val status = CloudFolderSync.status
                CloudState(CloudFolderSync.reachable, CloudFolderSync.checking, status.notLocal.isNotEmpty() || status.waiting.isNotEmpty())
            }
            return certainlyMissing(coreFinds, names, LibraryPaths.fileName(path), state)
        }

        override fun create(path: String): NoteHandle {
            stub?.let { return it.textFile(path, create = true) ?: throw java.io.IOException("can't make $path") }
            val name = LibraryPaths.fileName(path)
            val dir = File(System.getProperty("java.io.tmpdir") ?: "/tmp", "inkstead-new-" + System.nanoTime()).apply { mkdirs() }
            val temp = File(dir, name)
            try {
                temp.writeText("")
                library.importFile(temp.path, LibraryPaths.parentOf(path))
                return library.openNote(path).also(::catchUp)
            } finally {
                temp.delete()
                dir.delete()
            }
        }

    }
}
