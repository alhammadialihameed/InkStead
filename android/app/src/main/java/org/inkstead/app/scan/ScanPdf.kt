// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import java.io.ByteArrayOutputStream
import java.io.OutputStream
import kotlin.math.roundToInt

/**
 * Writes scanned pages as a PDF: one JPEG picture filling each page, with no text layer (the core's
 * OCR adds the text next to the file, DOC-13). Android's PdfDocument would store the pictures
 * uncompressed, many times larger, so the JPEG bytes go in as they are (DCTDecode).
 */
object ScanPdf {
    /** One page: JPEG bytes of [pixelWidth] by [pixelHeight], shown [widthPt] by [heightPt]. */
    class Page(val jpeg: ByteArray, val pixelWidth: Int, val pixelHeight: Int, val widthPt: Float, val heightPt: Float)

    /** A4 width in pt; the page is as tall as the scan's shape needs. */
    const val PAGE_WIDTH_PT = 595f

    /** The page size in pt for a scan of [pixelWidth] by [pixelHeight]: A4 wide, or as tall as A4 for a landscape page. */
    fun pageSize(pixelWidth: Int, pixelHeight: Int): Pair<Float, Float> {
        val ratio = pixelHeight.toFloat() / pixelWidth.coerceAtLeast(1)
        return if (ratio >= 1f) PAGE_WIDTH_PT to round1(PAGE_WIDTH_PT * ratio) else round1(PAGE_WIDTH_PT / ratio) to PAGE_WIDTH_PT
    }

    private fun round1(v: Float) = (v * 10).roundToInt() / 10f

    fun write(pages: List<Page>, title: String, out: OutputStream) = write(pages.size, title, out, pages::get)

    /** Request a JPEG only when its object can be written. Large scans never retain the whole stack. */
    internal fun write(count: Int, title: String, out: OutputStream, pageAt: (Int) -> Page) {
        require(count > 0) { "a PDF needs a page" }
        val w = CountingStream(out)
        val offsets = ArrayList<Long>()
        fun obj(body: () -> Unit) {
            offsets += w.count
            w.ascii("${offsets.size} 0 obj\n")
            body()
            w.ascii("\nendobj\n")
        }
        w.ascii("%PDF-1.4\n")
        // Binary marker so tools treat the file as binary.
        w.write(byteArrayOf('%'.code.toByte(), 0xE2.toByte(), 0xE3.toByte(), 0xCF.toByte(), 0xD3.toByte(), '\n'.code.toByte()))
        // 1: catalog, 2: pages, 3: info; then three objects per page: page, contents, image.
        val pageIds = (0 until count).map { 4 + it * 3 }
        obj { w.ascii("<< /Type /Catalog /Pages 2 0 R >>") }
        obj { w.ascii("<< /Type /Pages /Kids [${pageIds.joinToString(" ") { "$it 0 R" }}] /Count $count >>") }
        obj { w.ascii("<< /Title ${text(title)} /Producer (Inkstead) >>") }
        repeat(count) { i ->
            val p = pageAt(i)
            val pageId = pageIds[i]
            val pw = num(p.widthPt)
            val ph = num(p.heightPt)
            obj {
                w.ascii("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $pw $ph] /Resources << /XObject << /Im0 ${pageId + 2} 0 R >> >> /Contents ${pageId + 1} 0 R >>")
            }
            val content = "q $pw 0 0 $ph 0 0 cm /Im0 Do Q".toByteArray(Charsets.US_ASCII)
            obj {
                w.ascii("<< /Length ${content.size} >>\nstream\n")
                w.write(content)
                w.ascii("\nendstream")
            }
            obj {
                w.ascii("<< /Type /XObject /Subtype /Image /Width ${p.pixelWidth} /Height ${p.pixelHeight} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${p.jpeg.size} >>\nstream\n")
                w.write(p.jpeg)
                w.ascii("\nendstream")
            }
        }
        val xref = w.count
        w.ascii("xref\n0 ${offsets.size + 1}\n0000000000 65535 f \n")
        offsets.forEach { w.ascii(String.format(java.util.Locale.ROOT, "%010d 00000 n \n", it)) }
        w.ascii("trailer\n<< /Size ${offsets.size + 1} /Root 1 0 R /Info 3 0 R >>\nstartxref\n$xref\n%%EOF\n")
        w.flush()
    }

    fun bytes(pages: List<Page>, title: String): ByteArray = ByteArrayOutputStream().also { write(pages, title, it) }.toByteArray()

    private fun num(v: Float): String = if (v == v.roundToInt().toFloat()) v.roundToInt().toString() else String.format(java.util.Locale.ROOT, "%.1f", v)

    /** A PDF text string: plain ASCII as a literal, anything else as UTF-16 in hex. */
    internal fun text(s: String): String =
        if (s.all { it.code in 32..126 }) {
            "(" + s.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)") + ")"
        } else {
            "<FEFF" + s.map { String.format(java.util.Locale.ROOT, "%04X", it.code) }.joinToString("") + ">"
        }

    private class CountingStream(private val out: OutputStream) : OutputStream() {
        var count = 0L
            private set

        override fun write(b: Int) {
            out.write(b)
            count++
        }

        override fun write(b: ByteArray, off: Int, len: Int) {
            out.write(b, off, len)
            count += len
        }

        fun ascii(s: String) = write(s.toByteArray(Charsets.ISO_8859_1))

        override fun flush() = out.flush()
    }
}
