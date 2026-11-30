// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.exchange

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import java.io.File
import java.io.IOException
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Finished exports that haven't been handed over yet, each in its own folder under [root]. [root] is app storage that
 * the FileProvider doesn't share, so no other app can be given a file from it. Only [release] moves an export to
 * [shared], the one folder the FileProvider can share, and only right before it opens.
 *
 * An export survives a restart. One that the system ended halfway has no [READY] file and is reported once. Call
 * [make], [waiting], [takeUnfinished] and [remove] off the main thread. [release] only renames, and [letGo] only marks.
 */
class WaitingExports(private val root: File, private val shared: File) {
    /** What waits: the ids of finished exports (oldest first), and whether one didn't finish. */
    data class Waiting(val ready: List<String> = emptyList(), val unfinished: Boolean = false)

    /**
     * Runs [export] on a new private folder, and returns the export's id once its files are complete. It's held then: it
     * doesn't count as waiting until [letGo], so whoever made it can open it first. When it fails, what it made is
     * removed and an empty folder stays until [takeUnfinished], so the person can still be told.
     */
    fun make(export: (File) -> List<File>): String {
        val id = synchronized(active) {
            var number = System.currentTimeMillis()
            while (File(root, number.toString()).let { it.exists() || it.absolutePath in active }) number++
            number.toString().also { active += File(root, it).absolutePath }
        }
        val folder = File(root, id)
        val files = File(folder, FILES)
        try {
            if (!files.mkdirs()) throw IOException("The export's folder couldn't be made")
            val made = export(files)
            if (made.isEmpty()) throw IOException("The export made no files")
            val names = made.map { it.absoluteFile.relativeTo(files.absoluteFile).invariantSeparatorsPath }
            require(names.none { it.startsWith("..") || '\n' in it }) { "The export made a file outside its folder" }
            // Written beside it and renamed, so it is either complete or not there.
            val list = File(folder, "$READY.new")
            list.writeText(names.joinToString("\n"))
            if (!list.renameTo(File(folder, READY))) throw IOException("The export couldn't be kept")
            return id
        } catch (e: Throwable) {
            files.deleteRecursively()
            // Not even its folder could be made, such as on a full disk: there's nothing to find later.
            if (!folder.isDirectory) failedWithoutFolder.set(true)
            letGo(id)
            throw e
        }
    }

    /** The one who made export [id] is done with it. From now on it waits, unless it was opened. */
    fun letGo(id: String) {
        synchronized(active) { active -= File(root, id).absolutePath }
        changed.update { it + 1 }
    }

    /** What waits now. Exports that are being made or held, here or in another window, don't count. */
    fun waiting(): Waiting {
        val folders = folders()
        return Waiting(folders.filter { !isActive(it) && File(it, READY).isFile }.map { it.name }, folders.any(::isUnfinished) || failedWithoutFolder.get())
    }

    /** Removes what was left of exports that didn't finish. True when there was any: the person is told then. */
    fun takeUnfinished(): Boolean {
        val left = folders().filter(::isUnfinished)
        left.forEach { it.deleteRecursively() }
        // Both are cleared, whichever there was.
        return failedWithoutFolder.getAndSet(false) || left.isNotEmpty()
    }

    /**
     * Moves export [id] to the shared folder and returns its files, or null when it isn't there any more (another
     * window took it). Only a rename: call it on the main thread, right after the lock check and right before opening.
     */
    fun release(id: String): List<File>? {
        val folder = folder(id) ?: return null
        val names = runCatching { File(folder, READY).readLines() }.getOrNull() ?: return null
        val target = File(shared, id)
        if (!shared.isDirectory && !shared.mkdirs()) return null
        if (target.exists() || !folder.renameTo(target)) return null
        changed.update { it + 1 }
        return names.map { File(File(target, FILES), it) }
    }

    /** Removes export [id], which the person doesn't want. The notes stay. */
    fun remove(id: String) {
        folder(id)?.deleteRecursively()
        changed.update { it + 1 }
    }

    /** Only a folder this class made: a name of digits, right under [root]. */
    private fun folder(id: String): File? = File(root, id).takeIf { id.isNotEmpty() && id.all { c -> c in '0'..'9' } && it.isDirectory }

    private fun folders(): List<File> = root.list().orEmpty().mapNotNull(::folder).sortedBy { it.name.toLongOrNull() ?: 0L }

    /**
     * In this order: an export is complete before it stops being active. So one that isn't active and has no
     * [READY] after that can't have just finished.
     */
    private fun isUnfinished(folder: File): Boolean = !isActive(folder) && !File(folder, READY).isFile

    private fun isActive(folder: File) = synchronized(active) { folder.absolutePath in active }

    companion object {
        private const val FILES = "files"
        private const val READY = "ready"

        /** The folders of exports that are being made or held in this process. */
        private val active = HashSet<String>()

        /** An export failed before it had a folder. Only known until a restart. */
        private val failedWithoutFolder = AtomicBoolean()

        private val changed = MutableStateFlow(0)

        /** Changes when an export is let go, opens or is removed, in any window. */
        val changes: StateFlow<Int> get() = changed
    }
}
