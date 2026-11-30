// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryItem
import java.io.File

/**
 * Photos taken for a quick capture, from before the camera opens until their note is saved. Each has a record on disk
 * in [folder], so a photo isn't lost when the screen closes, is made again or the system ends the app. The camera
 * writes into the shared cache, which Android may empty. So a photo moves to [folder] first, and goes only after its
 * note is saved. Any thread.
 *
 * Only a photo that the camera said was taken ([taken]) becomes a note by itself. After a cancel, or when no answer
 * came, the person is asked ([waiting]), and until then a photo stays where it is. How long ago the file changed says
 * nothing: the camera may still be writing it. A half-written photo can't be read, so it can't become a note
 * ([PhotoCapture]), and it stays.
 *
 * When the app ends between saving the note and removing the record, the photo becomes a note twice. That is better
 * than losing it.
 */
internal class PendingPhotos(private val folder: File) {
    /** The camera is about to open for [photo], and the screen [owner] waits for it. */
    fun begin(photo: File, via: String, owner: String) {
        folder.mkdirs()
        val next = File(folder, "${photo.name}.new")
        next.writeText("$via\n${photo.absolutePath}")
        check(next.renameTo(record(photo.name))) { "The photo couldn't be recorded" }
        waitFor(photo, owner)
    }

    /** The screen [owner] still waits for the camera, as after it was made again. */
    fun waitFor(photo: File, owner: String) {
        synchronized(lock) { atCamera[photo.absolutePath] = owner }
    }

    /** The camera said that [photo] was taken. */
    fun taken(photo: File) {
        check(mark(photo.name).exists() || mark(photo.name).createNewFile()) { "The photo couldn't be marked" }
    }

    /** The person cancelled, or no camera opened. An empty file goes. Anything in it never becomes a note by itself. */
    fun cancelled(photo: File) {
        synchronized(lock) {
            atCamera.remove(photo.absolutePath)
            if (photo.absolutePath in saving || photo.length() > 0 || kept(photo).exists()) return
            photo.delete()
            record(photo.name).delete()
        }
    }

    /** Removes [photo], which the person doesn't want. False when it's still there, or is being saved. */
    fun remove(photo: File): Boolean = synchronized(lock) {
        if (photo.absolutePath in saving) return false
        photo.delete()
        kept(photo).delete()
        if (photo.exists() || kept(photo).exists()) return false
        mark(photo.name).delete()
        record(photo.name).delete()
    }

    /** The screen [owner] closed and waits for nothing any more. [left] finds what its camera wrote. */
    fun ownerGone(owner: String) {
        synchronized(lock) { atCamera.values.removeAll { it == owner } }
    }

    /** Photos that no screen waits for, and that aren't notes yet. */
    fun waiting(): List<File> = folder.listFiles().orEmpty()
        .filter { it.name.endsWith(RECORD) }
        .mapNotNull { record -> runCatching { File(record.readLines()[1]) }.getOrNull() }
        .filter { photo -> synchronized(lock) { photo.absolutePath !in atCamera && photo.absolutePath !in saving } }
        .filter { photo -> kept(photo).exists() || photo.length() > 0 }

    /** The ones of [waiting] that the camera said were taken. */
    fun left(): List<File> = waiting().filter { mark(it.name).exists() }

    /**
     * Makes [photo] into a note with [make], and removes the photo only after that. Null when that has been done, or is
     * being done. When it fails, the photo stays for a later try, and the error is passed on.
     */
    fun save(photo: File, make: (photo: File, via: String) -> LibraryItem): LibraryItem? {
        val key = photo.absolutePath
        synchronized(lock) {
            atCamera.remove(key)
            if (key in saving || !record(photo.name).exists()) return null
            saving += key
        }
        try {
            val via = record(photo.name).readLines().first()
            val kept = kept(photo)
            // Where it can't move, it is still read where the camera left it.
            val source = if (kept.exists() || photo.renameTo(kept)) kept else photo
            val item = make(source, via)
            // The record goes first: without it, nothing makes this photo into a note again.
            record(photo.name).delete()
            mark(photo.name).delete()
            source.delete()
            return item
        } finally {
            synchronized(lock) { saving -= key }
        }
    }

    private fun record(name: String) = File(folder, name + RECORD)

    private fun mark(name: String) = File(folder, name + TAKEN)

    private fun kept(photo: File) = File(folder, photo.name)

    companion object {
        private const val RECORD = ".record"
        private const val TAKEN = ".taken"

        private val lock = Any()

        /** Photos whose camera may still be open, and the screen that waits for each. */
        private val atCamera = HashMap<String, String>()
        private val saving = HashSet<String>()
    }
}

/** Saves photos outside any screen, so closing one doesn't stop it. It shows nothing: the screen that asked decides that. */
internal object CapturePhotos {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    fun of(context: Context) = PendingPhotos(File(context.applicationContext.noBackupFilesDir, "capture-photos"))

    /** Changes when a photo may wait for the person, or doesn't any more. */
    val changes = MutableStateFlow(0)

    /** Saves [photo], which was taken, as a note. The result is null when it was saved already. */
    fun save(context: Context, photo: File): Deferred<Result<LibraryItem?>> {
        val app = context.applicationContext
        return scope.async {
            runCatching {
                // Without the mark, a failed save is asked about instead of tried again.
                runCatching { of(app).taken(photo) }
                of(app).save(photo) { file, via -> PhotoCapture.notebookWithPhoto(app, InkRepository.shared(app), file, via) }
            }.also { result ->
                changes.update { it + 1 }
                if (result.getOrNull() != null) launch(Dispatchers.Main) { InkRepository.sharedOrNull()?.changed() }
            }
        }
    }

    /** Saves the photos that were taken and that earlier screens left. A failed one stays, and is asked about. */
    fun saveLeft(context: Context) {
        val app = context.applicationContext
        scope.launch {
            runCatching { of(app).left() }.getOrDefault(emptyList()).forEach { save(app, it).await() }
            changes.update { it + 1 }
        }
    }
}
