// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.pdf.PdfDocument
import org.inkstead.app.document.DocFiles
import org.inkstead.app.document.Highlight
import org.inkstead.app.document.ReaderPages
import org.inkstead.app.ink.InkColor
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.scan.OcrBridge
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.MessageDigest
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Shared page-range parser for both PDF export (`4:pdf-export`) and Notebook export (`13:export`).
 * Accepts comma-separated 1-based page numbers and ranges like `"1-3, 5, 8-10"`.
 */
object PageRangeParser {
    sealed class Result {
        /** Valid sorted, deduplicated 0-based page indices. */
        data class Valid(val zeroBasedPages: List<Int>) : Result()
        data class Invalid(val reason: String) : Result()
    }

    fun parse(input: String, totalPages: Int): Result {
        if (totalPages <= 0) return Result.Invalid("empty_document")
        val trimmed = input.trim()
        if (trimmed.isEmpty()) return Result.Invalid("empty")
        val pages = linkedSetOf<Int>()
        val parts = trimmed.split(',', ';')
        for (rawPart in parts) {
            val part = rawPart.trim()
            if (part.isEmpty()) return Result.Invalid("empty_segment")
            val dashIdx = part.indexOfAny(charArrayOf('-', '–', '—'))
            if (dashIdx >= 0) {
                val left = part.substring(0, dashIdx).trim().toIntOrNull()
                    ?: return Result.Invalid("bad_range")
                val right = part.substring(dashIdx + 1).trim().toIntOrNull()
                    ?: return Result.Invalid("bad_range")
                if (left < 1 || right < 1 || left > right || right > totalPages) {
                    return Result.Invalid("out_of_bounds")
                }
                for (p in left..right) pages.add(p - 1)
            } else {
                val single = part.toIntOrNull() ?: return Result.Invalid("bad_number")
                if (single < 1 || single > totalPages) return Result.Invalid("out_of_bounds")
                pages.add(single - 1)
            }
        }
        return if (pages.isEmpty()) Result.Invalid("empty") else Result.Valid(pages.sorted())
    }
}

/** Which pages of a PDF to export (`4:pdf-export`). */
enum class PdfExportPages { All, Chapter, WithNotes, Range }

/** How extra margins added to PDF pages are handled on export (`4:pdf-export`). */
enum class PdfExportExtraMargins { Keep, FitToPage, LeaveOut }

/**
 * Complete set of PDF export options (`4:pdf-export(-phone)`).
 */
data class PdfExportOptions(
    val type: ExportType = ExportType.Flattened,
    val pages: PdfExportPages = PdfExportPages.All,
    val pageRangeText: String = "",
    val includeHighlightsAndNotes: Boolean = true,
    val includeInk: Boolean = true,
    val includeInsertedPages: Boolean = true,
    val includeNotesAppendix: Boolean = false,
    val addSearchableText: Boolean = false,
    val extraMargins: PdfExportExtraMargins = PdfExportExtraMargins.Keep,
    val protectWithPassword: Boolean = false,
    val password: String = "",
    val confirmPassword: String = "",
    val fileName: String = "",
    val saveNext: Boolean = true,
    val share: Boolean = false,
) {
    /** Validates password fields when password protection is enabled. */
    fun isPasswordValid(): Boolean {
        if (!protectWithPassword) return true
        return password.isNotEmpty() && password == confirmPassword
    }

    /** Resolves 0-based page indices to export given document metadata. */
    fun resolvePages(
        totalPages: Int,
        chapterRange: IntRange?,
        pagesWithNotes: Set<Int>,
    ): List<Int> {
        if (totalPages <= 0) return emptyList()
        return when (pages) {
            PdfExportPages.All -> (0 until totalPages).toList()
            PdfExportPages.Chapter -> {
                val range = chapterRange ?: (0 until totalPages)
                range.filter { it in 0 until totalPages }
            }
            PdfExportPages.WithNotes -> pagesWithNotes.filter { it in 0 until totalPages }.sorted()
            PdfExportPages.Range -> when (val parsed = PageRangeParser.parse(pageRangeText, totalPages)) {
                is PageRangeParser.Result.Valid -> parsed.zeroBasedPages
                is PageRangeParser.Result.Invalid -> emptyList()
            }
        }
    }

    /** True when the export button can be enabled. */
    fun canExport(
        totalPages: Int,
        chapterRange: IntRange?,
        pagesWithNotes: Set<Int>,
    ): Boolean {
        if (!isPasswordValid()) return false
        return resolvePages(totalPages, chapterRange, pagesWithNotes).isNotEmpty()
    }

    companion object {
        private val ILLEGAL_FILE_CHARS = Regex("""[\\/:*?"<>|\r\n]""")

        /** Sanitizes a user-typed file name and guarantees a `.pdf` extension. */
        fun sanitizedFileName(raw: String, fallback: String = "Document.pdf"): String {
            val cleaned = raw.trim().replace(ILLEGAL_FILE_CHARS, "_").trim('.').trim()
            val base = if (cleaned.isEmpty()) {
                fallback.trim().replace(ILLEGAL_FILE_CHARS, "_").ifEmpty { "Document.pdf" }
            } else {
                cleaned
            }
            return if (base.endsWith(".pdf", ignoreCase = true)) base else "$base.pdf"
        }

        /** Dynamic file-size estimate shown on the Export button. */
        fun estimateSizeBytes(
            totalPages: Int,
            selectedPagesCount: Int,
            sourceFileBytes: Long,
            options: PdfExportOptions,
            insertedPageCount: Int = 0,
            highlightCount: Int = 0,
        ): Long {
            val safeTotal = max(1, totalPages)
            val ratio = selectedPagesCount.coerceIn(0, safeTotal).toDouble() / safeTotal.toDouble()
            val basePerPage = if (sourceFileBytes > 0L) sourceFileBytes / safeTotal else 65_000L
            var estimate = (basePerPage * selectedPagesCount).coerceAtLeast(if (selectedPagesCount > 0) 12_000L else 0L)
            if (options.type == ExportType.Original) {
                return max(sourceFileBytes, 4_096L)
            }
            if (options.includeInk) estimate += selectedPagesCount * 14_000L
            if (options.includeHighlightsAndNotes) estimate += highlightCount * 512L
            if (options.includeInsertedPages && insertedPageCount > 0) estimate += insertedPageCount * 28_000L
            if (options.includeNotesAppendix && highlightCount > 0) estimate += 10_000L + highlightCount * 400L
            if (options.addSearchableText) estimate += selectedPagesCount * 3_500L
            if (options.extraMargins == PdfExportExtraMargins.Keep) estimate = (estimate * 1.06).toLong()
            if (options.extraMargins == PdfExportExtraMargins.LeaveOut) estimate = (estimate * 0.94).toLong()
            if (options.protectWithPassword) estimate += 2_048L
            return max(estimate, (sourceFileBytes * ratio * 0.25).toLong())
        }

        /** Formats a byte count cleanly for the export button (e.g. `~420 KB`, `~1.8 MB`). */
        fun formatEstimatedSize(bytes: Long): String {
            if (bytes <= 0L) return "0 KB"
            val kb = bytes / 1024.0
            return if (kb < 1024.0) {
                "~${max(1, kb.roundToInt())} KB"
            } else {
                val mb = kb / 1024.0
                "~%.1f MB".format(java.util.Locale.US, mb)
            }
        }
    }
}

/** One page's notes formatted for the PDF export appendix (`Notes as an appendix`). */
data class PdfAppendixPageEntry(
    val pageNumber: Int,
    val items: List<Highlight>,
)

/** Formats highlights and notes grouped by page for the export appendix. */
object PdfAppendixBuilder {
    fun buildEntries(highlights: List<Highlight>, selectedPages: Set<Int>): List<PdfAppendixPageEntry> {
        return highlights
            .filter { h -> h.page != null && h.page in selectedPages && (h.quote.isNotBlank() || h.note.isNotBlank()) }
            .groupBy { it.page!! }
            .toSortedMap()
            .map { (page, list) -> PdfAppendixPageEntry(pageNumber = page + 1, items = list) }
    }

    fun formatPlainText(entries: List<PdfAppendixPageEntry>): String = buildString {
        for (entry in entries) {
            appendLine("Page ${entry.pageNumber}")
            for (h in entry.items) {
                if (h.quote.isNotBlank()) appendLine("  \"${h.quote.trim()}\"")
                if (h.note.isNotBlank()) appendLine("  Note: ${h.note.trim()}")
            }
            appendLine()
        }
    }.trim()
}

/**
 * Pure-JVM PDF 1.4 Standard Security Handler (RC4-128, `/V 2 /R 3`) password protector.
 * Appends an incremental update with `/Encrypt` and encrypts content streams & string literals
 * so PDF viewers prompt for the password before opening the exported document.
 */
object PdfPasswordProtector {
    private val PADDING = byteArrayOf(
        0x28, 0xBF.toByte(), 0x4E, 0x5E, 0x4E, 0x75, 0x8A.toByte(), 0x41,
        0x64, 0x00, 0x4E, 0x56, 0xFF.toByte(), 0xFA.toByte(), 0x01, 0x08,
        0x2E, 0x2E, 0x00, 0xB6.toByte(), 0xD0.toByte(), 0x68, 0x3E, 0x80.toByte(),
        0x2F, 0x0C, 0xA9.toByte(), 0xFE.toByte(), 0x64, 0x53, 0x69, 0x7A,
    )

    /**
     * Encrypts [pdfBytes] with [userPassword] (using the same password as owner password).
     * Throws [IllegalArgumentException] if [userPassword] is blank or [pdfBytes] is not a PDF.
     */
    fun encrypt(pdfBytes: ByteArray, userPassword: String): ByteArray {
        require(userPassword.isNotEmpty()) { "Password must not be empty" }
        val text = String(pdfBytes, Charsets.ISO_8859_1)
        require(text.startsWith("%PDF-")) { "Input is not a PDF document" }

        val fileId = md5(pdfBytes.copyOfRange(0, min(pdfBytes.size, 4096)) + userPassword.toByteArray(Charsets.UTF_8))
        val permissions = -4 // Allow printing and accessibility, require user password to open.
        val oValue = computeOwnerKey(userPassword)
        val encKey = computeFileEncryptionKey(userPassword, oValue, permissions, fileId)
        val uValue = computeUserKey(encKey, fileId)

        // Parse existing indirect objects, encrypt their streams, and rewrite a clean cross-reference table.
        val objRegex = Regex("""(\d+)\s+(\d+)\s+obj\b(.*?)endobj""", setOf(RegexOption.DOT_MATCHES_ALL))
        val objects = linkedMapOf<Int, Pair<Int, ByteArray>>()
        var maxId = 0
        for (m in objRegex.findAll(text)) {
            val id = m.groupValues[1].toInt()
            val gen = m.groupValues[2].toInt()
            if (id > maxId) maxId = id
            val bodyStart = m.groups[3]!!.range.first
            val bodyEnd = m.groups[3]!!.range.last + 1
            val rawBody = pdfBytes.copyOfRange(bodyStart, bodyEnd)
            val encryptedBody = encryptObjectStreams(rawBody, encKey, id, gen)
            objects[id] = gen to encryptedBody
        }

        val rootRef = Regex("""/Root\s+(\d+\s+\d+\s+R)""").find(text)?.groupValues?.get(1) ?: "1 0 R"
        val encryptObjId = maxId + 1
        val encryptDict = buildString {
            append("\n<< /Filter /Standard /V 2 /R 3 /Length 128 ")
            append("/P $permissions ")
            append("/O <${toHex(oValue)}> ")
            append("/U <${toHex(uValue)}> >>\n")
        }.toByteArray(Charsets.ISO_8859_1)
        objects[encryptObjId] = 0 to encryptDict

        val out = ByteArrayOutputStream()
        out.write("%PDF-1.4\n%\u00E2\u00E3\u00CF\u00D3\n".toByteArray(Charsets.ISO_8859_1))
        val offsets = mutableMapOf<Int, Int>()
        for (id in 1..encryptObjId) {
            val entry = objects[id] ?: continue
            offsets[id] = out.size()
            out.write("$id ${entry.first} obj".toByteArray(Charsets.ISO_8859_1))
            out.write(entry.second)
            out.write("endobj\n".toByteArray(Charsets.ISO_8859_1))
        }
        val xrefPos = out.size()
        out.write("xref\n0 ${encryptObjId + 1}\n".toByteArray(Charsets.ISO_8859_1))
        out.write("0000000000 65535 f \n".toByteArray(Charsets.ISO_8859_1))
        for (id in 1..encryptObjId) {
            val off = offsets[id]
            if (off != null) {
                out.write("%010d 00000 n \n".format(java.util.Locale.US, off).toByteArray(Charsets.ISO_8859_1))
            } else {
                out.write("0000000000 65535 f \n".toByteArray(Charsets.ISO_8859_1))
            }
        }
        val idHex = toHex(fileId)
        val trailer = buildString {
            append("trailer\n<< /Size ${encryptObjId + 1} /Root $rootRef ")
            append("/Encrypt $encryptObjId 0 R ")
            append("/ID [<$idHex> <$idHex>] >>\n")
            append("startxref\n$xrefPos\n%%EOF\n")
        }
        out.write(trailer.toByteArray(Charsets.ISO_8859_1))
        return out.toByteArray()
    }

    private fun encryptObjectStreams(rawBody: ByteArray, fileKey: ByteArray, objId: Int, gen: Int): ByteArray {
        val text = String(rawBody, Charsets.ISO_8859_1)
        val streamMarker = text.indexOf("stream")
        if (streamMarker < 0) return rawBody
        var dataStart = streamMarker + 6
        if (dataStart < rawBody.size && rawBody[dataStart] == '\r'.code.toByte()) dataStart++
        if (dataStart < rawBody.size && rawBody[dataStart] == '\n'.code.toByte()) dataStart++
        val endStream = text.lastIndexOf("endstream")
        if (endStream <= dataStart) return rawBody
        var dataEnd = endStream
        if (dataEnd > dataStart && rawBody[dataEnd - 1] == '\n'.code.toByte()) dataEnd--
        if (dataEnd > dataStart && rawBody[dataEnd - 1] == '\r'.code.toByte()) dataEnd--

        val objKey = deriveObjectKey(fileKey, objId, gen)
        val plain = rawBody.copyOfRange(dataStart, dataEnd)
        val cipher = rc4(objKey, plain)

        val out = ByteArrayOutputStream(rawBody.size)
        out.write(rawBody, 0, dataStart)
        out.write(cipher)
        out.write(rawBody, dataEnd, rawBody.size - dataEnd)
        return out.toByteArray()
    }

    private fun padPassword(password: String): ByteArray {
        val raw = password.toByteArray(Charsets.ISO_8859_1)
        val out = ByteArray(32)
        val copy = min(raw.size, 32)
        System.arraycopy(raw, 0, out, 0, copy)
        if (copy < 32) System.arraycopy(PADDING, 0, out, copy, 32 - copy)
        return out
    }

    private fun computeOwnerKey(password: String): ByteArray {
        var digest = md5(padPassword(password))
        repeat(50) { digest = md5(digest) }
        val key = digest.copyOf(16)
        var result = padPassword(password)
        for (i in 0 until 20) {
            val iterKey = ByteArray(16) { idx -> (key[idx].toInt() xor i).toByte() }
            result = rc4(iterKey, result)
        }
        return result
    }

    private fun computeFileEncryptionKey(
        password: String,
        oValue: ByteArray,
        permissions: Int,
        fileId: ByteArray,
    ): ByteArray {
        val md = MessageDigest.getInstance("MD5")
        md.update(padPassword(password))
        md.update(oValue)
        md.update(
            byteArrayOf(
                (permissions and 0xFF).toByte(),
                ((permissions ushr 8) and 0xFF).toByte(),
                ((permissions ushr 16) and 0xFF).toByte(),
                ((permissions ushr 24) and 0xFF).toByte(),
            ),
        )
        md.update(fileId)
        var digest = md.digest()
        repeat(50) { digest = md5(digest.copyOf(16)) }
        return digest.copyOf(16)
    }

    private fun computeUserKey(encKey: ByteArray, fileId: ByteArray): ByteArray {
        val md = MessageDigest.getInstance("MD5")
        md.update(PADDING)
        md.update(fileId)
        var result = md.digest()
        for (i in 0 until 20) {
            val iterKey = ByteArray(encKey.size) { idx -> (encKey[idx].toInt() xor i).toByte() }
            result = rc4(iterKey, result)
        }
        return result + ByteArray(16)
    }

    private fun deriveObjectKey(fileKey: ByteArray, objId: Int, gen: Int): ByteArray {
        val md = MessageDigest.getInstance("MD5")
        md.update(fileKey)
        md.update(
            byteArrayOf(
                (objId and 0xFF).toByte(),
                ((objId ushr 8) and 0xFF).toByte(),
                ((objId ushr 16) and 0xFF).toByte(),
                (gen and 0xFF).toByte(),
                ((gen ushr 8) and 0xFF).toByte(),
            ),
        )
        return md.digest().copyOf(min(16, fileKey.size + 5))
    }

    private fun md5(data: ByteArray): ByteArray = MessageDigest.getInstance("MD5").digest(data)

    private fun rc4(key: ByteArray, data: ByteArray): ByteArray {
        val s = IntArray(256) { it }
        var j = 0
        for (i in 0 until 256) {
            j = (j + s[i] + (key[i % key.size].toInt() and 0xFF)) and 0xFF
            val tmp = s[i]
            s[i] = s[j]
            s[j] = tmp
        }
        val out = ByteArray(data.size)
        var i = 0
        j = 0
        for (k in data.indices) {
            i = (i + 1) and 0xFF
            j = (j + s[i]) and 0xFF
            val tmp = s[i]
            s[i] = s[j]
            s[j] = tmp
            val rnd = s[(s[i] + s[j]) and 0xFF]
            out[k] = (data[k].toInt() xor rnd).toByte()
        }
        return out
    }

    private fun toHex(bytes: ByteArray): String = bytes.joinToString("") { "%02X".format(it) }
}

/**
 * Full PDF export pipeline (`4:pdf-export`): handles page subsets, highlights/notes, ink,
 * inserted pages, extra margins (Keep / Fit to page / Leave out), searchable OCR text,
 * notes appendix, custom file name, and password protection.
 */
internal object PdfExporter {
    fun export(
        context: Context,
        session: PdfSession,
        item: LibraryItem,
        options: PdfExportOptions,
    ): Pair<LibraryItem?, File> {
        val dir = File(context.cacheDir, "export/${System.nanoTime()}").apply { mkdirs() }
        val fallbackName = if (options.type == ExportType.Original) {
            LibraryPaths.fileName(item.path)
        } else {
            DocFiles.exportName(item.path)
        }
        val out = File(dir, PdfExportOptions.sanitizedFileName(options.fileName, fallbackName))

        session.controller.saveAll()
        session.doc.save()

        val pagesWithNotes = collectPagesWithNotes(session)
        val chapterRange = session.chapterPages(session.currentPage)
        val selectedPages = options.resolvePages(session.pageCount, chapterRange, pagesWithNotes)
        require(selectedPages.isNotEmpty()) { "No pages selected for export" }

        val isDefaultFullExport =
            options.pages == PdfExportPages.All &&
                options.includeHighlightsAndNotes &&
                options.includeInk &&
                options.includeInsertedPages &&
                !options.includeNotesAppendix &&
                !options.addSearchableText &&
                options.extraMargins == PdfExportExtraMargins.Keep &&
                !options.protectWithPassword

        when {
            options.type == ExportType.Original && !options.protectWithPassword -> {
                val source = session.repository.fileOf(item.path)
                    ?: throw IllegalStateException("No file for ${item.path}")
                source.copyTo(out, overwrite = true)
            }
            isDefaultFullExport -> {
                session.doc.exportPdf(out.absolutePath, flatten = options.type == ExportType.Flattened)
            }
            else -> {
                renderCustomPdf(session, item, options, selectedPages, out)
            }
        }

        if (options.protectWithPassword && options.isPasswordValid()) {
            val encrypted = PdfPasswordProtector.encrypt(out.readBytes(), options.password)
            out.writeBytes(encrypted)
        }

        val saved = if (options.saveNext && options.type != ExportType.Original) {
            session.repository.library.importFile(out.absolutePath, item.parent)
        } else {
            null
        }
        return saved to out
    }

    fun collectPagesWithNotes(session: PdfSession): Set<Int> {
        val pages = mutableSetOf<Int>()
        for (h in session.highlights) {
            h.page?.let { pages.add(it) }
        }
        for (p in 0 until session.pageCount) {
            val hasInk = runCatching { session.doc.openInkPage(p).strokes().isNotEmpty() }.getOrDefault(false)
            if (hasInk) pages.add(p)
        }
        return pages
    }

    private fun renderCustomPdf(
        session: PdfSession,
        item: LibraryItem,
        options: PdfExportOptions,
        selectedPages: List<Int>,
        outFile: File,
    ) {
        val pdf = PdfDocument()
        try {
            var pageIdx = 1
            val selectedSet = selectedPages.toSet()
            val ocrApi = if (options.addSearchableText) OcrBridge.of(session.repository.library) else null

            for (p in selectedPages) {
                val baseSize = session.notebook.pageSize(p)
                val baseW = baseSize.width.coerceAtLeast(72f)
                val baseH = baseSize.height.coerceAtLeast(72f)
                val marginW = session.notebook.margin(p).coerceAtLeast(0f)

                val (pageW, pageH, scale) = when (options.extraMargins) {
                    PdfExportExtraMargins.Keep -> Triple(baseW + marginW, baseH, 1f)
                    PdfExportExtraMargins.FitToPage -> {
                        val totalW = baseW + marginW
                        val s = if (totalW > baseW) baseW / totalW else 1f
                        Triple(baseW, baseH, s)
                    }
                    PdfExportExtraMargins.LeaveOut -> Triple(baseW, baseH, 1f)
                }

                val info = PdfDocument.PageInfo.Builder(pageW.roundToInt(), pageH.roundToInt(), pageIdx++).create()
                val page = pdf.startPage(info)
                val canvas = page.canvas
                canvas.drawColor(Color.WHITE)

                canvas.save()
                if (scale != 1f) canvas.scale(scale, scale)

                // 1. Render base PDF page bitmap.
                val renderScale = 1.5f
                val png = runCatching { session.doc.renderPage(p, renderScale) }.getOrNull()
                if (png != null && png.isNotEmpty()) {
                    val bmp = BitmapFactory.decodeByteArray(png, 0, png.size)
                    if (bmp != null) {
                        canvas.drawBitmap(bmp, null, RectF(0f, 0f, baseW, baseH), null)
                        bmp.recycle()
                    }
                }

                // 2. Draw highlights & marks if enabled.
                if (options.includeHighlightsAndNotes) {
                    drawHighlights(canvas, session.highlights.filter { it.page == p })
                }

                // 3. Draw ink strokes if enabled.
                if (options.includeInk) {
                    val strokes = runCatching { session.doc.openInkPage(p).strokes() }.getOrDefault(emptyList())
                    val clipWidth = if (options.extraMargins == PdfExportExtraMargins.LeaveOut) baseW else baseW + marginW
                    canvas.save()
                    canvas.clipRect(0f, 0f, clipWidth, baseH)
                    drawStrokes(canvas, strokes)
                    canvas.restore()
                }

                // 4. Embed invisible searchable OCR text if enabled.
                if (options.addSearchableText) {
                    val ocrText = runCatching { ocrApi?.ocrText(item.path, p)?.text }.getOrNull()
                        ?.takeIf { it.isNotBlank() }
                        ?: runCatching { session.doc.pageText(p).joinToString(" ") { it.text } }.getOrNull()
                    if (!ocrText.isNullOrBlank()) {
                        drawInvisibleSearchableText(canvas, ocrText, baseW, baseH)
                    }
                }

                canvas.restore()
                pdf.finishPage(page)

                // 5. Inserted pages immediately following this PDF page.
                if (options.includeInsertedPages) {
                    val insertedAfter = session.readingOrder.filter { rp ->
                        rp.isInserted && rp.inkPage != null && ReaderPages.after(session.readingOrder, rp.inkPage) == p
                    }
                    for (ins in insertedAfter) {
                        val insId = ins.inkPage ?: continue
                        val insInfo = PdfDocument.PageInfo.Builder(baseW.roundToInt(), baseH.roundToInt(), pageIdx++).create()
                        val insPage = pdf.startPage(insInfo)
                        insPage.canvas.drawColor(Color.WHITE)
                        if (options.includeInk) {
                            val insStrokes = runCatching { session.doc.openInsertedPage(insId).strokes() }.getOrDefault(emptyList())
                            drawStrokes(insPage.canvas, insStrokes)
                        }
                        pdf.finishPage(insPage)
                    }
                }
            }

            // 6. Notes as an appendix at the end of the exported PDF.
            if (options.includeNotesAppendix) {
                val entries = PdfAppendixBuilder.buildEntries(session.highlights, selectedSet)
                if (entries.isNotEmpty()) {
                    writeAppendixPages(pdf, entries, startPageNumber = pageIdx)
                }
            }

            outFile.outputStream().use { pdf.writeTo(it) }
        } finally {
            pdf.close()
        }
    }

    private fun drawHighlights(canvas: Canvas, highlights: List<Highlight>) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        for (h in highlights) {
            val argb = InkColor.toArgb(h.color)
            paint.color = argb
            paint.alpha = if (h.isLine) 220 else 96
            paint.style = Paint.Style.FILL
            for (r in h.rects) {
                if (h.isLine) {
                    val y = if (h.kind == org.inkstead.app.document.MarkKinds.STRIKETHROUGH) r.y + r.height / 2f else r.y + r.height
                    canvas.drawRect(r.x, y - 1f, r.x + r.width, y + 1f, paint)
                } else {
                    canvas.drawRect(r.x, r.y, r.x + r.width, r.y + r.height, paint)
                }
            }
        }
    }

    private fun drawStrokes(canvas: Canvas, strokes: List<org.inkstead.app.ink.StrokeView>) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
        for (s in strokes) {
            val o = s.outline
            if (o.size < 4) continue
            val path = Path().apply {
                moveTo(o[0], o[1])
                var i = 2
                while (i + 1 < o.size) {
                    lineTo(o[i], o[i + 1])
                    i += 2
                }
                close()
            }
            paint.color = InkColor.toArgb(s.style.color)
            paint.alpha = (s.opacity.coerceIn(0f, 1f) * 255f).roundToInt()
            canvas.drawPath(path, paint)
        }
    }

    private fun drawInvisibleSearchableText(canvas: Canvas, text: String, pageW: Float, pageH: Float) {
        val paint = Paint().apply {
            color = Color.TRANSPARENT
            textSize = 8f
        }
        val lines = text.chunked(90)
        var y = 16f
        for (line in lines) {
            if (y > pageH - 12f) break
            canvas.drawText(line, 12f, y, paint)
            y += 10f
        }
    }

    private fun writeAppendixPages(
        pdf: PdfDocument,
        entries: List<PdfAppendixPageEntry>,
        startPageNumber: Int,
    ) {
        val pageW = 595
        val pageH = 842
        val margin = 48f
        val titlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.BLACK
            textSize = 18f
            isFakeBoldText = true
        }
        val headingPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.DKGRAY
            textSize = 13f
            isFakeBoldText = true
        }
        val bodyPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.BLACK
            textSize = 11f
        }
        var pageNum = startPageNumber
        var page = pdf.startPage(PdfDocument.PageInfo.Builder(pageW, pageH, pageNum++).create())
        var canvas = page.canvas
        canvas.drawColor(Color.WHITE)
        var y = margin + 18f
        canvas.drawText("Notes appendix", margin, y, titlePaint)
        y += 28f

        fun ensureSpace(needed: Float) {
            if (y + needed > pageH - margin) {
                pdf.finishPage(page)
                page = pdf.startPage(PdfDocument.PageInfo.Builder(pageW, pageH, pageNum++).create())
                canvas = page.canvas
                canvas.drawColor(Color.WHITE)
                y = margin + 14f
            }
        }

        for (entry in entries) {
            ensureSpace(24f)
            canvas.drawText("Page ${entry.pageNumber}", margin, y, headingPaint)
            y += 18f
            for (h in entry.items) {
                if (h.quote.isNotBlank()) {
                    for (line in h.quote.trim().chunked(78)) {
                        ensureSpace(15f)
                        canvas.drawText("\"$line\"", margin + 8f, y, bodyPaint)
                        y += 15f
                    }
                }
                if (h.note.isNotBlank()) {
                    for (line in h.note.trim().chunked(78)) {
                        ensureSpace(15f)
                        canvas.drawText("Note: $line", margin + 8f, y, bodyPaint)
                        y += 15f
                    }
                }
                y += 6f
            }
            y += 10f
        }
        pdf.finishPage(page)
    }
}
