// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.content.Context
import android.net.Uri
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.canvas.CanvasImages
import org.inkstead.app.canvas.CanvasPrefsStore
import org.inkstead.app.canvas.ImageLayout
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json
import org.inkstead.app.library.LibraryItem
import java.io.File

/**
 * Quick capture "Photo" (spec 07, quick capture step 5): a new notebook in the inbox with the
 * photo on its first page, scaled and stripped like any image on the canvas (PAG-17).
 */
object PhotoCapture {
    /**
     * Adds a waiting camera photo to its Quick Capture notebook, made the first time and found again by the record
     * after that, so a retry or a screen made again never makes a second one (CAP-2). The photo and its record are
     * deleted only after the notebook's page was saved (CAP-1); any failure throws and leaves the photo waiting.
     * Touches the library, so not on the main thread.
     */
    fun addWaitingPhoto(
        context: Context,
        repository: InkRepository,
        photo: PendingPhotos.Photo,
        makeNotebook: () -> LibraryItem,
    ): LibraryItem {
        // A photo is only added to the library it was taken for.
        if (photo.library != repository.libraryRoot) throw IllegalStateException("The photo is for another library")
        check(!photo.hasLegacyCaptureClaim) { "The original capture notebook is unknown" }
        var ready = if (photo.moved) photo else PendingPhotos.retryMove(context, photo)
        val prefs = CanvasPrefsStore(context).load()
        val image = CanvasImages.prepare(context, Uri.fromFile(File(ready.file)), prefs.imageOriginal, prefs.stripLocation)
            ?: throw IllegalArgumentException("The photo could not be read")
        // A claim follows the notebook when it moves, even if a different item now uses the old path.
        val item = ready.captureNotebookId?.let(repository.library::notebookItem)
            ?: makeNotebook().also {
                ready = PendingPhotos.claimCapture(context, ready, requireNotNull(it.notebookId))
            }
        val notebookId = requireNotNull(ready.captureNotebookId)
        check(item.notebookId == notebookId) { "The capture notebook changed" }
        val notebook = repository.library.openNotebook(notebookId)
        check(notebook.id == notebookId) { "The capture notebook changed" }
        val page = notebook.pages().first()
        val handle = notebook.openPage(page.id)
        val canvasNotebook = CanvasBridge.support.notebook(notebook) ?: throw IllegalStateException("This core has no canvas")
        val canvasPage = CanvasBridge.support.page(handle) ?: throw IllegalStateException("This core has no canvas")
        val src = canvasNotebook.addAsset(image.bytes, image.ext)
        val rect = ImageLayout.place(listOf(image.width to image.height), InkRect(0f, 0f, page.width, page.height), page.width).first()
        canvasPage.addObject(
            Json.write(
                linkedMapOf(
                    "type" to "image", "x" to rect.x, "y" to rect.y, "w" to rect.width, "h" to rect.height, "rot" to 0,
                    "src" to src, "alt" to "", "opacity" to 1, "flipH" to false, "flipV" to false, "locked" to prefs.lockImages,
                ),
            ),
        )
        handle.save()
        PendingPhotos.done(context, ready)
        return item
    }
}
