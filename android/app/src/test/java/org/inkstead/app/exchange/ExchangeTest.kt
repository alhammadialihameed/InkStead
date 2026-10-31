// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.exchange

import org.inkstead.app.library.ItemKind
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ExchangeTest {
    private fun report(issues: List<ImportIssue> = emptyList(), unresolved: Int = 0, plugins: List<String> = emptyList()) = ImportReport(
        source = ImportSource.Obsidian,
        folder = "Imports/Vault",
        notes = 3,
        notebooks = 0,
        files = 2,
        folders = 1,
        relinked = 1,
        issues = issues,
        issueCount = issues.size,
        unresolvedLinks = unresolved,
        plugins = plugins,
    )

    @Test
    fun formatsPerKind() {
        assertEquals(listOf(ExportFormat.Pdf, ExportFormat.Png, ExportFormat.Markdown), ExportFormat.formats(ItemKind.Notebook))
        assertEquals(listOf(ExportFormat.Pdf, ExportFormat.Markdown), ExportFormat.formats(ItemKind.Note))
        assertEquals(listOf(ExportFormat.Zip), ExportFormat.formats(ItemKind.Folder))
        assertTrue(ExportFormat.formats(ItemKind.File).isEmpty())
    }

    @Test
    fun cleanReportHasNoFindings() {
        assertTrue(ImportFinding.list(report()).isEmpty())
    }

    @Test
    fun findingsAreGroupedInOrder() {
        val issues = listOf(
            ImportIssue(ImportIssueKind.AppSettings, ".obsidian", ""),
            ImportIssue(ImportIssueKind.UnresolvedLink, "Vault/Ideas.md", "Missing"),
            ImportIssue(ImportIssueKind.UnsafePath, "../evil.md", ""),
            ImportIssue(ImportIssueKind.UnsafePath, "link.md", ""),
            ImportIssue(ImportIssueKind.Trash, ".trash", ""),
        )
        // More unresolved links than are listed: the count wins.
        val list = ImportFinding.list(report(issues, unresolved = 7, plugins = listOf("dataview")))
        assertEquals(listOf("links", "unsafe", "settings", "trash", "plugins"), list.map { it.id })
        assertEquals(7, list[0].count)
        assertEquals(listOf("Vault/Ideas.md: Missing"), list[0].entries)
        assertEquals(listOf("../evil.md", "link.md"), list[1].entries)
    }

    @Test
    fun findingsOfAnImportFromAnotherApp() {
        val issues = listOf(
            ImportIssue(ImportIssueKind.AppLink, "Travel/List.md", "Old note"),
            ImportIssue(ImportIssueKind.EncryptedText, "Travel/List.md", ""),
            ImportIssue(ImportIssueKind.Unsupported, "Travel/Map.md", "iframe"),
            ImportIssue(ImportIssueKind.MissingAttachment, "Travel/Map.md", ""),
        )
        val list = ImportFinding.list(report(issues))
        assertEquals(listOf("encryptedText", "missing", "unsupported", "appLinks"), list.map { it.id })
        assertEquals(listOf("Travel/Map.md: iframe"), list[2].entries)
        assertEquals(listOf("Travel/List.md: Old note"), list[3].entries)
    }

    @Test
    fun noNativeAdapterWithoutTheCore() {
        assertEquals(null, ExchangeBridge.load("org.inkstead.app.core.Missing"))
    }
}
