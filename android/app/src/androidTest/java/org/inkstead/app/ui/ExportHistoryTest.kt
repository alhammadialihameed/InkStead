// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.exchange.ExchangeSupport
import org.inkstead.app.exchange.ExportFormat
import org.inkstead.app.exchange.ImportReport
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.knowledge.KnowledgeNav
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.util.concurrent.CopyOnWriteArrayList

/**
 * History goes only with Settings' Export the whole library (OwnerKeptSettingsUiTest). Every other export button asks
 * the core for none (SYN-21: off): an item's menu, Select and the import sheet.
 */
@RunWith(AndroidJUnit4::class)
class ExportHistoryTest {
    @get:Rule
    val compose = createComposeRule()

    private data class Asked(val path: String, val format: ExportFormat, val withHistory: Boolean)

    /** Keeps what each button asks for, and exports nothing. */
    private class Recorder : ExchangeSupport {
        val asked = CopyOnWriteArrayList<Asked>()

        override fun export(library: InkLibraryHandle, path: String, format: ExportFormat, destDir: String, dpi: Int, withHistory: Boolean): List<String> {
            asked += Asked(path, format, withHistory)
            return emptyList()
        }

        override fun importArchive(library: InkLibraryHandle, zipPath: String, parent: String): ImportReport = error("not used")

        override fun importFolder(library: InkLibraryHandle, sourcePath: String, parent: String): ImportReport = error("not used")

        override fun importAppExport(library: InkLibraryHandle, path: String, parent: String): ImportReport = error("not used")
    }

    /** How many exports reached the share sheet's place. */
    @Volatile
    private var done = 0

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** Presses the button [press] and waits until its export is over. */
    private fun export(press: () -> Unit) {
        val before = done
        press()
        compose.waitOrSay("export ${before + 1}") { done == before + 1 }
        compose.waitForIdle()
    }

    private fun fromMenu(item: String, format: ExportFormat) = export {
        compose.onNodeWithTag("itemMore-$item").performScrollTo().performClick()
        compose.waitForTag("export-${format.name}")
        compose.onNodeWithTag("export-${format.name}").performScrollTo().performClick()
    }

    @Test
    fun everyOtherExportLeavesHistoryOut() {
        val repository = InkRepository.inMemory()
        val (physics, term) = compose.runOnUiThread {
            repository.library.createFolder("", "School")
            repository.library.createFolder("School", "Physics").path to repository.library.createNote("School", "Term").path
        }
        val recorder = Recorder()
        val ports = ExchangePorts(recorder) { _, _ -> done++ }
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides repository, LocalExchangePorts provides ports) {
                InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
        if (exists("bottomBar")) compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        compose.openAllNotes()
        compose.runOnUiThread { KnowledgeNav.go(Place.Folder("School")) }
        compose.waitOrSay("School open") { exists("item-Term") && exists("item-Physics") }

        fromMenu("Physics", ExportFormat.Zip)
        fromMenu("Term", ExportFormat.Pdf)
        fromMenu("Term", ExportFormat.Markdown)

        compose.onNodeWithTag("selectButton").performClick()
        compose.waitForTag("selectToolbar")
        compose.onNodeWithTag("selectAll").performClick()
        export { compose.onNodeWithTag("selectExport").performClick() }
        compose.onNodeWithTag("selectDone").performClick()

        compose.waitForTag("importButton")
        compose.onNodeWithTag("importButton").performClick()
        compose.waitForTag("exportLibrary")
        export { compose.onNodeWithTag("exportLibrary").performScrollTo().performClick() }

        val expected = setOf(
            Asked(physics, ExportFormat.Zip, false),
            Asked(term, ExportFormat.Pdf, false),
            Asked(term, ExportFormat.Markdown, false),
            Asked("", ExportFormat.Zip, false),
        )
        assertEquals(expected, recorder.asked.toSet())
        // The two from Select, beside three from the menus and one from the import sheet.
        assertEquals(6, recorder.asked.size)
    }
}
