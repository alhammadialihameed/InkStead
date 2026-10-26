// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DocFilesTest {
    @Test
    fun recognisesDocuments() {
        assertEquals(DocKind.Pdf, DocFiles.kindOf("A/Chapter3.PDF"))
        assertEquals(DocKind.Epub, DocFiles.kindOf("Book.epub"))
        assertNull(DocFiles.kindOf("Notes.md"))
        assertTrue(DocFiles.isOffice("Plan.docx"))
        assertFalse(DocFiles.isOffice("Plan.pdf"))
    }

    @Test
    fun readsPageLinks() {
        assertEquals(12, DocFiles.pageOfTarget("Chapter3.pdf#page=12"))
        // PDF++ links are followed at page level (Q-DOC-5).
        assertEquals(4, DocFiles.pageOfTarget("Chapter3.pdf#page=4&selection=4,0,4,11&color=yellow"))
        assertNull(DocFiles.pageOfTarget("Chapter3.pdf"))
        assertNull(DocFiles.pageOfTarget("Chapter3.pdf#page=0"))
        assertEquals("Chapter3.pdf", DocFiles.fileOfTarget("Chapter3.pdf#page=12|p. 12"))
    }

    @Test
    fun writesPageLinksAndNames() {
        assertEquals("[[Chapter3.pdf#page=12]]", DocFiles.pageLink("School/Chapter3.pdf", 11))
        assertEquals("[[Chapter3.pdf#page=1|p. 1]]", DocFiles.pageLink("Chapter3.pdf", 0, "p. 1"))
        assertEquals("Chapter3 (annotated).pdf", DocFiles.exportName("School/Chapter3.pdf"))
        assertEquals("School/Excerpts - Chapter3.md", DocFiles.collectionNotePath("School/Chapter3.pdf"))
        assertEquals("Chapter3.pdf.md", DocFiles.annotationPath("Chapter3.pdf"))
    }

    @Test
    fun namesWebPages() {
        assertEquals("A title with bad chars.pdf", DocFiles.webPageName("A title: with/bad*chars", "https://x.org"))
        assertEquals("example.org.pdf", DocFiles.webPageName(" ", "https://example.org/a/b"))
        assertEquals("https://example.org/a?b=1", DocFiles.urlIn("Look at this https://example.org/a?b=1."))
        assertNull(DocFiles.urlIn("no link here"))
    }

    @Test
    fun highlightColors() {
        assertEquals(HighlightColor.Yellow, HighlightColor.Default)
        assertEquals(HighlightColor.Blue, HighlightColor.of("#8ccbffff"))
        assertNull(HighlightColor.of("#000000FF"))
    }
}
