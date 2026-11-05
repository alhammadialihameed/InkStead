// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.inkstead.app.exchange.ImportIssue
import org.inkstead.app.exchange.ImportIssueKind
import org.inkstead.app.exchange.ImportReport
import org.inkstead.app.exchange.ImportSource
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ImportFlowTest {

    private val words = mapOf(
        ImportApp.Goodnotes to "Notebooks with editable ink. .goodnotes files",
        ImportApp.Evernote to "Notes from an .enex export. .enex files",
        ImportApp.Noteful to "Notebooks exported as PDF. PDF files",
    )

    private fun groups(query: String, apps: List<ImportApp> = ImportApp.entries) =
        ImportApps.groups(query, apps) { words[it] ?: "" }

    @Test
    fun searchFiltersByNameAndWordsAndDropsEmptyGroups() {
        assertEquals(listOf(ImportGroup.Handwriting, ImportGroup.Text, ImportGroup.Other), groups("").map { it.group })
        assertEquals(listOf(ImportApp.Goodnotes), groups("  GOODnotes ").flatMap { it.apps })
        // File types are found too.
        assertEquals(listOf(ImportApp.Evernote), groups(".enex").flatMap { it.apps })
        assertEquals(listOf(ImportGroup.Handwriting), groups("pdf").map { it.group })
        assertTrue(groups("bear notes").isEmpty())
    }

    @Test
    fun appsThisBuildCannotReadAreLeftOut() {
        val shown = ImportApp.entries.filter { it.available(exchange = false, notebookImporter = false) }
        assertEquals(listOf(ImportApp.Noteful, ImportApp.StarNote, ImportApp.Other), shown)
        assertEquals(ImportApp.entries.size, ImportApp.entries.count { it.available(exchange = true, notebookImporter = true) })
        assertEquals(5, groups("", ImportApp.entries).first().apps.size)
    }

    @Test
    fun checklistCountsWhereTheLibraryLivesAndSync() {
        val fresh = GetStarted(hasNotes = false, syncOrFolder = false)
        assertEquals(1, fresh.doneCount)
        assertEquals(4, fresh.total)
        assertEquals(0.25f, fresh.fraction)
        assertEquals(listOf(true, false, false, false), fresh.done)
        assertEquals(2, GetStarted(hasNotes = false, syncOrFolder = true).doneCount)
        assertEquals(4, GetStarted(hasNotes = true, syncOrFolder = true).doneCount)
    }

    @Test
    fun progressNamesTheItemBeingRead() {
        val p = ImportProgress(done = 2, total = 12)
        assertEquals(3, p.current)
        assertEquals(16, p.percent)
        assertTrue(p.counted)
        assertEquals(12, ImportProgress(12, 12).current)
        assertEquals(100, ImportProgress(12, 12).percent)
        assertFalse(ImportProgress(0, 1).counted)
        assertEquals(0, ImportProgress(0, 0).percent)
    }

    private fun notebook(title: String, pages: Int, issues: List<NotebookImportIssue> = emptyList()) =
        NotebookImportReport("goodnotes", title, emptyList(), pages, pages * 10, 0, 0, issues)

    private fun exchange(notes: Int, notebooks: Int = 0, files: Int = 0, issues: List<ImportIssue> = emptyList(), links: Int = 0) =
        ImportReport(ImportSource.Evernote, "Evernote", notes, notebooks, files, 0, 0, issues, issues.size, links, emptyList())

    @Test
    fun notebookImportCountsNotebooksPagesAndStrokes() {
        val outcome = ImportOutcome(
            ImportApp.Goodnotes,
            folder = "",
            notebooks = listOf(notebook("Physics", 3, listOf(NotebookImportIssue("audio", 2, emptyList()))), notebook("Maths", 5)),
            failed = listOf("Locked.goodnotes"),
        )
        assertEquals(ImportUnit.Notebooks, outcome.unit)
        assertEquals(2, outcome.count)
        assertEquals(
            listOf(ImportStat(StatKind.Notebooks, 2, 1), ImportStat(StatKind.Pages, 8), ImportStat(StatKind.Strokes, 80)),
            outcome.stats,
        )
        // Physics, and the file that did not come in.
        assertEquals(2, outcome.lookCount)
    }

    @Test
    fun coreImportsSayNotesAndMergeTheirFindings() {
        val outcome = ImportOutcome(
            ImportApp.Evernote,
            folder = "Evernote",
            exchange = listOf(
                exchange(10, files = 4, issues = listOf(ImportIssue(ImportIssueKind.MissingAttachment, "A", ""))),
                exchange(5, issues = listOf(ImportIssue(ImportIssueKind.MissingAttachment, "B", ""))),
            ),
        )
        assertEquals(ImportUnit.Notes, outcome.unit)
        assertEquals(15, outcome.count)
        assertEquals(listOf(ImportStat(StatKind.Notes, 15), ImportStat(StatKind.Files, 4)), outcome.stats)
        assertEquals(1, outcome.findings.size)
        assertEquals(2, outcome.findings[0].count)
        assertEquals(1, outcome.lookCount)
        assertEquals(ImportUnit.Items, ImportOutcome(ImportApp.Obsidian, "V", exchange = listOf(exchange(3, notebooks = 1))).unit)
        assertEquals(ImportUnit.Notebooks, ImportOutcome(ImportApp.Inkstead, "V", exchange = listOf(exchange(0, notebooks = 2, links = 1))).unit)
    }

    @Test
    fun plainFilesAreItems() {
        val outcome = ImportOutcome(ImportApp.Other, folder = "", files = 3, officeNote = "Report.docx could not be read")
        assertEquals(ImportUnit.Items, outcome.unit)
        assertEquals(3, outcome.count)
        assertEquals(listOf(ImportStat(StatKind.Items, 3)), outcome.stats)
        assertEquals(1, outcome.lookCount)
        // PDFs from Noteful are its notebooks.
        val pdfs = ImportOutcome(ImportApp.Noteful, folder = "", files = 2, failed = listOf("x.pdf"))
        assertEquals(ImportUnit.Notebooks, pdfs.unit)
        assertEquals(listOf(ImportStat(StatKind.Notebooks, 2, 1)), pdfs.stats)
        // A notebook among other files: items, with its pages.
        val mixed = ImportOutcome(ImportApp.Other, folder = "", notebooks = listOf(notebook("N", 2)), files = 1)
        assertEquals(ImportUnit.Items, mixed.unit)
        assertEquals(2, mixed.count)
        assertEquals(StatKind.Pages, mixed.stats[1].kind)
    }
}
