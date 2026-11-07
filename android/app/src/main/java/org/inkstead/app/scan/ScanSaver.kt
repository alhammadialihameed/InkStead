// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.content.Context
import android.graphics.Bitmap
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.Json
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import java.io.File

/** What a scan became, for the screen that opens next (Result A1). */
sealed interface ScanSaved {
    val recognize: Boolean

    /** A new PDF in [folder]; the reader opens it. */
    data class Pdf(val item: LibraryItem, val folder: String, override val recognize: Boolean) : ScanSaved

    /** A new notebook with the scans as its pages. */
    data class NewNotebook(val item: LibraryItem, val folder: String, override val recognize: Boolean) : ScanSaved

    /** Pages added to the open notebook; [firstPageId] is the first of them. */
    data class Pages(val count: Int, val notebookTitle: String, val firstPageId: String?, override val recognize: Boolean) : ScanSaved

    /** A PDF next to the note, embedded at its end. */
    data class Attached(val pdf: LibraryItem, val notePath: String, override val recognize: Boolean) : ScanSaved
}

/**
 * Saves a scan where the sheet says (Save A1): a PDF through the core's import, notebook pages
 * with the scan as a locked picture to write on, or a PDF embedded in a note. Off the main thread.
 */
object ScanSaver {
    /** A page ready to save: the JPEG and its pixel size. */
    class Prepared(val jpeg: ByteArray, val width: Int, val height: Int, val gray: () -> Pair<Bitmap, ByteArray>?)

    fun prepare(pages: List<ScanPage>): List<Prepared> = pages.map { page ->
        val bitmap = ScanImages.render(page, ScanImages.SAVE_MAX) ?: error("page ${page.id} could not be read")
        val jpeg = ScanImages.jpeg(bitmap)
        val w = bitmap.width
        val h = bitmap.height
        bitmap.recycle()
        Prepared(jpeg, w, h) {
            android.graphics.BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size)?.let { it to ScanImages.grayPixels(it) }
        }
    }

    fun save(context: Context, library: InkLibraryHandle, flow: ScanFlow, form: SaveForm): ScanSaved {
        val prepared = prepare(flow.pages)
        val stem = ScanSave.fileStem(form.name)
        return when (form.destination) {
            ScanDestination.Pdf -> {
                val item = importPdf(context, library, prepared, stem ?: error("no name"), form.folder)
                ScanSaved.Pdf(item, form.folder, form.recognize)
            }
            ScanDestination.NoteAttachment -> {
                val note = form.notePath ?: error("no note")
                val item = importPdf(context, library, prepared, stem ?: error("no name"), LibraryPaths.parentOf(note))
                val handle = library.openNote(note)
                handle.setText(ScanSave.embedAtEnd(handle.text(), LibraryPaths.fileName(item.path)))
                handle.save()
                ScanSaved.Attached(item, note, form.recognize)
            }
            ScanDestination.NotebookPages -> {
                val open = flow.notebook
                if (open != null) {
                    val origin = flow.origin as? ScanOrigin.Notebook
                    val at = ScanSave.insertIndex(open.state.pages.size, form.insertAt)
                    val (first, srcs) = addPages(open.notebookHandle, prepared, at, reuseFirst = false)
                    val path = origin?.path?.ifEmpty { null } ?: open.notebookPath
                    if (form.recognize && path.isNotEmpty()) recognizeAssets(library, path, srcs, prepared)
                    ScanSaved.Pages(prepared.size, origin?.title ?: open.state.notebookTitle, first, form.recognize)
                } else {
                    val item = library.createNotebookIn(form.folder, stem ?: error("no name"))
                    val notebook = library.openNotebook(item.notebookId ?: error("no notebook was made"))
                    val (_, srcs) = addPages(notebook, prepared, 0, reuseFirst = true)
                    if (form.recognize) recognizeAssets(library, item.path, srcs, prepared)
                    ScanSaved.NewNotebook(item, form.folder, form.recognize)
                }
            }
        }
    }

    /** Writes the PDF in the cache and imports it into [folder] (the core keeps the name free). */
    private fun importPdf(context: Context, library: InkLibraryHandle, prepared: List<Prepared>, stem: String, folder: String): LibraryItem {
        val dir = File(context.cacheDir, "scan-out").apply { deleteRecursively(); mkdirs() }
        val file = File(dir, "$stem.pdf")
        file.outputStream().use { out ->
            ScanPdf.write(
                prepared.map { p ->
                    val (w, h) = ScanPdf.pageSize(p.width, p.height)
                    ScanPdf.Page(p.jpeg, p.width, p.height, w, h)
                },
                stem,
                out,
            )
        }
        try {
            return library.importFile(file.path, folder)
        } finally {
            dir.deleteRecursively()
        }
    }

    /**
     * Adds one page per scan at [at], each with the scan as a locked picture filling the page, so
     * the pen writes on it (Capture A3: "You can write on it like any page"). A new notebook's
     * first page takes the first scan ([reuseFirst]). Returns the first page's id and the picture
     * of each page (`assets/…`).
     */
    private fun addPages(notebook: InkNotebookHandle, prepared: List<Prepared>, at: Int, reuseFirst: Boolean): Pair<String?, List<String>> {
        val canvasNotebook = CanvasBridge.support.notebook(notebook) ?: error("This core has no canvas")
        var first: String? = null
        val srcs = ArrayList<String>()
        prepared.forEachIndexed { i, p ->
            val summary = if (i == 0 && reuseFirst) {
                (notebook.pages().firstOrNull() ?: notebook.addPage(0, "blank")).also { notebook.setTemplate(it.id, "blank") }
            } else {
                notebook.addPage(at + i, "blank")
            }
            if (first == null) first = summary.id
            val handle = notebook.openPage(summary.id)
            val page = CanvasBridge.support.page(handle) ?: error("This core has no canvas")
            val src = canvasNotebook.addAsset(p.jpeg, "jpg")
            srcs += src
            val k = minOf(summary.width / p.width, summary.height / p.height)
            val w = p.width * k
            val h = p.height * k
            page.addObject(
                Json.write(
                    linkedMapOf(
                        "type" to "image", "x" to (summary.width - w) / 2, "y" to (summary.height - h) / 2, "w" to w, "h" to h, "rot" to 0,
                        "src" to src, "alt" to "", "opacity" to 1, "flipH" to false, "flipV" to false, "locked" to true,
                    ),
                ),
            )
            handle.save()
        }
        return first to srcs
    }

    /** OCR of the pictures in a notebook (`Name.ink/assets/…`), so search finds their words. */
    private fun recognizeAssets(library: InkLibraryHandle, notebookPath: String, srcs: List<String>, prepared: List<Prepared>) {
        val api = OcrBridge.of(library) ?: return
        val langs = OcrBridge.languages(org.inkstead.app.recognize.HandwritingReaders.preferredLanguages())
        Thread({
            srcs.zip(prepared).forEach { (src, p) ->
                val (bitmap, gray) = p.gray() ?: return@forEach
                runCatching {
                    api.ocrPage(LibraryPaths.join(notebookPath, src), 0, "px", bitmap.width.toDouble(), bitmap.height.toDouble(), bitmap.width, bitmap.height, gray, langs)
                }
                bitmap.recycle()
            }
            runCatching { org.inkstead.app.math.SearchMathBridge.search?.search(library)?.refreshSearchSources(notebookPath) }
        }, "inkstead-ocr-pages").apply { isDaemon = true; priority = Thread.NORM_PRIORITY - 1 }.start()
    }

    /** After pages went into the open notebook: show the first of them. On the main thread. */
    fun showInserted(controller: EditorController, firstPageId: String?) {
        controller.reloadPages(firstPageId ?: controller.state.currentPage.id)
    }
}
