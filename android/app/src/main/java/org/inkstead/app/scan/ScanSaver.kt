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
    val languages: List<String>

    /** A new PDF in [folder]; the reader opens it. */
    data class Pdf(
        val item: LibraryItem,
        val folder: String,
        override val recognize: Boolean,
        override val languages: List<String> = emptyList(),
    ) : ScanSaved

    /** A new notebook with the scans as its pages ([count] of them). */
    data class NewNotebook(
        val item: LibraryItem,
        val folder: String,
        override val recognize: Boolean,
        val count: Int = 0,
        override val languages: List<String> = emptyList(),
    ) : ScanSaved

    /** Pages added to the open notebook; [firstPageId] is the first of them. */
    data class Pages(
        val count: Int,
        val notebookTitle: String,
        val firstPageId: String?,
        override val recognize: Boolean,
        val notebookPath: String = "",
        override val languages: List<String> = emptyList(),
    ) : ScanSaved

    /** A PDF next to the note, embedded at its end. */
    data class Attached(
        val pdf: LibraryItem,
        val notePath: String,
        override val recognize: Boolean,
        override val languages: List<String> = emptyList(),
    ) : ScanSaved
}

/**
 * Saves a scan where the sheet says (Save A1): a PDF through the core's import, notebook pages
 * with the scan as a locked picture to write on, or a PDF embedded in a note. Off the main thread.
 */
object ScanSaver {
    private class Prepared(val file: File, val width: Int, val height: Int)

    /** Finish every render before mutating a notebook. Keep the compressed pages on disk until OCR finishes. */
    private fun prepare(pages: List<ScanPage>, dir: File): List<Prepared> = pages.map { page ->
        val bitmap = ScanImages.render(page, ScanImages.SAVE_MAX) ?: error("page ${page.id} could not be read")
        try {
            val file = File(dir, "${page.id}.jpg")
            file.outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.JPEG, 85, it)) }
            Prepared(file, bitmap.width, bitmap.height)
        } finally {
            bitmap.recycle()
        }
    }

    fun save(context: Context, library: InkLibraryHandle, flow: ScanFlow, form: SaveForm): ScanSaved {
        val pages = flow.pages
        val stem = ScanSave.fileStem(form.name)
        return when (form.destination) {
            ScanDestination.Pdf -> {
                val item = importPdf(context, library, pages, stem ?: error("no name"), form.folder)
                ScanSaved.Pdf(item, form.folder, form.recognize, form.languages)
            }
            ScanDestination.NoteAttachment -> {
                val note = form.notePath ?: error("no note")
                val item = importPdf(context, library, pages, stem ?: error("no name"), LibraryPaths.parentOf(note))
                val handle = library.openNote(note)
                handle.setText(ScanSave.embedAtEnd(handle.text(), LibraryPaths.fileName(item.path)))
                handle.save()
                ScanSaved.Attached(item, note, form.recognize, form.languages)
            }
            ScanDestination.NotebookPages -> {
                val dir = File(context.cacheDir, "scan-pages-${java.util.UUID.randomUUID()}").apply { check(mkdirs()) }
                var readingAssets = false
                try {
                    val prepared = prepare(pages, dir)
                    val open = flow.notebook
                    if (open != null) {
                        val origin = flow.origin as? ScanOrigin.Notebook
                        val at = ScanSave.insertIndex(open.state.pages.size, form.insertAt)
                        val (first, srcs) = addPages(open.notebookHandle, prepared, at, reuseFirst = false)
                        val path = origin?.path?.ifEmpty { null } ?: open.notebookPath
                        val reading = if (path.isEmpty()) 0 else readsAtSave(form, prepared.size)
                        if (reading > 0) readingAssets = recognizeAssets(library, path, srcs, prepared, form.languages)
                        ScanSaved.Pages(prepared.size, origin?.title ?: open.state.notebookTitle, first, reading > 0, path, form.languages)
                    } else {
                        val item = library.createNotebookIn(form.folder, stem ?: error("no name"))
                        val notebook = library.openNotebook(item.notebookId ?: error("no notebook was made"))
                        val (_, srcs) = addPages(notebook, prepared, 0, reuseFirst = true)
                        val reading = readsAtSave(form, prepared.size)
                        if (reading > 0) readingAssets = recognizeAssets(library, item.path, srcs, prepared, form.languages)
                        ScanSaved.NewNotebook(item, form.folder, reading > 0, prepared.size, form.languages)
                    }
                } finally {
                    if (!readingAssets) dir.deleteRecursively()
                }
            }
        }
    }

    private fun readsAtSave(form: SaveForm, count: Int): Int =
        ScanSave.picturesReadAtSave(form.destination, form.recognize, org.inkstead.app.search.NotebookPictureReader.available, count)

    internal fun writeCopy(pages: List<ScanPage>, stem: String, stream: java.io.OutputStream) {
        stream.buffered().use { out ->
            ScanPdf.write(pages.size, stem, out) { index ->
                val page = pages[index]
                val image = ScanImages.render(page, ScanImages.SAVE_MAX) ?: error("page ${page.id} could not be read")
                try {
                    val (w, h) = ScanPdf.pageSize(image.width, image.height)
                    ScanPdf.Page(ScanImages.jpeg(image), image.width, image.height, w, h)
                } finally {
                    image.recycle()
                }
            }
        }
    }

    /** Writes the PDF in the cache and imports it into [folder] (the core keeps the name free). */
    private fun importPdf(context: Context, library: InkLibraryHandle, pages: List<ScanPage>, stem: String, folder: String): LibraryItem {
        val dir = File(context.cacheDir, "scan-out-${java.util.UUID.randomUUID()}").apply { check(mkdirs()) }
        val file = File(dir, "$stem.pdf")
        try {
            writeCopy(pages, stem, file.outputStream())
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
            val src = canvasNotebook.addAsset(p.file.readBytes(), "jpg")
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

    /**
     * Reads the pictures just added to a notebook (`Name.ink/assets/…`), so search and the find bar
     * find their words, on a thread of its own; the background queue reads any it misses later.
     * Search counts down as each page is done.
     */
    private fun recognizeAssets(
        library: InkLibraryHandle,
        notebookPath: String,
        srcs: List<String>,
        prepared: List<Prepared>,
        selectedLanguages: List<String> = emptyList(),
    ): Boolean {
        if (!org.inkstead.app.search.NotebookPictureReader.available || prepared.isEmpty()) return false
        val langs = if (selectedLanguages.isNotEmpty()) {
            OcrBridge.languages(org.inkstead.app.recognize.HandwritingReaders.preferredLanguages(), selectedLanguages)
        } else {
            org.inkstead.app.search.NotebookPictureReader.languages()
        }
        Thread({
            try {
                srcs.zip(prepared).forEach { (src, p) ->
                    if (org.inkstead.app.search.NotebookPictureReader.read(library, notebookPath, src, p.file, langs)) {
                        runCatching { org.inkstead.app.math.SearchMathBridge.search?.search(library)?.refreshSearchSources(notebookPath) }
                        org.inkstead.app.search.HandwritingQueue.pictureRead()
                    }
                }
            } finally {
                prepared.first().file.parentFile?.deleteRecursively()
            }
        }, "inkstead-ocr-pages").apply { isDaemon = true; priority = Thread.NORM_PRIORITY - 1 }.start()
        return true
    }

    /** After pages went into the open notebook: show the first of them. On the main thread. */
    fun showInserted(controller: EditorController, firstPageId: String?) {
        controller.reloadPages(firstPageId ?: controller.state.currentPage.id)
    }
}
