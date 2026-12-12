// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.share

import android.content.res.Configuration
import android.os.SystemClock
import android.text.format.Formatter
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.Locale
import org.inkstead.app.canvas.CanvasState
import org.inkstead.app.canvas.ExportPdfDialog
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.NotebookExportFormat
import org.inkstead.app.editor.NotebookExportOptions
import org.inkstead.app.editor.NotebookExportPages
import org.inkstead.app.exchange.WaitingExports
import org.inkstead.app.library.ItemKind
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.reader.ExportSheet
import org.inkstead.app.reader.ExportType
import org.inkstead.app.reader.PdfExportOptions
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.ExportMenuItems
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.WaitingExportHost
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LumenShareSheetTest {
    @get:Rule val compose = createComposeRule()

    private fun show(lumen: Boolean, content: @Composable () -> Unit) {
        val settings = AppSettings.inMemory().apply { this.lumen.set(LumenArea.Share, lumen) }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme(content = content)
            }
        }
        compose.waitForIdle()
    }

    /** The device review can hold the sheet open. The language and theme apply only to this composition. */
    @Test
    fun exportIsVisibleBeforeScrolling() {
        val review = InstrumentationRegistry.getArguments().getString("shareReview")
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val arabic = review == "ar"
        val config = Configuration(context.resources.configuration).apply {
            setLocale(if (arabic) Locale.forLanguageTag("ar") else Locale.ENGLISH)
        }
        val resources = context.createConfigurationContext(config).resources
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Share, true) }
        compose.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalResources provides resources,
                LocalConfiguration provides config,
                LocalLayoutDirection provides if (arabic) LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = review == "dark") {
                    if (review == "pdf") {
                        ExportSheet("Lecture.pdf", totalPages = 12, onDismiss = {}) {}
                    } else {
                        ExportPdfDialog(CanvasState(), totalPages = 12, onDismiss = {}) {}
                    }
                }
            }
        }
        node(if (review == "pdf") "exportButton" else "nbExportConfirm").assertIsDisplayed()
        node("exportFormat0").assertIsSelected()
        if (review != null) SystemClock.sleep(25_000)
    }

    @Test
    fun aFinishedExportThatWaitsShowsTheResult() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val exports = WaitingExports(root = File(context.noBackupFilesDir, "exports"), shared = File(context.cacheDir, "export"))
        val id = exports.make { dir -> listOf(File(dir, "Lecture.pdf").apply { writeText("%PDF") }) }
        exports.letGo(id)
        try {
            show(true) { WaitingExportHost() }
            compose.waitUntil(10_000) { compose.onAllNodesWithTag("waitingExport").fetchSemanticsNodes().isNotEmpty() }
            compose.onNodeWithTag("lumenExportResult", useUnmergedTree = true).assertIsDisplayed()
            node("waitingExportShare").assertIsDisplayed()
            if (InstrumentationRegistry.getArguments().getString("shareReview") != null) SystemClock.sleep(25_000)
        } finally {
            exports.remove(id)
        }
    }

    @Test
    fun theResultSaysTheRealSizeAndNeverGuessesOne() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val size = Formatter.formatFileSize(context, 2_500_000)
        val text = resultText(context, "Exported", 2_500_000)
        assertTrue(text, text.contains("Exported") && text.contains(size) && !text.contains("~"))
        assertEquals("Exported", resultText(context, "Exported", 0))
    }

    private fun node(tag: String) = compose.onNodeWithTag(tag)

    @Test
    fun classicNotebookKeepsItsSegmentedPicker() {
        show(false) { ExportPdfDialog(CanvasState(), onDismiss = {}) {} }
        node("nbExportFormat").assertExists()
        node("lumenExport").assertDoesNotExist()
    }

    @Test
    fun notebookKeepsExportInViewAndReturnsTheChosenOptions() {
        var result: NotebookExportOptions? = null
        show(true) { ExportPdfDialog(CanvasState(), totalPages = 12, onDismiss = {}) { result = it } }
        node("nbExportConfirm").assertIsDisplayed()
        node("exportFormat1").performClick().assertIsSelected()
        node("nbExportPagesThis").performScrollTo().performClick()
        node("nbExportHideTape").performScrollTo().performClick()
        node("nbExportConfirm").assertIsDisplayed().performClick()
        compose.runOnIdle {
            assertEquals(NotebookExportFormat.Images, result?.format)
            assertEquals(NotebookExportPages.ThisPage, result?.pages)
            assertEquals(false, result?.includeTape)
        }
    }

    @Test
    fun pdfKeepsValidationAndShareDestination() {
        var result: PdfExportOptions? = null
        show(true) { ExportSheet("Lecture.pdf", totalPages = 12, onDismiss = {}) { result = it } }
        node("exportButton").assertIsDisplayed()
        node("exportFormat1").performClick()
        node("exportPages_Range").performScrollTo().performClick()
        node("exportPageRangeField").performScrollTo().performTextReplacement("13")
        node("exportButton").assertIsNotEnabled()
        node("exportPageRangeField").performTextReplacement("2-4")
        node("exportShare").performScrollTo().performClick()
        node("exportButton").assertIsDisplayed().performClick()
        compose.runOnIdle {
            assertEquals(ExportType.Layers, result?.type)
            assertEquals("2-4", result?.pageRangeText)
            assertEquals(true, result?.share)
            assertEquals(false, result?.saveNext)
        }
    }

    @Test
    fun markdownUsesTheExistingMenuCallback() {
        var selected: String? = null
        show(true) {
            androidx.compose.foundation.layout.Column {
                ExportMenuItems(ItemKind.Note) { selected = it.name }
            }
        }
        node("export-Pdf").assertIsDisplayed()
        node("export-Markdown").performClick()
        compose.runOnIdle { assertEquals("Markdown", selected) }
    }
}
