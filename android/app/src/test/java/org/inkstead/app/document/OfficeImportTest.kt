// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.inkstead.app.R
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SortOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class OfficeImportTest {
    private val library = StubCore().openLibrary("test", null)

    private fun picked(name: String): File {
        val dir = File(System.getProperty("java.io.tmpdir"), "office-test-${System.nanoTime()}").apply { mkdirs() }
        return File(dir, name).apply { writeBytes(byteArrayOf(0x50, 0x4B, 3, 4)) }
    }

    /** A core that refuses every file with [message]. */
    private fun refusing(message: String) = object : DocumentSupport by StubDocuments() {
        override fun importOffice(library: InkLibraryHandle, sourcePath: String, parent: String): LibraryItem =
            throw IllegalArgumentException(message)
    }

    @Test
    fun readsTheCoreMessages() {
        assertEquals(OfficeFailure.PasswordProtected, OfficeImport.failureOf("invalid argument: office: the file is password protected"))
        assertEquals(OfficeFailure.NotSupported, OfficeImport.failureOf("invalid argument: office: this kind of file cannot be converted"))
        assertEquals(OfficeFailure.Damaged, OfficeImport.failureOf("invalid argument: office: the file is damaged or not an Office file"))
        assertEquals(OfficeFailure.NoText, OfficeImport.failureOf("invalid argument: office: the file has no text to convert"))
        // Anything else (a disk error, no message) counts as unreadable.
        assertEquals(OfficeFailure.Damaged, OfficeImport.failureOf(null))
    }

    @Test
    fun convertsAndKeepsTheOriginal() {
        val file = picked("Plan.docx")
        val (outcome, original) = OfficeImport.import(StubDocuments(), library, file.path, file.name, "")
        assertTrue(outcome is OfficeOutcome.Converted)
        assertEquals("Plan.pdf", (outcome as OfficeOutcome.Converted).pdf.name)
        assertEquals("Plan.docx", original.name)
        val names = library.listFolder("", SortOrder.Default).map { it.name }
        assertTrue(names.containsAll(listOf("Plan.pdf", "Plan.docx")))
    }

    @Test
    fun keepsTheOriginalWhenConvertingFails() {
        val file = picked("Secret.xlsx")
        val (outcome, original) =
            OfficeImport.import(refusing("office: the file is password protected"), library, file.path, file.name, "")
        assertEquals(OfficeOutcome.Failed("Secret.xlsx", OfficeFailure.PasswordProtected), outcome)
        assertEquals("Secret.xlsx", original.name)
        assertFalse(library.listFolder("", SortOrder.Default).any { it.name == "Secret.pdf" })
    }

    @Test
    fun explainsWhatWasNotConverted() {
        assertTrue(OfficeImport.messageParts(emptyList()).isEmpty())
        val item = library.importFile(picked("A.pdf").path, "")
        assertEquals(
            listOf(R.string.office_converted to null),
            OfficeImport.messageParts(listOf(OfficeOutcome.Converted("A.docx", item))),
        )
        val parts = OfficeImport.messageParts(
            listOf(
                OfficeOutcome.Converted("A.docx", item),
                OfficeOutcome.Failed("B.doc", OfficeFailure.NotSupported),
                OfficeOutcome.Failed("C.pptx", OfficeFailure.NoText),
            ),
        )
        assertEquals(
            listOf(
                R.string.office_failed_unsupported to "B.doc",
                R.string.office_failed_empty to "C.pptx",
                R.string.office_original_kept to null,
            ),
            parts,
        )
    }

    @Test
    fun knowsWhichFilesToConvert() {
        for (name in listOf("a.docx", "b.DOC", "c.xlsm", "d.xls", "e.pptx", "f.pps", "g.odt", "h.rtf")) {
            assertTrue(name, DocFiles.convertsToPdf(name))
        }
        for (name in listOf("a.pdf", "b.md", "c.zip", "d.goodnotes")) {
            assertFalse(name, DocFiles.convertsToPdf(name))
        }
        assertTrue(DocFiles.importTypes.contains("application/vnd.openxmlformats-officedocument.wordprocessingml.document"))
        assertTrue(DocFiles.importTypes.contains("application/msword"))
    }
}
