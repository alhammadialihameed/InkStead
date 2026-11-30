// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import android.net.Uri
import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.activity.result.ActivityResultRegistry
import androidx.activity.result.ActivityResultRegistryOwner
import androidx.activity.result.contract.ActivityResultContract
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.core.app.ActivityOptionsCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.SortOrder
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * I only have PDFs (flow 1): it asks for PDFs, and all the picked ones end up in the library, also for OneNote, whose
 * own import reads other files. The real sheet and import on the native core; only the system's file picker is
 * answered by the test.
 */
@RunWith(AndroidJUnit4::class)
class ImportOnlyPdfsTest {
    @get:Rule
    val compose = createComposeRule()

    private var library: FlowLibrary? = null

    @After
    fun tearDown() {
        library?.delete()
    }

    /** Answers the file picker with [files], and keeps the types it was asked for. */
    private class Picker(private val files: List<Uri>) : ActivityResultRegistryOwner {
        @Volatile
        var types: List<String>? = null

        override val activityResultRegistry = object : ActivityResultRegistry() {
            override fun <I, O> onLaunch(requestCode: Int, contract: ActivityResultContract<I, O>, input: I, options: ActivityOptionsCompat?) {
                check(contract is ActivityResultContracts.OpenMultipleDocuments) { "not the file picker: $contract" }
                types = (input as Array<*>).map { it.toString() }
                @Suppress("UNCHECKED_CAST")
                dispatchResult(requestCode, files as O)
            }
        }
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun pdf(file: File, words: String) {
        val doc = PdfDocument()
        val page = doc.startPage(PdfDocument.PageInfo.Builder(612, 792, 1).create())
        page.canvas.drawText(words, 40f, 80f, Paint().apply { textSize = 30f })
        doc.finishPage(page)
        file.outputStream().use { doc.writeTo(it) }
        doc.close()
    }

    /** From [app]'s steps to the two PDFs in the library, unchanged. */
    private fun importsItsPdfs(app: String) {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val lib = FlowLibrary("only-pdfs").also { library = it }
        File(lib.root, "Here.md").writeText("# Here\n")
        val outside = File(lib.dir, "Downloads").apply { mkdirs() }
        val files = listOf("Lecture.pdf", "Homework.pdf").map { name -> File(outside, name).also { pdf(it, name) } }
        val picker = Picker(files.map { Uri.fromFile(it) })
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides lib.repository, LocalActivityResultRegistryOwner provides picker) {
                InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
        if (exists("bottomBar")) compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        compose.openAllNotes()
        compose.waitForTag("importButton")
        compose.onNodeWithTag("importButton").performClick()
        compose.waitForTag("importSheet")
        assumeTrue("this build doesn't offer $app", exists("importApp-$app"))
        compose.onNodeWithTag("importApp-$app").performScrollTo().performClick()
        // OneNote starts with the account where the build has one; the file steps have the button.
        compose.waitOrSay("$app's steps") { exists("importOnlyPdfs") || exists("importOneNoteUseFile") }
        if (!exists("importOnlyPdfs")) compose.onNodeWithTag("importOneNoteUseFile").performScrollTo().performClick()
        compose.waitForTag("importOnlyPdfs")
        compose.onNodeWithTag("importOnlyPdfs").performScrollTo().performClick()
        compose.waitOrSay("the file picker") { picker.types != null }
        assertEquals(listOf("application/pdf"), picker.types)

        // Gone once the files are picked.
        compose.waitForNoTag("importOnlyPdfs")
        compose.onNodeWithTag("importStart").performScrollTo().performClick()
        fun imported() = lib.repository.library.listFolder("", SortOrder.Default).filter { it.kind == ItemKind.File && it.path.endsWith(".pdf") }
        compose.waitOrSay("both PDFs in the library", 30_000) { imported().size == 2 }
        assertEquals(setOf("Lecture.pdf", "Homework.pdf"), imported().map { it.path }.toSet())
        files.forEach { assertArrayEquals(it.readBytes(), File(lib.root, it.name).readBytes()) }
    }

    @Test
    fun goodnotesPdfsComeIn() = importsItsPdfs("Goodnotes")

    @Test
    fun oneNotePdfsComeIn() = importsItsPdfs("OneNote")
}
