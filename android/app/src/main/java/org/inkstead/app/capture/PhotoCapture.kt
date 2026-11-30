// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.content.Context
import android.net.Uri
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.canvas.CanvasImages
import org.inkstead.app.canvas.CanvasPrefs
import org.inkstead.app.canvas.CanvasPrefsStore
import org.inkstead.app.canvas.ImageLayout
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json
import org.inkstead.app.knowledge.knowledge
import org.inkstead.app.library.LibraryItem
import java.io.File

/**
 * Quick capture "Photo" (spec 07, quick capture step 5): a new notebook in the inbox with the
 * photo on its first page, scaled and stripped like any image on the canvas (PAG-17).
 */
object PhotoCapture {
    /** Makes the notebook from the camera's file. Touches the library, so not on the main thread. */
    fun notebookWithPhoto(context: Context, repository: InkRepository, photo: File, via: String): LibraryItem {
        val prefs = CanvasPrefsStore(context).load()
        val image = CanvasImages.prepare(context, Uri.fromFile(photo), prefs.imageOriginal, prefs.stripLocation)
            ?: throw IllegalArgumentException("The photo could not be read")
        val item = repository.knowledge.quickCapture("notebook", via)
        try {
            addPhoto(repository, item, image, prefs)
        } catch (e: Exception) {
            // The photo is tried again later, so no empty notebook stays behind each time. It is only in the trash.
            runCatching { repository.library.trashItem(item.path) }
            throw e
        }
        return item
    }

    private fun addPhoto(repository: InkRepository, item: LibraryItem, image: CanvasImages.Prepared, prefs: CanvasPrefs) {
        val notebook = repository.library.openNotebook(item.notebookId ?: throw IllegalStateException("No notebook was made"))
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
    }
}
