// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.document.DocBookmark
import org.inkstead.app.document.DocHit
import org.inkstead.app.document.DocKind
import org.inkstead.app.document.DocRect
import org.inkstead.app.document.DocSize
import org.inkstead.app.document.DocumentHandle
import org.inkstead.app.document.DocumentSupport
import org.inkstead.app.document.EpubLocation
import org.inkstead.app.document.FieldKind
import org.inkstead.app.document.FormField
import org.inkstead.app.document.Highlight
import org.inkstead.app.document.OutlineEntry
import org.inkstead.app.document.OwnOutlineEntry
import org.inkstead.app.document.ReadingPage
import org.inkstead.app.document.TextRun
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.reader.PdfOpenException
import org.inkstead.core.InksteadException
import org.inkstead.core.InkDocument
import org.inkstead.core.DocHit as FfiDocHit
import org.inkstead.core.DocKind as FfiDocKind
import org.inkstead.core.DocRect as FfiDocRect
import org.inkstead.core.EpubLocation as FfiEpubLocation
import org.inkstead.core.FieldKind as FfiFieldKind
import org.inkstead.core.FormField as FfiFormField
import org.inkstead.core.Highlight as FfiHighlight
import org.inkstead.core.OutlineEntry as FfiOutlineEntry
import org.inkstead.core.TextRun as FfiTextRun

/**
 * [DocumentSupport] on top of the M3 UniFFI bindings (InkLibrary.openDocument and InkDocument).
 * Only translates types. DocumentBridge finds this object by name; it is compiled only when the
 * bindings carry the document API, and it needs a library opened by [NativeCore].
 *
 * UniFFI names as in NativeCore: records are data classes with camelCase fields, enums are
 * UPPER_SNAKE_CASE, u32 is UInt, u8 is UByte, `Vec<u8>` is ByteArray, and errors are thrown as
 * InksteadException.
 */
object NativeDocuments : DocumentSupport {
    override val isNative: Boolean = true

    private fun ffi(library: InkLibraryHandle) =
        (library as? NativeLibrary)?.lib ?: throw IllegalArgumentException("Documents need a library opened by the native core")

    override fun openDocument(library: InkLibraryHandle, path: String): DocumentHandle =
        open(path) { ffi(library).openDocument(path) }

    override fun openPdfWithPassword(library: InkLibraryHandle, path: String, password: String?): DocumentHandle =
        open(path) { ffi(library).openPdfWithPassword(path, password) }

    private inline fun open(path: String, read: () -> InkDocument): DocumentHandle = try {
        NativeDocument(path, read())
    } catch (_: InksteadException.PdfPasswordRequired) {
        throw PdfOpenException.Required()
    } catch (_: InksteadException.PdfPasswordIncorrect) {
        throw PdfOpenException.Incorrect()
    } catch (_: InksteadException.PdfOpenCancelled) {
        throw PdfOpenException.Cancelled()
    } catch (_: InksteadException.Locked) {
        throw PdfOpenException.Locked()
    }

    override fun saveWebNote(library: InkLibraryHandle, url: String, parent: String): org.inkstead.app.document.WebNoteResult =
        ffi(library).saveWebNote(url, parent).app()

    override fun refreshWebNote(library: InkLibraryHandle, path: String): String = ffi(library).refreshWebNote(path)

    override fun mergeWebNote(library: InkLibraryHandle, path: String): org.inkstead.app.document.WebRefreshResult {
        val r = ffi(library).mergeWebNote(path)
        return org.inkstead.app.document.WebRefreshResult(
            text = r.text,
            paragraphsDiffer = r.paragraphsDiffer.toInt(),
            changes = r.changes.map { org.inkstead.app.document.WebChange(it.old.orEmpty(), it.new.orEmpty()) },
        )
    }

    override fun queueWebPage(library: InkLibraryHandle, url: String, parent: String) = ffi(library).queueWebPage(url, parent)

    override fun savePendingWebPages(library: InkLibraryHandle): List<org.inkstead.app.document.WebNoteResult> =
        ffi(library).savePendingWebPages().map { it.app() }

    private fun org.inkstead.core.WebNote.app() = org.inkstead.app.document.WebNoteResult(
        path, title, partial, pictures.toInt(), missingPictures.toInt(),
    )

    override fun importWebPage(library: InkLibraryHandle, url: String, html: String, parent: String): LibraryItem {
        val item = ffi(library).importWebPage(url, html, parent)
        return library.item(item.path)
    }

    override fun importOffice(library: InkLibraryHandle, sourcePath: String, parent: String): LibraryItem {
        val item = ffi(library).importOffice(sourcePath, parent)
        return library.item(item.path)
    }

    override fun setDocumentMeta(library: InkLibraryHandle, path: String, meta: Map<String, String>) {
        if (meta.isEmpty()) return
        val entries = meta.entries.toList()
        ffi(library).setDocumentMeta(path, entries.map { it.key }, entries.map { it.value })
    }
}

internal class NativeDocument(override val path: String, internal val doc: InkDocument) : DocumentHandle {
    override fun annotatedPages(): List<Int> = doc.annotatedPages().map { it.toInt() }
    override fun kind(): DocKind = when (doc.kind()) {
        FfiDocKind.PDF -> DocKind.Pdf
        FfiDocKind.EPUB -> DocKind.Epub
    }

    override fun title(): String = doc.title()

    override fun pageCount(): Int = doc.pageCount().toInt()

    override fun pageLabel(page: Int): String = doc.pageLabel(page.u())
    override fun pageSize(page: Int): DocSize = doc.pageSize(page.u()).let { DocSize(it.width, it.height) }

    override fun outline(): List<OutlineEntry> = doc.outline().map { it.toApp() }

    override fun pageText(page: Int): List<TextRun> = doc.pageText(page.u()).map { it.toApp() }

    override fun search(query: String, limit: Int): List<DocHit> = doc.search(query, limit.u()).map { it.toApp() }

    override fun renderPage(page: Int, scale: Float): ByteArray = doc.renderPage(page.u(), scale)

    override fun renderTile(page: Int, scale: Float, rect: DocRect): ByteArray = doc.renderTile(page.u(), scale, rect.toFfi())

    override fun openInkPage(page: Int): InkPageHandle = NativePage(doc.openInkPage(page.u()))

    override fun margin(page: Int): Float = doc.margin(page.u())

    override fun setMargin(page: Int, widthPt: Float) = doc.setMargin(page.u(), widthPt)

    override fun highlights(): List<Highlight> = doc.highlights().map { it.toApp() }

    override fun addHighlight(page: Int?, rects: List<DocRect>, cfi: String?, quote: String, color: String, note: String): Highlight =
        doc.addHighlight(page?.u(), rects.map { it.toFfi() }, cfi, quote, color, note).toApp()

    override fun updateHighlight(id: String, color: String, note: String) = doc.updateHighlight(id, color, note)

    override fun deleteHighlight(id: String) = doc.deleteHighlight(id)

    override fun formFields(page: Int): List<FormField> = doc.formFields(page.u()).map { it.toApp() }

    override fun setFormValue(fieldId: String, value: String) = doc.setFormValue(fieldId, value)

    override fun exportPdf(destPath: String, flatten: Boolean) = doc.exportPdf(destPath, flatten)

    override fun excerpt(page: Int, rect: DocRect, png: ByteArray, notePath: String): String =
        doc.excerpt(page.u(), rect.toFfi(), png, notePath)

    override fun epubPosition(): EpubLocation? = doc.epubPosition()?.let { EpubLocation(it.href, it.cfi, it.progression) }

    override fun setEpubPosition(location: EpubLocation) =
        doc.setEpubPosition(FfiEpubLocation(href = location.href, cfi = location.cfi, progression = location.progression))

    override fun epubToc(): List<OutlineEntry> = doc.epubToc().map { it.toApp() }

    override fun epubResource(href: String): ByteArray = doc.epubResource(href)

    override fun bookmarks(): List<DocBookmark> =
        doc.bookmarks().map { DocBookmark(it.id, it.page?.toInt(), it.href, it.title, it.createdMs) }

    override fun addBookmark(page: Int?, href: String?, title: String): String = doc.addBookmark(page?.u(), href, title)

    override fun removeBookmark(id: String) = doc.removeBookmark(id)

    override fun addAnnotation(kind: String, page: Int?, rects: List<DocRect>, cfi: String?, quote: String, color: String, note: String): Highlight =
        doc.addAnnotation(kind, page?.u(), rects.map { it.toFfi() }, cfi, quote, color, note).toApp()

    override fun ownOutline(): List<OwnOutlineEntry> =
        doc.ownOutline().map { OwnOutlineEntry(it.id, it.title, it.level.toInt(), it.page?.toInt(), it.href, it.createdMs) }

    override fun setOwnOutlineEntry(id: String?, title: String, level: Int, page: Int?, href: String?): String =
        doc.setOwnOutlineEntry(id, title, level.coerceIn(1, 6).toUByte(), page?.u(), href)

    override fun removeOwnOutlineEntry(id: String) = doc.removeOwnOutlineEntry(id)

    override fun insertPageAfter(page: Int, paper: String): String = doc.insertPageAfter(page.u(), paper)

    override fun readingOrder(): List<ReadingPage> = doc.readingOrder().map { ReadingPage(it.pdfPage?.toInt(), it.inkPage) }

    override fun deleteInsertedPage(inkPage: String) = doc.deleteInsertedPage(inkPage)

    override fun openInsertedPage(inkPage: String): InkPageHandle = NativePage(doc.openInsertedPage(inkPage))

    override fun setHighlightKind(id: String, kind: String) = doc.setHighlightKind(id, kind)

    override fun readingPage(): Int? = doc.readingPage()?.toInt()

    override fun setReadingPage(page: Int) = doc.setReadingPage(page.u())

    override fun save() = doc.save()

    override fun close() = doc.closeDocument()
}

private fun Int.u(): UInt = coerceAtLeast(0).toUInt()

private fun DocRect.toFfi() = FfiDocRect(x = x, y = y, width = width, height = height)

private fun FfiDocRect.toApp() = DocRect(x = x, y = y, width = width, height = height)

private fun FfiOutlineEntry.toApp() = OutlineEntry(title = title, level = level.toInt(), page = page?.toInt(), href = href)

private fun FfiTextRun.toApp() = TextRun(text = text, rects = rects.map { it.toApp() })

private fun FfiDocHit.toApp() = DocHit(page = page?.toInt(), href = href, rects = rects.map { it.toApp() }, snippet = snippet)

private fun FfiHighlight.toApp() = Highlight(
    id = id,
    page = page?.toInt(),
    rects = rects.map { it.toApp() },
    cfi = cfi,
    quote = quote,
    color = color,
    note = note,
    createdMs = createdMs,
    kind = kind,
)

private fun FfiFieldKind.toApp(): FieldKind = when (this) {
    FfiFieldKind.TEXT -> FieldKind.Text
    FfiFieldKind.CHECKBOX -> FieldKind.Checkbox
    FfiFieldKind.RADIO -> FieldKind.Radio
}

private fun FfiFormField.toApp() = FormField(
    id = id,
    name = name,
    kind = kind.toApp(),
    page = page.toInt(),
    rect = rect.toApp(),
    value = value,
    options = options,
    readOnly = readOnly,
)
