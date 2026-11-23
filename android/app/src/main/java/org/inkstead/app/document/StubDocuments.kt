// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import java.io.ByteArrayOutputStream
import java.io.DataOutputStream
import java.io.File
import java.util.zip.CRC32
import java.util.zip.Deflater
import java.util.zip.DeflaterOutputStream
import kotlin.math.ceil
import kotlin.math.roundToInt

/**
 * Documents without the native core: every PDF opens as a three-page A4 document with blank
 * pages, so the reader, the pens and the panels can be tried and tested. Ink, highlights,
 * margins and form values live in memory only. EPUBs need the real file and the core, so the
 * stub has no reflowable content to give.
 */
class StubDocuments : DocumentSupport {
    override val isNative: Boolean = false

    private val open = HashMap<String, StubDocument>()

    @Synchronized
    override fun openDocument(library: InkLibraryHandle, path: String): DocumentHandle =
        open.getOrPut(path) { StubDocument(path) }

    // DOC-16: the stub fetches nothing; the core's tests cover saved pages.
    override fun saveWebNote(library: InkLibraryHandle, url: String, parent: String): WebNoteResult =
        throw IllegalStateException("network: this build of the core does not fetch web pages")

    override fun refreshWebNote(library: InkLibraryHandle, path: String): String =
        throw IllegalStateException("network: this build of the core does not fetch web pages")

    override fun queueWebPage(library: InkLibraryHandle, url: String, parent: String) = Unit

    override fun savePendingWebPages(library: InkLibraryHandle): List<WebNoteResult> = emptyList()

    override fun importWebPage(library: InkLibraryHandle, url: String, html: String, parent: String): LibraryItem {
        val name = DocFiles.webPageName(Regex("<title>(.*?)</title>", RegexOption.IGNORE_CASE).find(html)?.groupValues?.get(1), url)
        val dir = File(System.getProperty("java.io.tmpdir"), "inkstead-stub-${System.nanoTime()}").apply { mkdirs() }
        return try {
            val file = File(dir, name).apply { writeBytes(ByteArray(0)) }
            library.importFile(file.absolutePath, parent)
        } finally {
            dir.deleteRecursively()
        }
    }

    /** An empty `Name.pdf`, like the web page stub; the core does the real conversion. */
    override fun importOffice(library: InkLibraryHandle, sourcePath: String, parent: String): LibraryItem {
        val stem = File(sourcePath).nameWithoutExtension.ifBlank { "Untitled" }
        val dir = File(System.getProperty("java.io.tmpdir"), "inkstead-stub-${System.nanoTime()}").apply { mkdirs() }
        return try {
            val file = File(dir, "$stem.pdf").apply { writeBytes(ByteArray(0)) }
            library.importFile(file.absolutePath, parent)
        } finally {
            dir.deleteRecursively()
        }
    }
}

/** The fake three-page PDF. */
class StubDocument(override val path: String) : DocumentHandle {
    private val kind = DocFiles.kindOf(path) ?: DocKind.Pdf
    private val ink: InkNotebookHandle
    private val inkPages: List<String>
    private val highlights = ArrayList<Highlight>()
    private val margins = HashMap<Int, Float>()
    private val values = HashMap<String, String>()
    private var position: EpubLocation? = null
    private var nextId = 1
    private val own = ArrayList<OwnOutlineEntry>()
    /** Pages inserted after a PDF page, in order. */
    private val inserted = ArrayList<Pair<Int, String>>()

    init {
        val library = StubCore().openLibrary("stub-document:$path", null)
        val info = library.createNotebook(title())
        ink = library.openNotebook(info.id)
        while (ink.pages().size < PAGES) ink.addPage(ink.pages().size, "blank")
        inkPages = ink.pages().map { it.id }
    }

    override fun kind(): DocKind = kind
    override fun title(): String = LibraryPaths.fileName(path).substringBeforeLast('.')
    override fun pageCount(): Int = if (kind == DocKind.Pdf) PAGES else 0
    override fun pageSize(page: Int): DocSize = DocumentNotebook.DEFAULT_SIZE
    override fun outline(): List<OutlineEntry> = emptyList()
    override fun pageText(page: Int): List<TextRun> = emptyList()
    override fun search(query: String, limit: Int): List<DocHit> = emptyList()

    override fun renderPage(page: Int, scale: Float): ByteArray {
        val size = pageSize(page)
        return BlankPng.encode(ceil(size.width * scale).roundToInt(), ceil(size.height * scale).roundToInt())
    }

    override fun renderTile(page: Int, scale: Float, rect: DocRect): ByteArray =
        BlankPng.encode(ceil(rect.width * scale).roundToInt(), ceil(rect.height * scale).roundToInt())

    override fun openInkPage(page: Int): InkPageHandle = ink.openPage(inkPages[page.coerceIn(0, PAGES - 1)])

    @Synchronized override fun margin(page: Int): Float = margins[page] ?: 0f

    @Synchronized override fun setMargin(page: Int, widthPt: Float) {
        margins[page] = widthPt.coerceAtLeast(0f)
    }

    @Synchronized override fun highlights(): List<Highlight> = highlights.toList()

    @Synchronized
    override fun addHighlight(page: Int?, rects: List<DocRect>, cfi: String?, quote: String, color: String, note: String): Highlight {
        val h = Highlight("h${nextId++}", page, rects, cfi, quote, color, note, System.currentTimeMillis())
        highlights += h
        return h
    }

    @Synchronized
    override fun addAnnotation(kind: String, page: Int?, rects: List<DocRect>, cfi: String?, quote: String, color: String, note: String): Highlight {
        val h = addHighlight(page, rects, cfi, quote, color, note).copy(kind = kind)
        highlights[highlights.lastIndex] = h
        return h
    }

    @Synchronized
    override fun updateHighlight(id: String, color: String, note: String) {
        val i = highlights.indexOfFirst { it.id == id }
        if (i >= 0) highlights[i] = highlights[i].copy(color = color, note = note)
    }

    @Synchronized override fun deleteHighlight(id: String) {
        highlights.removeAll { it.id == id }
    }

    override fun formFields(page: Int): List<FormField> = emptyList()

    @Synchronized override fun setFormValue(fieldId: String, value: String) {
        values[fieldId] = value
    }

    override fun exportPdf(destPath: String, flatten: Boolean) {
        throw UnsupportedOperationException("Export needs the native core")
    }

    override fun excerpt(page: Int, rect: DocRect, png: ByteArray, notePath: String): String = notePath

    @Synchronized override fun epubPosition(): EpubLocation? = position

    @Synchronized override fun setEpubPosition(location: EpubLocation) {
        position = location
    }

    override fun epubToc(): List<OutlineEntry> = emptyList()
    override fun epubResource(href: String): ByteArray = ByteArray(0)
    override fun save() = Unit

    @Synchronized override fun ownOutline(): List<OwnOutlineEntry> =
        own.sortedWith(compareBy<OwnOutlineEntry>({ it.page ?: 0 }, { it.createdMs }, { it.id }))

    @Synchronized override fun setOwnOutlineEntry(id: String?, title: String, level: Int, page: Int?, href: String?): String {
        val clean = title.trim()
        require(clean.isNotEmpty()) { "A heading needs a title" }
        val lv = level.coerceIn(1, 6)
        if (id != null) {
            val i = own.indexOfFirst { it.id == id }
            require(i >= 0) { "No heading $id" }
            own[i] = own[i].copy(title = clean, level = lv, page = page, href = href)
            return id
        }
        val entry = OwnOutlineEntry("o${nextId++}", clean, lv, page, href, System.currentTimeMillis())
        own += entry
        return entry.id
    }

    @Synchronized override fun removeOwnOutlineEntry(id: String) {
        own.removeAll { it.id == id }
    }

    @Synchronized override fun insertPageAfter(page: Int, paper: String): String {
        require(page in 0 until pageCount()) { "No page $page" }
        // A page of the companion notebook, as in the core.
        val id = runCatching { ink.addPage(ink.pages().size, paper).id }.getOrElse { "pi${nextId++}" }
        // After the pages already inserted there, as in the core.
        val at = inserted.indexOfLast { it.first <= page } + 1
        inserted.add(at, page to id)
        return id
    }

    @Synchronized override fun readingOrder(): List<ReadingPage> =
        (0 until pageCount()).flatMap { p -> listOf(ReadingPage(p, inkPages.getOrNull(p))) + inserted.filter { it.first == p }.map { ReadingPage(null, it.second) } }

    @Synchronized override fun deleteInsertedPage(inkPage: String) {
        inserted.removeAll { it.second == inkPage }
    }

    @Synchronized override fun openInsertedPage(inkPage: String): InkPageHandle {
        require(inserted.any { it.second == inkPage }) { "No inserted page $inkPage" }
        return ink.openPage(inkPage)
    }

    @Synchronized override fun setHighlightKind(id: String, kind: String) {
        val i = highlights.indexOfFirst { it.id == id }
        require(i >= 0) { "No highlight $id" }
        highlights[i] = highlights[i].copy(kind = kind)
    }

    private companion object {
        const val PAGES = 3
    }
}

/** A white grayscale PNG of any size, written without Android so the stub works on the JVM. */
object BlankPng {
    private val SIGNATURE = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)

    fun encode(width: Int, height: Int, gray: Int = 0xFF): ByteArray {
        val w = width.coerceIn(1, MAX_SIDE)
        val h = height.coerceIn(1, MAX_SIDE)
        val out = ByteArrayOutputStream()
        out.write(SIGNATURE)
        val header = ByteArrayOutputStream().also { b ->
            DataOutputStream(b).apply {
                writeInt(w)
                writeInt(h)
                writeByte(8) // bit depth
                writeByte(0) // grayscale
                writeByte(0)
                writeByte(0)
                writeByte(0)
            }
        }.toByteArray()
        chunk(out, "IHDR", header)
        val pixels = ByteArrayOutputStream()
        DeflaterOutputStream(pixels, Deflater(Deflater.BEST_SPEED)).use { z ->
            val row = ByteArray(w + 1) { if (it == 0) 0 else gray.toByte() }
            repeat(h) { z.write(row) }
        }
        chunk(out, "IDAT", pixels.toByteArray())
        chunk(out, "IEND", ByteArray(0))
        return out.toByteArray()
    }

    private fun chunk(out: ByteArrayOutputStream, type: String, data: ByteArray) {
        val d = DataOutputStream(out)
        d.writeInt(data.size)
        val typeBytes = type.toByteArray(Charsets.US_ASCII)
        d.write(typeBytes)
        d.write(data)
        val crc = CRC32().apply {
            update(typeBytes)
            update(data)
        }
        d.writeInt(crc.value.toInt())
    }

    private const val MAX_SIDE = 8192
}
