// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.exchange

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import java.io.File
import java.io.IOException

/**
 * Finished exports that haven't been handed over yet, each in its own folder under [root]. [root] is app storage that
 * the FileProvider doesn't share, so no other app can be given a file from it. Only [take] moves an export's files to
 * [shared], the one folder the FileProvider can share, and only right before they open. Its folder, with the list of
 * its files ([READY]), stays in [root] until they have opened ([opened]). So if opening fails or the app ends, the
 * files are found and go back.
 *
 * - **An export is only offered when every file on its list is there, in its full size.** One that isn't whole is
 *   reported instead, also after a restart.
 * - **To remove one, its folder is renamed first** ([GONE]), so from then on it isn't an export any more. Whatever
 *   can't be deleted is tried again at each look.
 *
 * Call [make], [waiting] and [remove] off the main thread. [take], [putBack] and [opened] only rename, apart from
 * deleting the small list, and [letGo] only marks. Every change of an export's state happens under one lock.
 */
class WaitingExports(
    private val root: File,
    private val shared: File,
    private val session: Session = process,
    private val disk: Disk = Disk(),
) {
    /**
     * What waits: the ids of whole exports and of those that aren't whole, both oldest first, the ones that were tried
     * but couldn't be opened, and whether something that was removed couldn't be deleted completely.
     */
    data class Waiting(
        val ready: List<String> = emptyList(),
        val unfinished: List<String> = emptyList(),
        val notOpened: Set<String> = emptySet(),
        val leftovers: Boolean = false,
    )

    /** What is only known while the app runs. One for the whole app, so every window sees the same. */
    class Session {
        /** Exports that are being made, or held by whoever made them. */
        internal val held = HashSet<String>()

        /** Exports whose files were taken to be opened. One that opened stays here when its list couldn't be removed. */
        internal val taken = HashSet<String>()

        /** Exports that couldn't be opened, for what the question says. */
        internal val notOpened = HashSet<String>()

        /** Exports that failed before they had a folder. Nothing on disk tells of them, so a restart forgets them. */
        internal val withoutFolder = sortedSetOf<Long>()

        internal val changed = MutableStateFlow(0)
    }

    /** The steps on disk that can fail. Tests make them fail one at a time. */
    open class Disk {
        open fun makeFolder(folder: File): Boolean = folder.isDirectory || folder.mkdirs()

        open fun write(file: File, text: String) = file.writeText(text)

        open fun rename(from: File, to: File): Boolean = from.renameTo(to)

        /** A file or an empty folder. */
        open fun delete(file: File): Boolean = file.delete()
    }

    /** Changes when an export is let go, opens, goes back or is removed, in any window. */
    val changes: StateFlow<Int> get() = session.changed

    /**
     * Runs [export] on a new private folder, and returns the export's id once its files are complete. It's held then: it
     * doesn't count as waiting until [letGo], so whoever made it can open it first. When it fails, what it made is
     * removed and it counts as unfinished until [remove], so the person can still be told. Only when it can't even have
     * a folder, such as on a full disk, a restart forgets that.
     */
    fun make(export: (File) -> List<File>): String {
        val id = synchronized(session) {
            var number = System.currentTimeMillis()
            while (isUsed(number)) number++
            number.toString().also { session.held += it }
        }
        val folder = File(root, id)
        val files = File(folder, FILES)
        try {
            if (!disk.makeFolder(files)) throw IOException("The export's folder couldn't be made")
            val made = export(files)
            if (made.isEmpty()) throw IOException("The export made no files")
            val list = made.map { file ->
                val name = file.absoluteFile.relativeTo(files.absoluteFile).invariantSeparatorsPath
                require(!name.startsWith("..") && '\n' !in name) { "The export made a file outside its folder" }
                if (!file.isFile) throw IOException("A file of the export is missing")
                "${file.length()} $name"
            }
            // Written beside it and renamed, so it is either complete or not there.
            val next = File(folder, "$READY.new")
            disk.write(next, list.joinToString("\n"))
            if (!disk.rename(next, File(folder, READY))) throw IOException("The export couldn't be kept")
            return id
        } catch (e: Throwable) {
            deleteAll(files)
            synchronized(session) { if (!folder.isDirectory) session.withoutFolder += id.toLong() }
            letGo(id)
            throw e
        }
    }

    /** New in every place, also when the clock has gone back. */
    private fun isUsed(number: Long): Boolean {
        val id = number.toString()
        return id in session.held || id in session.taken || number in session.withoutFolder ||
            File(root, id).exists() || File(root, id + GONE).exists() || File(shared, id).exists()
    }

    /** The one who made export [id] is done with it. From now on it waits, unless it was opened. */
    fun letGo(id: String) {
        synchronized(session) { session.held -= id }
        tell()
    }

    /**
     * What waits now. Exports that are being made, held or opened, here or in another window, don't count. Puts back
     * files that were moved but never opened, as when the app ended in between, and tries again to delete leftovers.
     */
    fun waiting(): Waiting {
        val leftovers = root.list().orEmpty().filter { isId(it.removeSuffix(GONE)) && it.endsWith(GONE) }
            .count { !deleteAll(File(root, it)) } > 0
        val ready = ArrayList<String>()
        val unfinished = ArrayList<String>()
        for (id in root.list().orEmpty().filter { folder(it) != null }) synchronized(session) {
            // It may have gone, or be in use, since the list was read.
            if (id !in session.held && id !in session.taken && folder(id) != null) {
                bringBack(id)
                (if (whole(id) != null) ready else unfinished) += id
            }
        }
        return synchronized(session) {
            Waiting(
                ready.sortedBy { it.toLong() },
                (unfinished + session.withoutFolder.map { it.toString() }).sortedBy { it.toLong() },
                session.notOpened.toSet(),
                leftovers,
            )
        }
    }

    /**
     * Moves the files of export [id] to the shared folder for opening, and returns them. Null when it isn't there any
     * more (another window took it), isn't whole or couldn't be moved. Only a rename: call it on the main thread, and
     * then [opened] or [putBack].
     */
    fun take(id: String): List<File>? = synchronized(session) {
        if (id in session.taken || folder(id) == null) return null
        val (place, names) = whole(id) ?: return null
        val target = File(shared, id)
        if (place != target && (!disk.makeFolder(shared) || target.exists() || !disk.rename(place, target))) {
            session.notOpened += id
            return null
        }
        session.taken += id
        names.map { File(target, it) }
    }

    /** The files that [take] gave weren't opened: the export waits again. With [failed], the question says so. */
    fun putBack(id: String, failed: Boolean) {
        synchronized(session) {
            // If they can't go back now, they're found where they are.
            bringBack(id)
            session.taken -= id
            if (failed) session.notOpened += id
        }
        tell()
    }

    /** The files that [take] gave were opened. They stay in the shared folder, for the app that reads them. */
    fun opened(id: String) {
        synchronized(session) {
            session.notOpened -= id
            // If its list can't go, it isn't offered again until a restart.
            if (folder(id) == null || disk.rename(File(root, id), File(root, id + GONE))) session.taken -= id
        }
        deleteAll(File(root, id + GONE))
        tell()
    }

    /**
     * Removes export [id], which the person doesn't want, or one that didn't finish and that they've seen. The notes
     * stay. False when it's all still there. Once true, it's never offered again, also when not all of it could be
     * deleted ([Waiting.leftovers]). One that was taken or removed meanwhile is left alone.
     */
    fun remove(id: String): Boolean {
        val removed = synchronized(session) {
            when {
                id.toLongOrNull()?.let { session.withoutFolder.remove(it) } == true -> true
                id in session.held || id in session.taken || folder(id) == null -> true
                // Its files first, so that nothing stays in the shared folder.
                !bringBack(id) || !disk.rename(File(root, id), File(root, id + GONE)) -> false
                else -> {
                    session.notOpened -= id
                    true
                }
            }
        }
        if (removed && isId(id)) deleteAll(File(root, id + GONE))
        tell()
        return removed
    }

    private fun tell() = session.changed.update { it + 1 }

    /** Puts files that were taken but not opened back in private storage. False when they couldn't go back. */
    private fun bringBack(id: String): Boolean {
        val folder = folder(id) ?: return true
        val files = File(folder, FILES)
        val moved = File(shared, id)
        if (!File(folder, READY).isFile || files.exists() || !moved.isDirectory) return true
        return disk.rename(moved, files)
    }

    /** Where the files of export [id] are, and their names, when every one is there in its full size. */
    private fun whole(id: String): Pair<File, List<String>>? {
        val folder = folder(id) ?: return null
        val list = runCatching { File(folder, READY).readLines() }.getOrNull().orEmpty().map { line ->
            line.substringAfter(' ', "") to (line.substringBefore(' ').toLongOrNull() ?: return null)
        }
        if (list.isEmpty() || list.any { (name, _) -> name.isEmpty() }) return null
        val place = listOf(File(folder, FILES), File(shared, id)).firstOrNull { place ->
            list.all { (name, length) -> File(place, name).let { it.isFile && it.length() == length } }
        } ?: return null
        return place to list.map { it.first }
    }

    /** Deletes [file] and everything in it. True when nothing is left of it. */
    private fun deleteAll(file: File): Boolean {
        if (file.exists()) file.walkBottomUp().forEach { disk.delete(it) }
        return !file.exists()
    }

    private fun isId(name: String): Boolean = name.length in 1..18 && name.all { it in '0'..'9' }

    /** Only a folder this class made: a name of digits, right under [root]. */
    private fun folder(id: String): File? = File(root, id).takeIf { isId(id) && it.isDirectory }

    companion object {
        private const val FILES = "files"
        private const val READY = "ready"
        private const val GONE = ".gone"

        private val process = Session()

        /** When export [id] started. It's all that tells two exports apart without a name. */
        fun startedMs(id: String): Long = id.toLongOrNull() ?: 0L
    }
}
