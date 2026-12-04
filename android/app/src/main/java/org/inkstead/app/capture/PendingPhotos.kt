// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.setValue
import org.inkstead.app.ink.Json
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Photos and scan shots from the camera that aren't safely in a note yet. A record is written before the camera
 * starts, so a screen or a process that is made again still finds its photo. After the camera, the file is moved
 * into a private folder that isn't backed up or transferred, by rename only: there is never a second plain copy. If
 * the rename fails, the file stays where the camera wrote it and the record says so.
 *
 * Ali's choice: a waiting photo stays until it is in a note, and nothing removes it by itself. Only [remove], after a
 * confirmation, or [done], after the note's save, deletes one. Call off the main thread, except [revision].
 */
object PendingPhotos {
    const val NOTEBOOK = "notebook"
    const val CAPTURE = "capture"
    const val SCAN = "scan"

    /** A photo file found in the folder without a record: it can't be matched to a note, only removed. */
    const val FOUND = "found"

    /** One waiting photo. [moved] is false while it's still in the camera's temporary place. */
    data class Photo(
        val id: String,
        val file: String,
        /** [NOTEBOOK], [CAPTURE] (Quick Capture) or [SCAN]. */
        val target: String,
        /** The library it is for (its folder), so it is never added to another library. */
        val library: String,
        val atMs: Long,
        val moved: Boolean,
        /** True once the camera was done and the file held a picture; false while the camera is open. */
        val taken: Boolean,
        /** The editor notebook or scan id. Older Quick Capture claims used this field for a path. */
        val into: String? = null,
        /** The app process that launched the camera. Older records have no token. */
        val session: String? = null,
        /** The stable id of the notebook made for a Quick Capture photo. */
        val captureNotebookId: String? = null,
    ) {
        val hasLegacyCaptureClaim: Boolean get() = target == CAPTURE && into != null && captureNotebookId == null
    }

    /** Bumped on every change, for screens that show the waiting photos. Main thread reads only. */
    var revision by mutableIntStateOf(0)
        private set

    /** Told after every change; tests replace it, as they have no main thread. */
    internal var changed: () -> Unit = {
        android.os.Handler(android.os.Looper.getMainLooper()).post { revision++ }
    }

    /** Moves a photo or keeps unreadable records aside. Tests can make either rename fail. */
    internal var rename: (File, File) -> Boolean = { from, to -> from.renameTo(to) }

    /** How long a camera may stay open before its photo is settled without it. */
    internal const val SETTLE_MS = 30 * 60 * 1000L

    private val processSession = UUID.randomUUID().toString()
    private val adding = mutableStateMapOf<String, Unit>()

    /** Camera files and scan record changes outlive the screen that started them. */
    internal val cameraIo = Executors.newSingleThreadExecutor {
        Thread(it, "inkstead-camera-files").apply { isDaemon = true }
    }

    private const val FOLDER = "pending-photos"
    private const val RECORDS_PREFIX = "records"
    private const val RECORDS = "records.json"

    fun folder(context: Context): File = File(context.noBackupFilesDir, FOLDER)

    fun all(context: Context): List<Photo> = all(folder(context))

    /**
     * The waiting photos of [library] for [target], taken and not yet in a note, oldest first. A camera that never
     * came back (its screen was gone by then) is settled here after [SETTLE_MS]: an empty file goes, a picture waits.
     */
    fun waiting(context: Context, library: String, target: String): List<Photo> =
        waiting(context, library, setOf(target))

    internal fun waiting(context: Context, library: String, targets: Set<String>): List<Photo> =
        waiting(folder(context), library, targets, System.currentTimeMillis())

    fun find(context: Context, id: String?): Photo? = find(folder(context), id)

    /** Writes the record before the camera starts writing [cameraFile]. */
    fun begin(context: Context, cameraFile: File, target: String, library: String, into: String? = null): Photo =
        begin(folder(context), cameraFile, target, library, into, System.currentTimeMillis())

    /** See the internal [cameraDone]. */
    fun cameraDone(context: Context, photo: Photo): Photo? = cameraDone(folder(context), photo)

    /** Finishes a capture on the app's executor, even after the launching screen has closed. */
    internal fun finishCamera(context: Context, photo: Photo, onFinished: (Photo?) -> Unit) =
        finishCamera(folder(context), photo, onFinished)

    internal fun finishCamera(dir: File, photo: Photo, onFinished: (Photo?) -> Unit) {
        cameraIo.execute { onFinished(runCatching { cameraDone(dir, photo) }.getOrNull()) }
    }

    /** At foreground startup and resume, keep pictures left behind by a previous process's camera. */
    internal fun settleAfterRestart(context: Context) {
        val dir = folder(context.applicationContext)
        cameraIo.execute { settleAfterRestart(dir, processSession) }
    }

    /** Waiting-photo controls observe the same in-flight state that guards the import. */
    internal fun isAdding(photo: Photo): Boolean = photo.id in adding

    /** Multiple surfaces can show the same waiting photo. Only one can add it at a time. */
    internal suspend fun addOnce(photo: Photo, add: suspend () -> Unit) {
        synchronized(adding) {
            if (isAdding(photo)) return
            adding[photo.id] = Unit
        }
        try {
            add()
        } finally {
            adding.remove(photo.id)
        }
    }

    /** Tries to move a photo that is still in the camera's temporary place again. */
    fun retryMove(context: Context, photo: Photo): Photo = retryMove(folder(context), photo)

    /** Records a destination and, when claiming a notebook photo for Quick Capture, its new target together. */
    fun setInto(context: Context, photo: Photo, into: String, target: String? = null): Photo =
        setInto(folder(context), photo, into, target)

    internal fun claimCapture(context: Context, photo: Photo, notebookId: String): Photo =
        claimCapture(folder(context), photo, notebookId)

    /** The photo is in its note and the note's save has finished: its record and file go. */
    fun done(context: Context, photo: Photo) = done(folder(context), photo)

    /**
     * "Remove", after the person confirmed that it isn't in any note yet. It deletes the photo's file wherever it is,
     * also one still in the camera's temporary place.
     */
    fun remove(context: Context, photo: Photo) = done(folder(context), photo)

    /** The scan with [into] was saved (or discarded by the person): its shots go. */
    fun doneFor(context: Context, target: String, into: String) = doneFor(folder(context), target, into)

    /** One photo as text, for saved instance state: a result that comes back after its record went still finds it. */
    fun encode(photo: Photo): String = write(listOf(photo))

    fun decode(text: String?): Photo? = text?.let { parse(it)?.singleOrNull() }

    // The same on a folder, for the JVM tests.

    /**
     * Every record, each pointing at its file: when the recorded file is gone but the moved one is there (a crash
     * between the move and the record), the moved one. Files in the folder without a record (the records couldn't be
     * read) are listed too, as [FOUND] photos that can only be removed. Records that can't be read are never lost:
     * the next save keeps that file aside.
     */
    @Synchronized
    internal fun all(dir: File): List<Photo> {
        val records = (read(File(dir, RECORDS)) ?: emptyList()).map { located(dir, it) }
        val ids = records.map { it.id }.toSet()
        val found = dir.listFiles().orEmpty()
            .filter { it.isFile && !it.name.startsWith(RECORDS_PREFIX) && it.length() > 0 && it.name.substringBefore('.') !in ids }
            .map { Photo(it.name.substringBefore('.'), it.absolutePath, FOUND, "", it.lastModified(), moved = true, taken = true) }
        return records + found
    }

    private fun located(dir: File, photo: Photo): Photo {
        if (File(photo.file).exists()) return photo
        val moved = dir.listFiles().orEmpty().firstOrNull {
            it.isFile && it.name.substringBefore('.') == photo.id && it.length() > 0
        }
        return if (moved != null) photo.copy(file = moved.absolutePath, moved = true, taken = true) else photo
    }

    internal fun waiting(dir: File, library: String, target: String, now: Long): List<Photo> =
        waiting(dir, library, setOf(target), now)

    @Synchronized
    internal fun waiting(dir: File, library: String, targets: Set<String>, now: Long): List<Photo> {
        all(dir).filter { !it.taken && now - it.atMs > SETTLE_MS }.forEach { cameraDone(dir, it) }
        return all(dir).filter { it.taken && (it.target == FOUND || (it.library == library && it.target in targets)) }.sortedBy { it.atMs }
    }

    internal fun find(dir: File, id: String?): Photo? = id?.let { i -> all(dir).firstOrNull { it.id == i } }

    @Synchronized
    internal fun settleAfterRestart(dir: File, session: String) {
        all(dir).filter { !it.taken && it.session != session && File(it.file).length() > 0 }
            .forEach { runCatching { cameraDone(dir, it) } }
    }

    @Synchronized
    internal fun begin(
        dir: File, cameraFile: File, target: String, library: String, into: String?, now: Long,
        session: String? = processSession,
    ): Photo {
        val photo = Photo(
            id = "p" + now + "-" + (Math.random() * 1_000_000).toLong(),
            file = cameraFile.absolutePath,
            target = target,
            library = library,
            atMs = now,
            moved = false,
            taken = false,
            into = into,
            session = session,
        )
        save(dir, all(dir) + photo)
        return photo
    }

    /**
     * The camera is done. A missing or empty file held no picture: it and its record go (a cancelled camera cleans
     * up). Any other file is kept, even when the camera said no, and moved into the private folder by rename only.
     * Its record is written again when it went meanwhile (a camera that came back late). Returns the kept photo, or
     * null when there was nothing to keep.
     */
    @Synchronized
    internal fun cameraDone(dir: File, photo: Photo): Photo? {
        // Startup recovery and the activity result can race. Prefer the current record under the same lock.
        val current = find(dir, photo.id)?.takeUnless { it.target == FOUND } ?: located(dir, photo)
        val file = File(current.file)
        if (!file.exists() || file.length() == 0L) {
            save(dir, all(dir).filter { it.id != photo.id })
            file.delete()
            return null
        }
        val target = place(dir, current, file)
        val moved = file.absolutePath == target.absolutePath || rename(file, target)
        val kept = current.copy(file = if (moved) target.absolutePath else file.absolutePath, moved = moved, taken = true)
        save(dir, replaced(all(dir), kept))
        return kept
    }

    @Synchronized
    internal fun retryMove(dir: File, photo: Photo): Photo {
        if (photo.moved) return photo
        val file = File(photo.file)
        val target = place(dir, photo, file)
        if (!file.exists() || !rename(file, target)) return photo
        val kept = photo.copy(file = target.absolutePath, moved = true)
        save(dir, replaced(all(dir), kept))
        return kept
    }

    @Synchronized
    internal fun setInto(dir: File, photo: Photo, into: String, target: String? = null): Photo {
        val current = find(dir, photo.id) ?: photo
        val next = current.copy(into = into, target = target ?: current.target)
        save(dir, replaced(all(dir), next))
        return next
    }

    @Synchronized
    internal fun claimCapture(dir: File, photo: Photo, notebookId: String): Photo {
        require(notebookId.isNotBlank())
        val records = all(dir)
        val current = records.firstOrNull { it.id == photo.id } ?: photo
        val claimed = current.copy(target = CAPTURE, into = null, captureNotebookId = notebookId)
        save(dir, replaced(records, claimed))
        return claimed
    }

    /** Its record goes first, then its file: a crash between them leaves a file that shows as found, never a record without one. */
    @Synchronized
    internal fun done(dir: File, photo: Photo) {
        val file = all(dir).firstOrNull { it.id == photo.id }?.file ?: photo.file
        save(dir, all(dir).filter { it.id != photo.id })
        File(file).delete()
    }

    @Synchronized
    internal fun doneFor(dir: File, target: String, into: String) {
        all(dir).filter { it.target == target && it.into == into }.forEach { done(dir, it) }
    }

    private fun replaced(list: List<Photo>, photo: Photo): List<Photo> =
        if (list.any { it.id == photo.id }) list.map { if (it.id == photo.id) photo else it } else list + photo

    private fun place(dir: File, photo: Photo, file: File): File =
        File(dir.apply { mkdirs() }, photo.id + "." + (file.extension.ifEmpty { "jpg" }))

    /** Writes [list]. A records file that can't be read is moved aside first, never written over; if that fails, nothing is written. */
    private fun save(dir: File, list: List<Photo>) {
        dir.mkdirs()
        val records = File(dir, RECORDS)
        if (records.exists() && read(records) == null) {
            val aside = File(dir, RECORDS_PREFIX + ".unread-" + System.currentTimeMillis() + ".json")
            if (!rename(records, aside)) throw java.io.IOException("can't keep the unreadable records aside")
        }
        val tmp = File(dir, "$RECORDS.tmp")
        tmp.writeText(write(list))
        if (!tmp.renameTo(records)) throw java.io.IOException("can't save the waiting photos")
        changed()
    }

    internal fun write(list: List<Photo>): String = Json.write(
        list.map {
            linkedMapOf(
                "id" to it.id, "file" to it.file, "target" to it.target, "library" to it.library,
                "at" to it.atMs, "moved" to it.moved, "taken" to it.taken, "into" to it.into,
                "session" to it.session, "captureNotebookId" to it.captureNotebookId,
            )
        },
    )

    /** The records in [file]: empty when there is no file, null when it is there but can't be read. */
    internal fun read(file: File): List<Photo>? {
        if (!file.exists()) return emptyList()
        val text = runCatching { file.readText() }.getOrNull() ?: return null
        return parse(text)
    }

    /** Null when [text] isn't a list of records. */
    internal fun parse(text: String): List<Photo>? {
        val list = runCatching { Json.parse(text) }.getOrNull() as? List<*> ?: return null
        return list.mapNotNull { e ->
            val m = e as? Map<*, *> ?: return@mapNotNull null
            Photo(
                id = m["id"] as? String ?: return@mapNotNull null,
                file = m["file"] as? String ?: return@mapNotNull null,
                target = m["target"] as? String ?: NOTEBOOK,
                library = m["library"] as? String ?: "",
                atMs = (m["at"] as? Number)?.toLong() ?: 0L,
                moved = m["moved"] as? Boolean ?: false,
                taken = m["taken"] as? Boolean ?: true,
                into = m["into"] as? String,
                session = m["session"] as? String,
                captureNotebookId = m["captureNotebookId"] as? String,
            )
        }
    }
}
