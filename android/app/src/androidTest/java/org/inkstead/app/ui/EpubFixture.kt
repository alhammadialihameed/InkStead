// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import java.io.File
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/** A one-chapter EPUB 3 named [title] whose text is only [word], over and over, so a press anywhere lands on it. */
internal fun epubOfOneWord(file: File, title: String, word: String) {
    ZipOutputStream(file.outputStream()).use { zip ->
        // The type comes first and is stored, not compressed.
        val mime = "application/epub+zip".toByteArray()
        zip.putNextEntry(
            ZipEntry("mimetype").apply {
                method = ZipEntry.STORED
                size = mime.size.toLong()
                compressedSize = mime.size.toLong()
                crc = CRC32().apply { update(mime) }.value
            },
        )
        zip.write(mime)
        zip.closeEntry()
        fun add(name: String, text: String) {
            zip.putNextEntry(ZipEntry(name))
            zip.write(("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" + text).toByteArray())
            zip.closeEntry()
        }
        val xhtml = "html xmlns=\"http://www.w3.org/1999/xhtml\" xmlns:epub=\"http://www.idpf.org/2007/ops\""
        add(
            "META-INF/container.xml",
            "<container version=\"1.0\" xmlns=\"urn:oasis:names:tc:opendocument:xmlns:container\"><rootfiles>" +
                "<rootfile full-path=\"OEBPS/content.opf\" media-type=\"application/oebps-package+xml\"/></rootfiles></container>",
        )
        add(
            "OEBPS/content.opf",
            "<package xmlns=\"http://www.idpf.org/2007/opf\" version=\"3.0\" unique-identifier=\"id\">" +
                "<metadata xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:identifier id=\"id\">inkstead-test-$title</dc:identifier>" +
                "<dc:title>$title</dc:title><dc:language>en</dc:language>" +
                "<meta property=\"dcterms:modified\">2026-11-30T00:00:00Z</meta></metadata>" +
                "<manifest><item id=\"nav\" href=\"nav.xhtml\" media-type=\"application/xhtml+xml\" properties=\"nav\"/>" +
                "<item id=\"c1\" href=\"c1.xhtml\" media-type=\"application/xhtml+xml\"/></manifest>" +
                "<spine><itemref idref=\"c1\"/></spine></package>",
        )
        add(
            "OEBPS/nav.xhtml",
            "<$xhtml><head><title>$title</title></head><body><nav epub:type=\"toc\"><ol><li><a href=\"c1.xhtml\">$title</a></li></ol></nav></body></html>",
        )
        val paragraph = "<p>" + List(60) { word }.joinToString(" ") + "</p>"
        add("OEBPS/c1.xhtml", "<$xhtml><head><title>$title</title></head><body>" + paragraph.repeat(8) + "</body></html>")
    }
}
