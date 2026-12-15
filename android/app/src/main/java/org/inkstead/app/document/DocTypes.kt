// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.library.LibraryItem

/*
 * The app's own copy of the PDF and EPUB types in the core API (inkstead-ffi, M3). The reader
 * screens only use these, so that they compile and run with or without the generated bindings;
 * NativeDocuments maps them one to one. Positions are PDF points with the origin at the top left
 * of the visible page, y down (DOC-02). Pages are counted from 0 here and in the core; links and
 * labels shown to people count from 1 (`#page=N`, "p. 12").
 *
 * This package has no Android imports, so its logic is tested on the JVM.
 */

enum class DocKind { Pdf, Epub }

data class DocSize(val width: Float, val height: Float)

/** One entry of the outline or the EPUB table of contents. [level] starts at 0. */
data class OutlineEntry(val title: String, val level: Int, val page: Int?, val href: String?)

data class DocRect(val x: Float, val y: Float, val width: Float, val height: Float) {
    val right: Float get() = x + width
    val bottom: Float get() = y + height
    val centerX: Float get() = x + width / 2
    val centerY: Float get() = y + height / 2

    fun contains(px: Float, py: Float): Boolean = px >= x && px <= right && py >= y && py <= bottom

    fun union(o: DocRect): DocRect {
        val l = minOf(x, o.x)
        val t = minOf(y, o.y)
        return DocRect(l, t, maxOf(right, o.right) - l, maxOf(bottom, o.bottom) - t)
    }

    fun intersects(o: DocRect): Boolean = x < o.right && o.x < right && y < o.bottom && o.y < bottom

    companion object {
        fun unionOf(rects: Iterable<DocRect>): DocRect? = rects.reduceOrNull { a, b -> a.union(b) }

        /** The rectangle spanned by two corners, in any order. */
        fun spanning(x1: Float, y1: Float, x2: Float, y2: Float): DocRect =
            DocRect(minOf(x1, x2), minOf(y1, y2), kotlin.math.abs(x2 - x1), kotlin.math.abs(y2 - y1))
    }
}

/**
 * A highlight or a note on a passage (DOC-03, DOC-09). PDF highlights have [page] and [rects];
 * EPUB highlights have [cfi], which holds a Readium Locator as JSON. [color] is "#RRGGBBAA".
 */
data class Highlight(
    val id: String,
    val page: Int?,
    val rects: List<DocRect>,
    val cfi: String?,
    val quote: String,
    val color: String,
    val note: String,
    val createdMs: Long,
    /**
     * How it is drawn (flow 4, Mark A1 and A2): [MarkKinds.HIGHLIGHT], [MarkKinds.UNDERLINE],
     * [MarkKinds.STRIKETHROUGH] or `note`.
     */
    val kind: String = MarkKinds.HIGHLIGHT,
) {
    /** Drawn as a line under or through the words instead of a marker. */
    val isLine: Boolean get() = kind == MarkKinds.UNDERLINE || kind == MarkKinds.STRIKETHROUGH
}

/**
 * A heading of the reader's own outline ("Your outline", flow 4 Nav A1), beside the book's
 * contents; it lives in the annotation document, so it syncs with the file. PDF entries have a
 * [page] (from 0), ePub entries the chapter [href]. [level] runs from 1 to 6.
 */
data class OwnOutlineEntry(val id: String, val title: String, val level: Int, val page: Int?, val href: String?, val createdMs: Long)

/**
 * A page in reading order: a PDF page, or a page inserted after one ("Insert page after", flow 4
 * Nav A2), which lives only in the companion notebook; the PDF file stays the same.
 */
data class ReadingPage(val pdfPage: Int?, val inkPage: String?) {
    val isInserted: Boolean get() = pdfPage == null
}

/** A bookmark at a PDF [page] or an EPUB [href] (DOC-04), kept in the `.md` next to the file. */
data class DocBookmark(val id: String, val page: Int?, val href: String?, val title: String, val createdMs: Long)

/** One line of page text in reading order, with its rectangles (per character or per line). */
data class TextRun(val text: String, val rects: List<DocRect>)

/** A search hit. [snippet] marks the match with U+0002 and U+0003, like library search. */
data class DocHit(val page: Int?, val href: String?, val rects: List<DocRect>, val snippet: String)

enum class FieldKind { Text, Checkbox, Radio }

/**
 * A fillable field (DOC-15). For a checkbox [value] is "true" or "false"; a radio button carries
 * its export value as the first entry of [options] and the group's value in [value].
 */
data class FormField(
    val id: String,
    val name: String,
    val kind: FieldKind,
    val page: Int,
    val rect: DocRect,
    val value: String,
    val options: List<String>,
    val readOnly: Boolean,
)

/**
 * A reading position in an EPUB. [cfi] holds a Readium Locator as JSON (the same on every
 * platform); [progression] runs from 0 to 1 over the whole book.
 */
data class EpubLocation(val href: String, val cfi: String, val progression: Float)

/**
 * An open PDF or EPUB. The original file is never changed: ink goes to `File.pdf.ink/`,
 * highlights, notes, form values and the position to `File.pdf.md` (DOC-07). Rendering and
 * search can take a while on a large document, so the reader calls them off the main thread.
 */
interface DocumentHandle {
    fun annotatedPages(): List<Int> = throw UnsupportedOperationException()
    val path: String

    fun kind(): DocKind
    fun title(): String
    fun pageCount(): Int
    fun pageLabel(page: Int): String = (page + 1).toString()
    fun pageSize(page: Int): DocSize
    fun outline(): List<OutlineEntry>

    /** Empty when the PDF has no text layer or forbids copying text (Q-DOC-6). */
    fun pageText(page: Int): List<TextRun>
    fun search(query: String, limit: Int): List<DocHit>

    /** A PNG of the whole page at [scale] pixels per point. */
    fun renderPage(page: Int, scale: Float): ByteArray

    /** A PNG of [rect] (in points) at [scale] pixels per point. */
    fun renderTile(page: Int, scale: Float, rect: DocRect): ByteArray

    /** The ink on a page, the same handle as a notebook page (strokes, eraser, lasso, undo). */
    fun openInkPage(page: Int): InkPageHandle

    /** Width of the extra margin on the right of a page, in points (DOC-05). */
    fun margin(page: Int): Float
    fun setMargin(page: Int, widthPt: Float)

    fun highlights(): List<Highlight>
    fun addHighlight(page: Int?, rects: List<DocRect>, cfi: String?, quote: String, color: String, note: String): Highlight
    fun updateHighlight(id: String, color: String, note: String)
    fun deleteHighlight(id: String)

    fun formFields(page: Int): List<FormField>
    fun setFormValue(fieldId: String, value: String)

    /** Writes a new PDF with ink, highlights and form values; the original stays as it is. */
    fun exportPdf(destPath: String, flatten: Boolean)

    /**
     * Appends the excerpt image ([png]) and a `[[File.pdf#page=N]]` link to the note at
     * [notePath] (DOC-10) and returns the note's path.
     */
    fun excerpt(page: Int, rect: DocRect, png: ByteArray, notePath: String): String

    fun epubPosition(): EpubLocation?
    fun setEpubPosition(location: EpubLocation)
    fun epubToc(): List<OutlineEntry>
    fun epubResource(href: String): ByteArray

    /** The PDF page last read on any device, counted from 0; null before the first page turn (DOC-01). */
    fun bookmarks(): List<DocBookmark> = emptyList()

    /** Adds a bookmark and returns its id. */
    fun addBookmark(page: Int?, href: String?, title: String): String = ""

    fun removeBookmark(id: String) = Unit

    fun readingPage(): Int? = null
    fun setReadingPage(page: Int) = Unit

    /** Like [addHighlight] with a kind (Underline and Strikethrough, flow 4 Mark A1). */
    fun addAnnotation(kind: String, page: Int?, rects: List<DocRect>, cfi: String?, quote: String, color: String, note: String): Highlight =
        addHighlight(page, rects, cfi, quote, color, note).copy(kind = kind)

    /** "Your outline": the reader's own headings, in page order. */
    fun ownOutline(): List<OwnOutlineEntry> = emptyList()

    /** Adds a heading of your own ([id] null) or changes one; returns its id. */
    fun setOwnOutlineEntry(id: String?, title: String, level: Int, page: Int?, href: String?): String =
        throw UnsupportedOperationException("Your outline needs the core")

    fun removeOwnOutlineEntry(id: String) = Unit

    /**
     * "Insert page after": a page of your own after PDF page [page] (from 0), with a built-in
     * paper (`blank`, `lined`, `dotted`, `grid`). Returns its ink page id.
     */
    fun insertPageAfter(page: Int, paper: String): String = throw UnsupportedOperationException("Inserted pages need the core")

    /** PDF pages and inserted pages in reading order. */
    fun readingOrder(): List<ReadingPage> = (0 until pageCount()).map { ReadingPage(it, null) }

    /** Removes an inserted page; PDF pages cannot be removed. */
    fun deleteInsertedPage(inkPage: String) = Unit

    /** The ink of an inserted page, to write on like a PDF page's ink. */
    fun openInsertedPage(inkPage: String): InkPageHandle = throw UnsupportedOperationException("Inserted pages need the core")

    /** Mark A2: turns a mark into a highlight, an underline or a strikethrough. */
    fun setHighlightKind(id: String, kind: String): Unit = throw UnsupportedOperationException("Mark kinds need the core")

    /** Writes the `.md` and the ink. Called when the reader pauses. */
    fun save()

    /** Like [save], and also writes `position` and `progress` to the `.md` (Q-DOC-8). Called when the reader closes. */
    fun close() = save()
}

/**
 * The documents part of the core. [org.inkstead.app.core.DocumentBridge] picks the native one
 * when the bindings have the M3 API, and [StubDocuments] otherwise.
 */
interface DocumentSupport {
    /** True for the Rust core. */
    val isNative: Boolean

    /** Opens a PDF or EPUB in [library] by its library path. */
    fun openDocument(library: InkLibraryHandle, path: String): DocumentHandle

    fun openPdfWithPassword(library: InkLibraryHandle, path: String, password: String?): DocumentHandle =
        throw UnsupportedOperationException("Password-protected PDFs require the native core")

    /**
     * The core's own web page route (DOC-12): it turns [html] into a PDF in [parent], with the
     * URL in the `.pdf.md`. The Android app prints with the web view first and uses this only
     * when printing fails.
     */
    fun importWebPage(library: InkLibraryHandle, url: String, html: String, parent: String): LibraryItem

    /**
     * DOC-16 "Save as note": the core fetches the page once as an anonymous visitor and writes its
     * readable part as a Markdown note in [parent]. Blocking. Fails with a message starting with
     * `no-readable-part` (offer "Save as PDF") or `network:` (keep the link with [queueWebPage]).
     */
    fun saveWebNote(library: InkLibraryHandle, url: String, parent: String): WebNoteResult

    /** "Refresh from the web": the note's new text, compared before replacing. */
    fun refreshWebNote(library: InkLibraryHandle, path: String): String

    /**
     * "Refresh from the web" (DOC-16): fetches the page again and merges only the paragraphs it changed into the
     * note, keeping highlights and the person's own writing. The note is not changed here; show the comparison,
     * then put [WebRefreshResult.text] in with [org.inkstead.app.library.NoteSession.setTextInParts]. Blocking.
     */
    fun mergeWebNote(library: InkLibraryHandle, path: String): WebRefreshResult =
        throw UnsupportedOperationException("network: refreshing needs the native core")

    /** No network: keeps the link to save later (device data). */
    fun queueWebPage(library: InkLibraryHandle, url: String, parent: String)

    /** Back online: saves the waiting links. */
    fun savePendingWebPages(library: InkLibraryHandle): List<WebNoteResult>

    /**
     * DOC-11 on Android: the core turns the Word, Excel or PowerPoint file at [sourcePath] into a
     * text PDF in [parent], with its origin in the `.pdf.md`. The original is not copied. Throws
     * with a message containing `office:` when the file cannot be converted; see [OfficeImport].
     */
    fun importOffice(library: InkLibraryHandle, sourcePath: String, parent: String): LibraryItem

    /**
     * After the app imported a PDF it made itself (a printed web page, DOC-12): records where it
     * came from in `File.pdf.md`. Keys the core knows: `source-url`, `saved`, `author`,
     * `published`, `source-original`, `conversion-method`; others are ignored.
     */
    fun setDocumentMeta(library: InkLibraryHandle, path: String, meta: Map<String, String>) = Unit
}

/** "The page changed" (DOC-16): the note with the page's changes merged in, and what differs. */
data class WebRefreshResult(
    val text: String,
    /** "N paragraphs differ": changed, added and removed. */
    val paragraphsDiffer: Int,
    /** What changed per paragraph, in the note's order; at most 100, [paragraphsDiffer] is complete. */
    val changes: List<WebChange>,
)

/** One paragraph that differs: what the note had and what the page has now (either may be empty). */
data class WebChange(val removed: String, val added: String)

/** What "Save as note" made (DOC-16). */
data class WebNoteResult(
    val path: String,
    val title: String,
    /** Only what an anonymous visitor sees was saved (login or paywall). */
    val partial: Boolean,
    val pictures: Int,
    val missingPictures: Int,
)
