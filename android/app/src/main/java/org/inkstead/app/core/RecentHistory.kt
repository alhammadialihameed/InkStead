// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.Base64

/**
 * The native index owns Recent ordering and follows file operations. Its FFI can read and add
 * entries, so Android stores which paths have been opened since a clear beside that library's
 * private index. A missing file keeps the history of libraries that have never been cleared.
 * The native adapter serializes access with index attachment and open/rename/move calls.
 */
internal class RecentHistory(libraryId: String) {
    private val fileName = "recent-since-clear-" +
        Base64.getUrlEncoder().withoutPadding().encodeToString(libraryId.toByteArray())
    private var file: File? = null
    private var sinceClear: Set<String>? = null
    private var openedBeforeAttach = emptySet<String>()

    fun attach(cacheDir: String) {
        val target = historyFile(cacheDir)
        if (file == target) return
        val stored = if (target.exists()) read(target) else null
        val pending = sinceClear ?: stored?.let { (openedBeforeAttach + it).take(MAX_RECENT).toSet() }
        if (pending != null && pending != stored) write(target, pending)
        sinceClear = pending
        file = target
        openedBeforeAttach = emptySet()
    }

    fun clear(cacheDir: String? = null) {
        val target = cacheDir?.let(::historyFile) ?: file
        target?.let { write(it, emptySet()) }
        file = target
        sinceClear = emptySet()
        openedBeforeAttach = emptySet()
    }

    fun markOpened(path: String) {
        val paths = sinceClear
        if (paths != null) {
            if (paths.firstOrNull() == path) return
            update((sequenceOf(path) + paths.asSequence().filter { it != path }).take(MAX_RECENT).toSet())
        } else if (file == null) {
            openedBeforeAttach = (sequenceOf(path) + openedBeforeAttach.asSequence().filter { it != path })
                .take(MAX_RECENT).toSet()
        }
    }

    fun relocate(from: String, to: String) {
        if (from == to) return
        fun rebase(paths: Set<String>) = paths.mapTo(linkedSetOf()) { path ->
            if (LibraryPaths.isInside(path, from)) to + path.removePrefix(from) else path
        }
        sinceClear?.let { paths ->
            if (paths.any { LibraryPaths.isInside(it, from) }) update(rebase(paths))
        }
        openedBeforeAttach = rebase(openedBeforeAttach)
    }

    fun items(limit: Int, read: (Int) -> List<LibraryItem>): List<LibraryItem> {
        if (limit <= 0) return emptyList()
        val paths = sinceClear ?: return read(limit)
        if (paths.isEmpty()) return emptyList()
        val latest = read(minOf(limit, paths.size))
        if (latest.all { it.path in paths }) return latest
        return read(MAX_RECENT).filter { it.path in paths }.take(limit)
    }

    private fun update(paths: Set<String>) {
        file?.let { write(it, paths) }
        sinceClear = paths
    }

    private fun historyFile(cacheDir: String): File = File(cacheDir, fileName)

    private fun read(file: File): Set<String> = DataInputStream(file.inputStream().buffered()).use { input ->
        val count = input.readInt()
        check(count in 0..MAX_RECENT)
        List(count) { input.readUTF() }.toSet()
    }

    private fun write(file: File, paths: Set<String>) {
        val temporary = File.createTempFile("recent-", ".tmp", file.parentFile)
        try {
            DataOutputStream(temporary.outputStream().buffered()).use { output ->
                output.writeInt(paths.size)
                paths.forEach(output::writeUTF)
            }
            Files.move(temporary.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
        } finally {
            temporary.delete()
        }
    }

    private companion object {
        const val MAX_RECENT = 200
    }
}
