// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.inkstead.app.core.DocumentBridge
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StubDocumentsTest {
    private val library = StubCore().openLibrary("test", null)
    private val doc = StubDocuments().openDocument(library, "Papers/Chapter3.pdf")

    @Test
    fun opensAFakeThreePagePdf() {
        assertEquals(DocKind.Pdf, doc.kind())
        assertEquals("Chapter3", doc.title())
        assertEquals(3, doc.pageCount())
        assertTrue(doc.pageText(0).isEmpty())
        val png = doc.renderPage(0, 0.5f)
        assertArrayEquals(byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47), png.copyOf(4))
    }

    @Test
    fun keepsHighlightsAndMargins() {
        val h = doc.addHighlight(1, listOf(DocRect(0f, 0f, 10f, 10f)), null, "quote", HighlightColor.Green.hex, "")
        doc.updateHighlight(h.id, HighlightColor.Pink.hex, "a note")
        assertEquals("a note", doc.highlights().single().note)
        doc.deleteHighlight(h.id)
        assertTrue(doc.highlights().isEmpty())
        doc.setMargin(2, 200f)
        assertEquals(200f, doc.margin(2), 0f)
    }

    @Test
    fun notebookViewAddsTheMarginToThePage() {
        val nb = DocumentNotebook(doc)
        assertEquals(3, nb.pages().size)
        nb.setMargin(listOf(0), 0.5f)
        assertEquals(595f * 1.5f, nb.pages()[0].width, 0.01f)
        assertEquals(595f, nb.pages()[1].width, 0.01f)
        assertEquals(0, DocumentNotebook.pageOf(DocumentNotebook.pageId(0)))
        // Pages cannot be removed from a PDF.
        nb.deletePage(nb.pages()[0].id)
        assertEquals(3, nb.pages().size)
    }

    @Test
    fun inkOnAPdfPageIsKept() {
        val page = doc.openInkPage(0)
        val style = PenDefaults.defaultStyle(PenTool.Ballpoint)
        page.addStroke(style, listOf(InkPoint(10f, 10f, 0.5f, 1.2f, 0f, 0), InkPoint(40f, 40f, 0.5f, 1.2f, 0f, 16)))
        assertEquals(1, doc.openInkPage(0).strokes().size)
        assertEquals(0, doc.openInkPage(1).strokes().size)
    }

    @Test
    fun marginsAreCapped() {
        assertEquals(0f, Margins.widthFor(595f, 0f), 0f)
        assertEquals(59.5f, Margins.widthFor(595f, 0.01f), 0.01f)
        assertEquals(2000f, Margins.widthFor(3000f, 1f), 0f)
    }

    @Test
    fun bridgeUsesTheStubWithoutTheNativeCore() {
        assertFalse(DocumentBridge.load(coreIsNative = false).isNative)
        assertFalse(DocumentBridge.load("org.inkstead.app.core.DoesNotExist", coreIsNative = true).isNative)
    }
}
