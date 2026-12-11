// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.exchange

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.NoSuchFileException
import java.nio.file.attribute.BasicFileAttributes

/**
 * Finished exports that haven't been handed over yet, each in its own folder under [root]. [root] is app storage that
 * the FileProvider doesn't share, so no other app can be given a file from it. Only [take] moves an export's files to
 * [shared], the one folder the FileProvider can share, and only right before they open. Its folder, with the list of
 * its files ([READY]), stays in [root] until they have opened ([opened]). So if opening fails or the app ends, the
 * files are found and go back.
 *
 * - **An export is only offered when every file on its list is there, in its full size.** One that isn't whole is
 *   reported instead, also after a restart. One that can't be checked is neither: it's kept, and looked at again.
 *   Whatever goes wrong with one export says nothing about the others.
 * - **To remove one, its folder is renamed first** ([GONE]), so from then on it isn't an export any more. Whatever
 *   can't be deleted is tried again at each look.
 *
 * Call [make], [waiting] and [remove] off the main thread. [take], [putBack] and [opened] only rename, apart from
 * deleting the small list, and [letGo] only marks. Every change of an export's state happens under one lock. Only
 * [make] throws, when the export fails.
 *
 * Two limits: while [root] can't be listed, nothing waits. And an export's folder that can't be told to be one looks
 * as if it's gone, so [remove] can then say that it was removed. It's there again at a later look.
 */
class WaitingExports(
    private val root: File,
    private val shared: File,
    private val session: Session = process,
    private val disk: Disk = Disk(),
    /** The wall clock an export's number starts from. Tests pin it, so the numbers they expect don't depend on when they run. */
    private val clock: () -> Long = System::currentTimeMillis,
) {
    /**
     * What waits: the ids of whole exports, of those that aren't whole, and of those that couldn't be checked, each oldest
     * first. [notOpened] are the ones of [ready] that couldn't be opened. [leftovers] is whether something that was
     * removed couldn't be deleted completely.
     */
    data class Waiting(
        val ready: List<String> = emptyList(),
        val unfinished: List<String> = emptyList(),
        val unreadable: List<String> = emptyList(),
        val notOpened: Set<String> = emptySet(),
        val leftovers: Boolean = false,
    )

    /** [Kept] when it isn't damaged after all, or that can't be told now. */
    enum class Removal { Removed, Failed, Kept }

    /** What an export on disk is now. [Unreadable] says nothing about whether it's whole. */
    private sealed interface State {
        /** Every file is in [place], in its full size. */
        class Whole(val place: File, val names: List<String>) : State
        data object NotWhole : State
        data object Unreadable : State
    }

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

        open fun read(file: File): String = file.readText()

        /** The size of [file], or null when there is certainly no such file. Throws when that can't be told. */
        open fun length(file: File): Long? = try {
            Files.readAttributes(file.toPath(), BasicFileAttributes::class.java).let { if (it.isRegularFile) it.size() else null }
        } catch (e: NoSuchFileException) {
            null
        }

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
            var number = clock()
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
                require(isInside(name, files) && '\n' !in name) { "The export made a file outside its folder" }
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
        val unreadable = ArrayList<String>()
        val notOpened = HashSet<String>()
        for (id in root.list().orEmpty().filter { folder(it) != null }) synchronized(session) {
            // It may have gone, or be in use, since the list was read.
            if (id !in session.held && id !in session.taken && folder(id) != null) {
                bringBack(id)
                when (state(id)) {
                    is State.Whole -> {
                        ready += id
                        // Both are from this same moment.
                        if (id in session.notOpened) notOpened += id
                    }
                    State.NotWhole -> unfinished += id
                    State.Unreadable -> unreadable += id
                }
            }
        }
        return synchronized(session) {
            Waiting(
                ready.sortedBy { it.toLong() },
                (unfinished + session.withoutFolder.map { it.toString() }).sortedBy { it.toLong() },
                unreadable.sortedBy { it.toLong() },
                notOpened,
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
        val found = state(id) as? State.Whole ?: return null
        val target = File(shared, id)
        if (found.place != target && (!tried { disk.makeFolder(shared) } || target.exists() || !rename(found.place, target))) {
            session.notOpened += id
            return null
        }
        session.taken += id
        found.names.map { File(target, it) }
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
            if (folder(id) == null || rename(File(root, id), File(root, id + GONE))) session.taken -= id
        }
        deleteAll(File(root, id + GONE))
        tell()
    }

    /**
     * Removes export [id]. The notes stay. With [onlyNotWhole], as for one that was reported as not whole, it's checked
     * again first, in the same step: when it's whole or can't be checked now, it's [Removal.Kept].
     *
     * [Removal.Failed] when it's all still there. After [Removal.Removed] it's never offered again, also when not all of
     * it could be deleted ([Waiting.leftovers]). One that was taken or removed meanwhile is left alone.
     */
    fun remove(id: String, onlyNotWhole: Boolean = false): Removal {
        val removal = synchronized(session) {
            when {
                id.toLongOrNull()?.let { session.withoutFolder.remove(it) } == true -> Removal.Removed
                id in session.held || id in session.taken || folder(id) == null -> Removal.Removed
                onlyNotWhole && state(id) != State.NotWhole -> Removal.Kept
                // Its files first, so that nothing stays in the shared folder.
                !bringBack(id) || !rename(File(root, id), File(root, id + GONE)) -> Removal.Failed
                else -> {
                    session.notOpened -= id
                    Removal.Removed
                }
            }
        }
        if (removal == Removal.Removed && isId(id)) deleteAll(File(root, id + GONE))
        tell()
        return removal
    }

    private fun tell() = session.changed.update { it + 1 }

    /** Puts files that were taken but not opened back in private storage. False when they couldn't go back. */
    private fun bringBack(id: String): Boolean {
        val folder = folder(id) ?: return true
        val files = File(folder, FILES)
        val moved = File(shared, id)
        if (files.exists() || !moved.isDirectory) return true
        // Without a list, its files were never taken. When that can't be told, they stay where they are.
        val hasList = try {
            disk.length(File(folder, READY)) != null
        } catch (e: Exception) {
            return false
        }
        return !hasList || rename(moved, files)
    }

    /** What export [id] is now. Only what is certainly missing, shorter or damaged makes it [State.NotWhole]. */
    private fun state(id: String): State {
        val folder = folder(id) ?: return State.NotWhole
        val ready = File(folder, READY)
        try {
            if (disk.length(ready) == null) return State.NotWhole
            val list = disk.read(ready).split('\n').map { line ->
                line.substringAfter(' ', "") to (line.substringBefore(' ').toLongOrNull() ?: return State.NotWhole)
            }
            // Before any of them is used as a path.
            if (list.any { (name, _) -> !isInside(name, File(folder, FILES)) }) return State.NotWhole
            val place = listOf(File(folder, FILES), File(shared, id)).firstOrNull { place ->
                list.all { (name, length) -> disk.length(File(place, name)) == length }
            } ?: return State.NotWhole
            return State.Whole(place, list.map { it.first })
        } catch (e: Exception) {
            // Whatever it is, it says nothing about what's on disk.
            return State.Unreadable
        }
    }

    /** Whether [name] is the path of something inside [folder], for a name that may come from a damaged list. */
    private fun isInside(name: String, folder: File): Boolean {
        if (name.isEmpty() || '\u0000' in name || name.startsWith('/') || '\\' in name || File(name).isAbsolute) return false
        if (name.split('/').any { it.isEmpty() || it == "." || it == ".." }) return false
        return File(folder, name).normalize().startsWith(folder.normalize())
    }

    /** Deletes [file] and everything in it. True when nothing is left of it. */
    private fun deleteAll(file: File): Boolean {
        if (file.exists()) file.walkBottomUp().forEach { part -> tried { disk.delete(part) } }
        return !file.exists()
    }

    private fun rename(from: File, to: File): Boolean = tried { disk.rename(from, to) }

    /** [step], or false when it throws: then it didn't work either. */
    private inline fun tried(step: () -> Boolean): Boolean = try {
        step()
    } catch (e: Exception) {
        false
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
