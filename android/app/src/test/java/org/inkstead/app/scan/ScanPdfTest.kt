// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Flow 10: the PDF a scan saves as, with the JPEG of each page as it is. */
class ScanPdfTest {
    private val jpeg = byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 1, 2, 3, 0xFF.toByte(), 0xD9.toByte())

    @Test
    fun pagesAreA4WideOrA4TallForLandscape() {
        assertEquals(595f to 842.1f, ScanPdf.pageSize(1700, 2406))
        assertEquals(842.1f to 595f, ScanPdf.pageSize(2406, 1700))
        assertEquals(595f to 595f, ScanPdf.pageSize(1000, 1000))
    }

    @Test
    fun theXrefPointsAtEveryObject() {
        val bytes = ScanPdf.bytes(
            listOf(
                ScanPdf.Page(jpeg, 1700, 2406, 595f, 842f),
                ScanPdf.Page(jpeg, 2406, 1700, 841.8f, 595f),
            ),
            "Lab 4 worksheet",
        )
        val text = String(bytes, Charsets.ISO_8859_1)
        assertTrue(text.startsWith("%PDF-1.4\n"))
        assertTrue(text.endsWith("%%EOF\n"))
        assertTrue("/Count 2" in text)
        assertTrue("/MediaBox [0 0 841.8 595]" in text)
        assertTrue("/Filter /DCTDecode /Length 7" in text)
        assertTrue("/Title (Lab 4 worksheet)" in text)
        // The JPEG goes in byte for byte.
        assertTrue(String(jpeg, Charsets.ISO_8859_1) in text)

        val startxref = text.substringAfterLast("startxref\n").substringBefore('\n').toInt()
        assertTrue(text.substring(startxref).startsWith("xref\n0 10\n"))
        val entries = text.substring(startxref).lines().drop(3).take(9)
        entries.forEachIndexed { i, line ->
            val offset = line.substring(0, 10).toInt()
            assertTrue("object ${i + 1} at $offset", text.substring(offset).startsWith("${i + 1} 0 obj\n"))
        }
    }

    @Test
    fun titlesOutsideAsciiAreWrittenAsUtf16() {
        assertEquals("(a \\(b\\) \\\\)", ScanPdf.text("a (b) \\"))
        assertEquals("<FEFF06450031>", ScanPdf.text("م1"))
    }
}
