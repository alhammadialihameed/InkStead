// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.ui.AppFrame
import org.inkstead.app.ui.AppLayout
import org.junit.After
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Flow 10 from Review to the result, with sample pages fed in (the emulator has no paper): crop,
 * turn and filter, then save as a PDF, as notebook pages, or throw the scan away. On the native
 * core, so the saved PDF opens in the reader; where the build recognizes text, the text is found.
 */
@RunWith(AndroidJUnit4::class)
class ScanFlowTest {
    @get:Rule
    val compose = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private lateinit var dir: File
    private lateinit var repository: InkRepository

    @Before
    fun setUp() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        dir = File(context.filesDir, "scan-test-${System.nanoTime()}").apply { mkdirs() }
        val handler = Handler(Looper.getMainLooper())
        repository = InkRepository(CoreBridge.core, File(dir, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val samples = File(dir, "samples").apply { mkdirs() }
        ScanSamples.pending = listOf(
            sample(File(samples, "1.jpg"), listOf("Lab 4: the pendulum", "Measure how the period", "depends on its length.")),
            sample(File(samples, "2.jpg"), listOf("Results", "Time ten full swings", "and divide by ten.")),
        )
    }

    @After
    fun tearDown() {
        ScanSamples.pending = null
        if (::dir.isInitialized) dir.deleteRecursively()
    }

    /** A sheet of paper with printed lines, photographed on a dark desk. */
    private fun sample(file: File, lines: List<String>): File {
        val bitmap = Bitmap.createBitmap(1200, 1600, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(Color.rgb(38, 43, 44))
        canvas.drawRect(120f, 100f, 1080f, 1500f, Paint().apply { color = Color.rgb(246, 243, 236) })
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.rgb(20, 20, 20); textSize = 56f; typeface = Typeface.SERIF }
        lines.forEachIndexed { i, line -> canvas.drawText(line, 180f, 260f + i * 110f, text) }
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 92, it) }
        bitmap.recycle()
        return file
    }

    private fun start() = compose.setContent {
        CompositionLocalProvider(LocalInkRepository provides repository) {
            LumenTestTheme { AppFrame(AppLayout.Sidebar) { CoreBridge.Version("9.9.9", isNative = true) } }
        }
    }

    private fun waitForTag(tag: String, ms: Long = 10_000) = compose.waitUntil(ms) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    private fun waitForText(text: String, ms: Long = 10_000) = compose.waitUntil(ms) {
        compose.onAllNodesWithText(text, substring = true).fetchSemanticsNodes().isNotEmpty()
    }

    @Test
    fun anUnwritablePageCopyDoesNotBecomeAScanPage() {
        val source = ScanSamples.pending!!.first()
        val uri = Uri.fromFile(source)
        val output = File(dir, "page-output")
        assertNotNull(ScanImages.importPhoto(context, uri, output, 1L))
        val blocked = File(output, "p2.jpg").apply { mkdir() }
        val marker = File(blocked, "keep").apply { writeText("existing file") }
        assertNull(ScanImages.importPhoto(context, uri, output, 2L))
        assertTrue(marker.isFile)
        assertTrue(source.length() > 0L)
    }

    @Test
    fun reviewCropTurnFilterThenSaveAsAPdfThatOpens() {
        start()
        waitForTag("scanReview")
        compose.onNodeWithTag("scanSubtitle").assertTextEquals("2 pages")
        compose.onNodeWithTag("scanSaveOpen").assertTextContains("Save 2 pages")

        // The second page: turn it, make it grey for every page, and set its crop to the whole photo. The tools
        // scroll sideways on a phone, so each is scrolled into view before the tap.
        compose.onNodeWithTag("scanStripPage-1").performClick()
        compose.onNodeWithTag("scanPill").assertTextContains("Page 2 of 2", substring = true)
        compose.onNodeWithTag("scanRotate").performScrollTo().performClick()
        compose.onNodeWithTag("scanFilter-Greyscale").performScrollTo().performClick()
        compose.onNodeWithTag("scanFilterAll").performScrollTo().performClick()
        waitForText("Greyscale on every page")
        compose.onNodeWithTag("scanCrop").performScrollTo().performClick()
        compose.onNodeWithTag("scanCropHint").assertTextContains("Page 2 of 2 · Drag a corner to fix the crop")
        compose.onNodeWithTag("scanCorner-0").assertIsDisplayed()
        compose.onNodeWithTag("scanCropWhole").performClick()
        compose.onNodeWithTag("scanCropDone").performClick()
        waitForText("Crop saved for page 2")

        // Save as a new PDF; the button names the choice.
        compose.onNodeWithTag("scanSaveOpen").performClick()
        compose.onNodeWithTag("scanSaveSheet").assertIsDisplayed()
        compose.onNodeWithTag("scanSaveGo").assertTextContains("Save PDF")
        compose.onNodeWithTag("scanName").performTextReplacement("Lab 4 worksheet")
        compose.onNodeWithTag("scanPathLine").assertTextContains("Lab 4 worksheet.pdf")
        compose.onNodeWithTag("scanDest-NotebookPages").performClick()
        compose.onNodeWithTag("scanSaveGo").assertTextContains("Create notebook")
        compose.onNodeWithTag("scanDest-Pdf").performClick()
        compose.onNodeWithTag("scanSaveGo").performClick()

        // The PDF opens in the reader and says where it went.
        waitForTag("pdfReader", 20_000)
        // The names are wrapped in Unicode isolates, so match the words around them.
        waitForText("Saved to")
        waitForText("Lab 4 worksheet.pdf")
        if (OcrBridge.available) {
            // Recognize text was on: the bar counts the pages, then search finds a printed word.
            compose.waitUntil(90_000) { compose.onAllNodesWithText("Text recognized on 2 pages", substring = true).fetchSemanticsNodes().isNotEmpty() }
            compose.onNodeWithTag("pdfSearchButton").performClick()
            compose.onNodeWithTag("docSearchField").performTextInput("pendulum")
            compose.onNodeWithTag("docSearchField").performImeAction()
            waitForText("1 result", 20_000)
        }
    }

    @Test
    fun aScanWithoutRecognitionAsksInTheReader() {
        assumeTrue("needs text recognition", OcrBridge.available)
        start()
        waitForTag("scanReview")
        compose.onNodeWithTag("scanSaveOpen").performClick()
        compose.onNodeWithTag("scanRecognize").performClick()
        compose.onNodeWithTag("scanName").performTextReplacement("Unread scan")
        compose.onNodeWithTag("scanSaveGo").performClick()
        waitForTag("scanAskBar", 20_000)
        compose.onNodeWithTag("scanAskNotNow").performClick()
        waitForText("You can recognize the text later from More")
    }

    @Test
    fun notebookPagesMakeANotebookWithTheScanAsPaper() {
        start()
        waitForTag("scanReview")
        compose.onNodeWithTag("scanSaveOpen").performClick()
        compose.onNodeWithTag("scanDest-NotebookPages").performClick()
        compose.onNodeWithTag("scanName").performTextReplacement("Physics lab")
        compose.onNodeWithTag("scanSaveGo").performClick()
        waitForTag("notebookEditor", 20_000)
        compose.onNodeWithTag("pageContext").assertTextContains("Page 1 of 2")
    }

    /** The pictures of the notebook [name] whose text was read (`assets/<file>.ocr.json`). */
    private fun readPictures(name: String): Int =
        File(repository.libraryRoot, "$name.ink/assets").listFiles().orEmpty().count { it.name.endsWith(".ocr.json") }

    private fun searchFromTheLibrary(word: String) {
        compose.onNodeWithTag("notebookBack").performClick()
        waitForTag("topSearch")
        compose.onNodeWithTag("topSearch").performClick()
        waitForTag("searchField")
        compose.onNodeWithTag("searchField").performTextInput(word)
    }

    @Test
    fun aWordPrintedOnScannedNotebookPagesIsFoundAndOpensItsPage() {
        assumeTrue("needs text recognition", OcrBridge.available)
        start()
        waitForTag("scanReview")
        compose.onNodeWithTag("scanSaveOpen").performClick()
        compose.onNodeWithTag("scanDest-NotebookPages").performClick()
        compose.onNodeWithTag("scanName").performTextReplacement("Pendulum lab")
        compose.onNodeWithTag("scanSaveGo").performClick()
        waitForTag("notebookEditor", 20_000)
        // Said over the notebook, not on the library's snackbar.
        waitForText("Recognizing text on 2 pages")
        compose.waitUntil(90_000) { readPictures("Pendulum lab") == 2 }

        // Global search finds the printed word as a scan on page 2, and opens that page.
        searchFromTheLibrary("swings")
        waitForTag("hit-Pendulum lab", 20_000)
        waitForText("Scan, p. 2")
        compose.onNodeWithTag("hit-Pendulum lab").performClick()
        waitForTag("notebookEditor", 20_000)
        compose.waitUntil(10_000) {
            compose.onAllNodesWithText("Page 2 of 2", substring = true).fetchSemanticsNodes().isNotEmpty()
        }
    }

    @Test
    fun pagesScannedWithoutRecognitionAreReadInTheBackground() {
        assumeTrue("needs text recognition", OcrBridge.available)
        start()
        waitForTag("scanReview")
        compose.onNodeWithTag("scanSaveOpen").performClick()
        compose.onNodeWithTag("scanDest-NotebookPages").performClick()
        compose.onNodeWithTag("scanRecognize").performClick()
        compose.onNodeWithTag("scanName").performTextReplacement("Unread lab")
        compose.onNodeWithTag("scanSaveGo").performClick()
        waitForTag("notebookEditor", 20_000)
        // Nothing read at save; the background queue reads both pictures.
        compose.waitUntil(120_000) { readPictures("Unread lab") == 2 }
        searchFromTheLibrary("pendulum")
        waitForTag("hit-Unread lab", 20_000)
        waitForText("Scan, p. 1")
    }

    @Test
    fun closingAsksBeforeThrowingThePagesAway() {
        start()
        waitForTag("scanReview")
        compose.onNodeWithTag("scanClose").performClick()
        compose.onNodeWithTag("scanDiscardDialog").assertIsDisplayed()
        waitForText("Discard 2 scanned pages?")
        compose.onNodeWithTag("scanDiscardConfirm").performClick()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("scanReview").fetchSemanticsNodes().isEmpty() }
    }
}
