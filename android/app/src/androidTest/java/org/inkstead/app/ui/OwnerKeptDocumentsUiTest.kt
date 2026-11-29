// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.graphics.Color
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.document.WebPageSheet
import org.inkstead.app.editor.InkRepository
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Flow 4's owner-kept rows, each used once: Export's File name and the excerpt collection's Pick the excerpt pen in
 * the PDF reader (native core), and a web page saved as a PDF also as a note. The ePub reader's Look up needs Readium,
 * which only runs in a FragmentActivity, so it is checked by hand; its sheet is the PDF reader's.
 */
@RunWith(AndroidJUnit4::class)
class OwnerKeptDocumentsUiTest {
    @get:Rule
    val compose = createComposeRule()

    private var library: FlowLibrary? = null

    @After
    fun tearDown() {
        library?.delete()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun openPdf() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val lib = FlowLibrary("documents-okr").also { library = it }
        val doc = PdfDocument()
        val page = doc.startPage(PdfDocument.PageInfo.Builder(612, 792, 1).create())
        page.canvas.drawText("pendulum period depends on length", 40f, 80f, Paint().apply { color = Color.BLACK; textSize = 30f })
        doc.finishPage(page)
        File(lib.root, "Mechanics.pdf").outputStream().use { doc.writeTo(it) }
        doc.close()
        compose.startApp(lib)
        compose.openAllNotes()
        compose.waitOrSay("item-Mechanics") { compose.onAllNodes(hasTagStarting("item-Mechanics")).fetchSemanticsNodes().isNotEmpty() }
        compose.onNode(hasTagStarting("item-Mechanics")).performClick()
        compose.waitForTag("pdfReader", 20_000)
    }

    private fun more(item: String) {
        compose.onNodeWithTag("pdfMoreButton").performClick()
        compose.waitForTag(item)
        compose.onNodeWithTag(item).performClick()
    }

    @Test
    fun exportHasAFileName() {
        openPdf()
        more("menuExport")
        compose.waitForTag("exportName")
        compose.onNodeWithTag("exportName").performTextReplacement("Week 3")
        val field = compose.onNodeWithTag("exportName").fetchSemanticsNode().config.getOrNull(SemanticsProperties.EditableText)?.text
        assertEquals("Week 3", field)
    }

    @Test
    fun anEmptyCollectionPicksTheExcerptPen() {
        openPdf()
        more("menuCollection")
        compose.waitForTag("collectionPickPen")
        compose.onNodeWithTag("collectionPickPen").performClick()
        // The excerpt pen is in the hand: its overlay is on the page.
        compose.waitForTag("excerptOverlay")
    }

    @Test
    fun aWebPageAsPdfCanAlsoBeANote() {
        compose.setContent {
            InksteadTheme { WebPageSheet(InkRepository.inMemory(), "https://example.org", onDismiss = {}, onSaved = {}, onMessage = {}) }
        }
        compose.waitForTag("webChoice")
        compose.onNode(hasText(text(R.string.web_as_pdf))).performClick()
        compose.waitForTag("webAlsoNote")
        compose.onNodeWithTag("webAlsoNote").performClick()
        compose.waitForIdle()
    }
}
