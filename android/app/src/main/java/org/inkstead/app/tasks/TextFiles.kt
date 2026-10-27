// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.knowledge.StubKnowledgeLibrary
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.NoteHandle
import java.io.File

/**
 * Plain text files of the library (todo.txt, done.txt, calendar.txt). The core opens them like
 * notes, so edits merge with other devices; the stub keeps them in memory. A missing file is
 * made by importing an empty one. Call off the main thread.
 */
object TextFiles {
    fun open(library: InkLibraryHandle, path: String, create: Boolean): NoteHandle? {
        val knowledge = KnowledgeBridge.library(library)
        if (knowledge is StubKnowledgeLibrary) return knowledge.textFile(path, create)
        runCatching { return library.openNote(path).also(::catchUp) }
        if (!create) return null
        val name = LibraryPaths.fileName(path)
        val dir = File(System.getProperty("java.io.tmpdir") ?: "/tmp", "inkstead-new-" + System.nanoTime()).apply { mkdirs() }
        val temp = File(dir, name)
        return try {
            temp.writeText("")
            library.importFile(temp.path, LibraryPaths.parentOf(path))
            library.openNote(path).also(::catchUp)
        } catch (e: Exception) {
            null
        } finally {
            temp.delete()
            dir.delete()
        }
    }

    /**
     * Once opened here the file stays open in the core, and the core's own edits to it (todoAdd,
     * calendarAdd, completing a task) arrive as queued updates. Apply them, or the screens read the
     * text from before the edit until the app restarts.
     */
    private fun catchUp(handle: NoteHandle) {
        runCatching { handle.takeRemoteEdits() }
    }

    fun read(library: InkLibraryHandle, path: String): String = open(library, path, create = false)?.text().orEmpty()

    /** Writes [text] as the file's whole content; the core turns it into small edits. */
    fun write(library: InkLibraryHandle, path: String, text: String) {
        val handle = open(library, path, create = true) ?: error("cannot open $path")
        if (handle.text() == text) return
        handle.setText(text)
        handle.save()
    }

    /** Replaces line [line] (from 0) with [text]; null removes it. */
    fun setLine(library: InkLibraryHandle, path: String, line: Int, text: String?) {
        val lines = read(library, path).split('\n').toMutableList()
        if (line !in lines.indices) return
        if (text == null) lines.removeAt(line) else lines[line] = text
        write(library, path, lines.joinToString("\n"))
    }
}
