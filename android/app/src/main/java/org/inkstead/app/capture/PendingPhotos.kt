// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import org.inkstead.app.ink.Json
import java.io.File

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
        /** Where it goes: the notebook's id, or Quick Capture's item path once that item was made. */
        val into: String? = null,
    )

    /** Bumped on every change, for screens that show the waiting photos. Main thread reads only. */
    var revision by mutableIntStateOf(0)
        private set

    /** Told after every change; tests replace it, as they have no main thread. */
    internal var changed: () -> Unit = {
        android.os.Handler(android.os.Looper.getMainLooper()).post { revision++ }
    }

    /** Tests set it to make a rename fail. */
    internal var rename: (File, File) -> Boolean = { from, to -> from.renameTo(to) }

    /** How long a camera may stay open before its photo is settled without it. */
    internal const val SETTLE_MS = 30 * 60 * 1000L

    private const val FOLDER = "pending-photos"
    private const val RECORDS = "records.json"

    fun folder(context: Context): File = File(context.noBackupFilesDir, FOLDER)

    fun all(context: Context): List<Photo> = all(folder(context))

    /**
     * The waiting photos of [library] for [target], taken and not yet in a note, oldest first. A camera that never
     * came back (its screen was gone by then) is settled here after [SETTLE_MS]: an empty file goes, a picture waits.
     */
    fun waiting(context: Context, library: String, target: String): List<Photo> =
        waiting(folder(context), library, target, System.currentTimeMillis())

    fun find(context: Context, id: String?): Photo? = find(folder(context), id)

    /** Writes the record before the camera starts writing [cameraFile]. */
    fun begin(context: Context, cameraFile: File, target: String, library: String, into: String? = null): Photo =
        begin(folder(context), cameraFile, target, library, into, System.currentTimeMillis())

    /** See the internal [cameraDone]. */
    fun cameraDone(context: Context, photo: Photo): Photo? = cameraDone(folder(context), photo)

    /** Tries to move a photo that is still in the camera's temporary place again. */
    fun retryMove(context: Context, photo: Photo): Photo = retryMove(folder(context), photo)

    /** Records where the photo goes (Quick Capture's item, once made), so a retry never makes another. */
    fun setInto(context: Context, photo: Photo, into: String): Photo = setInto(folder(context), photo, into)

    /** The photo is in its note and the note's save has finished: its file and record go. */
    fun done(context: Context, photo: Photo) = done(folder(context), photo)

    /** "Remove", after the person confirmed that it isn't in any note yet. */
    fun remove(context: Context, photo: Photo) = done(folder(context), photo)

    // The same on a folder, for the JVM tests.

    @Synchronized
    internal fun all(dir: File): List<Photo> = read(File(dir, RECORDS))

    internal fun waiting(dir: File, library: String, target: String, now: Long): List<Photo> {
        all(dir).filter { !it.taken && now - it.atMs > SETTLE_MS }.forEach { cameraDone(dir, it) }
        return all(dir).filter { it.taken && it.library == library && it.target == target }.sortedBy { it.atMs }
    }

    internal fun find(dir: File, id: String?): Photo? = id?.let { i -> all(dir).firstOrNull { it.id == i } }

    @Synchronized
    internal fun begin(dir: File, cameraFile: File, target: String, library: String, into: String?, now: Long): Photo {
        val photo = Photo(
            id = "p" + now + "-" + (Math.random() * 1_000_000).toLong(),
            file = cameraFile.absolutePath,
            target = target,
            library = library,
            atMs = now,
            moved = false,
            taken = false,
            into = into,
        )
        save(dir, all(dir) + photo)
        return photo
    }

    /**
     * The camera is done. A missing or empty file held no picture: it and its record go (a cancelled camera cleans
     * up). Any other file is kept, even when the camera said no, and moved into the private folder by rename only.
     * Returns the kept photo, or null when there was nothing to keep.
     */
    @Synchronized
    internal fun cameraDone(dir: File, photo: Photo): Photo? {
        val file = File(photo.file)
        if (!file.exists() || file.length() == 0L) {
            file.delete()
            save(dir, all(dir).filter { it.id != photo.id })
            return null
        }
        val target = place(dir, photo, file)
        val moved = file.absolutePath == target.absolutePath || rename(file, target)
        val kept = photo.copy(file = if (moved) target.absolutePath else file.absolutePath, moved = moved, taken = true)
        save(dir, all(dir).map { if (it.id == photo.id) kept else it })
        return kept
    }

    @Synchronized
    internal fun retryMove(dir: File, photo: Photo): Photo {
        if (photo.moved) return photo
        val file = File(photo.file)
        val target = place(dir, photo, file)
        if (!file.exists() || !rename(file, target)) return photo
        val kept = photo.copy(file = target.absolutePath, moved = true)
        save(dir, all(dir).map { if (it.id == photo.id) kept else it })
        return kept
    }

    @Synchronized
    internal fun setInto(dir: File, photo: Photo, into: String): Photo {
        val next = (all(dir).firstOrNull { it.id == photo.id } ?: photo).copy(into = into)
        save(dir, all(dir).map { if (it.id == photo.id) next else it })
        return next
    }

    @Synchronized
    internal fun done(dir: File, photo: Photo) {
        File(photo.file).delete()
        save(dir, all(dir).filter { it.id != photo.id })
    }

    private fun place(dir: File, photo: Photo, file: File): File =
        File(dir.apply { mkdirs() }, photo.id + "." + (file.extension.ifEmpty { "jpg" }))

    private fun save(dir: File, list: List<Photo>) {
        dir.mkdirs()
        val tmp = File(dir, "$RECORDS.tmp")
        tmp.writeText(write(list))
        if (!tmp.renameTo(File(dir, RECORDS))) throw java.io.IOException("can't save the waiting photos")
        changed()
    }

    internal fun write(list: List<Photo>): String = Json.write(
        list.map {
            linkedMapOf(
                "id" to it.id, "file" to it.file, "target" to it.target, "library" to it.library,
                "at" to it.atMs, "moved" to it.moved, "taken" to it.taken, "into" to it.into,
            )
        },
    )

    internal fun read(file: File): List<Photo> {
        val text = runCatching { file.readText() }.getOrNull() ?: return emptyList()
        return parse(text)
    }

    internal fun parse(text: String): List<Photo> {
        val list = runCatching { Json.parse(text) }.getOrNull() as? List<*> ?: return emptyList()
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
            )
        }
    }
}
