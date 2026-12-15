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
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.exchange.ExchangeBridge
import org.inkstead.app.knowledge.KnowledgeNav
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.zip.ZipFile

/**
 * Export library as .zip, at the foot of the import sheet, holds the whole library whatever folder is open: the steps
 * for moving to another device send people there. A folder's own Export as .zip holds that folder. On the native core,
 * with the real buttons; only the share sheet is left out.
 */
@RunWith(AndroidJUnit4::class)
class ExportLibraryTest {
    @get:Rule
    val compose = createComposeRule()

    private var library: FlowLibrary? = null

    /** The files the share sheet would get. */
    @Volatile
    private var shared: List<File>? = null

    /** Outside.md, School/Term.md and School/Physics/Inside.md, with School open. */
    @Before
    fun openSchool() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        assumeTrue("needs the core's export", ExchangeBridge.support != null)
        val lib = FlowLibrary("export-library").also { library = it }
        File(lib.root, "School/Physics").mkdirs()
        listOf("Outside.md", "School/Term.md", "School/Physics/Inside.md").forEach { File(lib.root, it).writeText("# Note\n") }
        val ports = ExchangePorts(ExchangeBridge.support) { _, files -> shared = files }
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides lib.repository, LocalExchangePorts provides ports) {
                LumenTestTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
        if (exists("bottomBar")) compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        compose.openAllNotes()
        compose.runOnUiThread { KnowledgeNav.go(Place.Folder("School")) }
        compose.waitOrSay("School open, with Physics in it") { exists("item-Term") && exists("item-Physics") && !exists("item-Outside") }
    }

    @After
    fun tearDown() {
        library?.delete()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** The names in the one .zip that was shared. */
    private fun exported(): List<String> {
        compose.waitOrSay("the exported .zip", 30_000) { shared != null }
        val files = shared.orEmpty()
        assertEquals(1, files.size)
        return ZipFile(files[0]).use { zip -> zip.entries().asSequence().map { it.name }.toList() }
    }

    @Test
    fun theImportSheetExportsTheWholeLibraryFromInsideAFolder() {
        compose.onNodeWithTag("importButton").performClick()
        compose.waitForTag("exportLibrary")
        compose.onNode(hasTestTag("exportLibrary") and hasText(text(R.string.ex_export_library))).performScrollTo().performClick()
        val names = exported()
        listOf("/Outside.md", "/School/Term.md", "/School/Physics/Inside.md").forEach { file ->
            assertTrue("no $file in $names", names.any { it.endsWith(file) })
        }
        // History stays off here (SYN-21).
        assertFalse("history in $names", names.any { ".inkstead/" in it })
    }

    @Test
    fun aFoldersOwnExportHoldsOnlyThatFolder() {
        compose.onNodeWithTag("itemMore-Physics").performScrollTo().performClick()
        compose.waitForTag("export-Zip")
        compose.onNode(hasTestTag("export-Zip") and hasText(text(R.string.ex_export_zip))).performClick()
        val names = exported()
        assertTrue("no Inside.md in $names", names.any { it.endsWith("Physics/Inside.md") })
        assertFalse("more than Physics in $names", names.any { it.endsWith("Term.md") || it.endsWith("Outside.md") })
    }
}
