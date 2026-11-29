// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.click
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.editor.SurfaceTouches
import org.junit.After
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Phase 4, flow 4 (PDF), the prototype's main path as Apple's testFlow4PDFHighlightIsKeptAfterClosing walks it:
 * All notes → the PDF opens in the reader → a long press on a line selects a word → a highlight color marks it →
 * Back to the library → the PDF again → a tap on the mark opens it as a highlight → Done. On the native core, in a
 * library of its own that holds one printed PDF ("Mechanics").
 */
@RunWith(AndroidJUnit4::class)
class PdfFlowTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val touches by lazy { SurfaceTouches(compose) }

    private lateinit var library: FlowLibrary

    @Before
    fun setUp() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        library = FlowLibrary("pdf-flow")
        printedPdf(File(library.root, "Mechanics.pdf"))
    }

    @After
    fun tearDown() {
        if (::library.isInitialized) library.delete()
    }

    /** One page of printed lines from top to bottom, so a press anywhere in the text lands on a word. */
    private fun printedPdf(file: File) {
        val doc = PdfDocument()
        val page = doc.startPage(PdfDocument.PageInfo.Builder(612, 792, 1).create())
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.BLACK; textSize = 30f; typeface = Typeface.SERIF }
        var y = 60f
        while (y < 760f) {
            page.canvas.drawText("pendulum period depends on length", 40f, y, paint)
            y += 36f
        }
        doc.finishPage(page)
        file.outputStream().use { doc.writeTo(it) }
        doc.close()
    }

    private fun openMechanics() {
        compose.openAllNotes()
        compose.waitUntil(10_000) { compose.onAllNodes(hasTagStarting("item-Mechanics")).fetchSemanticsNodes().isNotEmpty() }
        compose.onNode(hasTagStarting("item-Mechanics")).performClick()
        compose.waitForTag("pdfReader", 20_000)
        // The page is drawn and its text read before a press can land on a word.
        compose.waitForTag("inkSurface", 20_000)
        compose.waitForIdle()
    }

    /** Where the text is: the middle of the page view, a third of the way down (the page fills the width). */
    private val text = Offset(0.5f, 0.35f)

    @Test
    fun aHighlightIsKeptAfterClosing() {
        compose.startApp(library)
        openMechanics()

        // A finger's long press on a line selects its word (P1, the reader opens to Annotate); the menu offers the five colors.
        // The page counts the hold on the clock, so the finger really rests there.
        touches.press(touches.at(text.x, text.y), 900)
        compose.waitForTag("selectionMenu")
        compose.onNodeWithTag("highlight-Yellow").performClick()
        compose.waitForNoTag("selectionMenu")

        // Closed and opened again: the mark is kept, and a tap opens it as a highlight.
        compose.onNodeWithTag("pdfBack").performClick()
        openMechanics()
        compose.onNodeWithTag("inkSurface").performTouchInput { click(Offset(width * text.x, height * text.y)) }
        compose.waitForTag("highlightDialog")
        compose.onNodeWithTag("highlightColors").assertExists()
        compose.onNodeWithText(text(R.string.done)).performClick()
        compose.waitForNoTag("highlightDialog")
    }
}
