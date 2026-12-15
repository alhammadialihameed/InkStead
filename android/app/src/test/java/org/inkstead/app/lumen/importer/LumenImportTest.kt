// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.importer

import java.io.File
import org.inkstead.app.library.ImportApp
import org.inkstead.app.R
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.app.ui.AppSettings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenImportTest {
    @Test fun boardOrderPreservesSearchAndBuildAvailability() {
        val matches = listOf(ImportApp.Evernote, ImportApp.Inkstead, ImportApp.OneNote)
        assertEquals(listOf(ImportApp.OneNote, ImportApp.Inkstead, ImportApp.Evernote), orderedSources(matches))
        assertEquals(ImportApp.entries.toSet(), orderedSources(ImportApp.entries).toSet())
    }

    @Test fun featuredSourcesOnlyShowSupportedReadersAndKeepTheRestSearchable() {
        val front = featuredSources(ImportApp.entries)
        assertEquals(listOf(ImportApp.OneNote, ImportApp.Goodnotes, ImportApp.Notability, ImportApp.Obsidian,
            ImportApp.Other, ImportApp.Inkstead), front)
        assertEquals(listOf(ImportApp.Other), featuredSources(listOf(ImportApp.Other, ImportApp.Noteful)))
        assertEquals(listOf(ImportApp.Noteful), orderedSources(listOf(ImportApp.Noteful)))
    }

    @Test fun gridLeavesRoomForReadableSourceNames() {
        assertEquals(2, importColumns(328f, 1f))
        assertEquals(3, importColumns(736f, 1f))
        assertEquals(1, importColumns(328f, 2f))
        assertEquals(2, importColumns(736f, 2f))
    }

    @Test fun pdfConversionReportsTheSpecificLimitWithoutExposingNativeErrors() {
        assertEquals(R.string.lumen_import_pdf_restricted, pdfImportMessage("detail=invalid argument: PDF does not allow copying"))
        assertEquals(R.string.lumen_import_pdf_large, pdfImportMessage("detail=invalid argument: PDF backgrounds exceed 128 MiB"))
        assertEquals(null, pdfImportMessage("unrelated file error"))
    }

    @Test
    fun plainPdfDefaultsToReadAndOnlyOffersConversionWithoutRecoverableInk() {
        val plain = PdfPrompt("plain.pdf", false)
        assertEquals(PdfImport.Read, plain.primary)
        assertEquals(PdfImport.Notebook, plain.secondary)
        val ink = PdfPrompt("ink.pdf", true)
        assertEquals(PdfImport.Recover, ink.primary)
        assertEquals(PdfImport.Read, ink.secondary)
    }

    @Test
    fun importStartsOffAndCanBeEnabledAloneOrWithAll() {
        val flags = AppSettings.inMemory().lumen.apply { LumenArea.entries.forEach { set(it, false) } }
        assertFalse(flags.importer)
        flags.set(LumenArea.Import, true)
        assertTrue(flags.importer)
        assertFalse(flags.library)
        assertFalse(flags.share)
        assertEquals(setOf(LumenArea.Import), LumenFlags.areasIn("lumen.import"))
        assertTrue(LumenArea.Import in LumenFlags.ALL_FOR_THIS_RUN)
    }

    @Test
    fun countsAndSizesStayTogetherInArabic() {
        assertEquals("الملف \u2066٣\u2069 من \u2066١٢\u2069", importCounts("الملف ٣ من ١٢"))
        assertEquals("استيراد \u206662%\u2069", importCounts("استيراد 62%"))
        assertEquals("\u2066+12\u2069 أخرى", importCounts("+12 أخرى"))
        assertEquals("دفتران", importCounts("دفتران"))
        assertEquals("\u20662.1 MB\u2069", importLtr("2.1 MB"))
    }

    @Test
    fun presentationDoesNotReadFilesOrCallImportersOrBypassTheLock() {
        val source = File("src/main/java/org/inkstead/app/lumen/importer/LumenImport.kt").readText()
        for (api in listOf("java.io", "contentResolver", "InkRepository", "InkLibrary", "ExchangeBridge",
            "ImportOptionsBridge", "NotebookImportBridge", "CoreBridge", "uniffi", "java.net", "okhttp",
            "OneNoteSession", "KeyStore", "SecretStore", "AppLockController", "startActivity")) {
            assertFalse(api, api in source)
        }
    }
}
