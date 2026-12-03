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
            // The core's lookup must fail ...
            if (runCatching { library.item(path) }.isSuccess) return false
            // ... a fresh listing of its folder on disk must work and not have the name ...
            val names = File(root, LibraryPaths.parentOf(path)).list() ?: return false
            val name = nfc(LibraryPaths.fileName(path))
            if (names.any { nfc(it).equals(name, ignoreCase = true) }) return false
            // ... and in a cloud folder, the folder must be reachable, settled and not still bringing it.
            if (cloud) {
                if (!CloudFolderSync.reachable || CloudFolderSync.checking) return false
                val status = CloudFolderSync.status
                if (status.notLocal.isNotEmpty() || status.waiting.isNotEmpty()) return false
            }
            return true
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

        private fun nfc(s: String): String = Normalizer.normalize(s, Normalizer.Form.NFC)
    }
}
