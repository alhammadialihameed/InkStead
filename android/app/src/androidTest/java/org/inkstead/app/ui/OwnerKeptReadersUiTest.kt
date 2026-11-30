// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import android.os.SystemClock
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.SurfaceTouches
import org.inkstead.app.scan.OcrBridge
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Flow 8's PDF and ePub rows by what they do in the PDF reader, not by the setting: the page strip, the offer to
 * recognize text, and the two-finger tap. On the native core. The strip is only there beside the page on a wide window.
 */
@RunWith(AndroidJUnit4::class)
class OwnerKeptReadersUiTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val touches by lazy { SurfaceTouches(compose) }
    private val settings = AppSettings.inMemory()
    private lateinit var library: FlowLibrary

    @Before
    fun setUp() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        library = FlowLibrary("readers-okr")
    }

    @After
    fun tearDown() {
        if (::library.isInitialized) library.delete()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** A PDF of two pages: printed text, or with [scan] only a picture of it. */
    private fun pdf(name: String, scan: Boolean = false) {
        val doc = PdfDocument()
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.BLACK; textSize = 30f }
        fun lines(canvas: Canvas) = repeat(18) { canvas.drawText("pendulum period depends on length", 40f, 60f + it * 38f, paint) }
        for (number in 1..2) {
            val page = doc.startPage(PdfDocument.PageInfo.Builder(612, 792, number).create())
            if (scan) {
                val picture = Bitmap.createBitmap(612, 792, Bitmap.Config.ARGB_8888)
                Canvas(picture).apply { drawColor(Color.WHITE); lines(this) }
                page.canvas.drawBitmap(picture, 0f, 0f, null)
            } else {
                lines(page.canvas)
            }
            doc.finishPage(page)
        }
        File(library.root, "$name.pdf").outputStream().use { doc.writeTo(it) }
        doc.close()
    }

    /** Opens [name] in the app with [settings]. */
    private fun open(name: String) {
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides library.repository, LocalAppSettings provides settings) {
                InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
        if (exists("bottomBar")) compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        compose.openAllNotes()
        compose.waitOrSay("item-$name") { compose.onAllNodes(hasTagStarting("item-$name")).fetchSemanticsNodes().isNotEmpty() }
        compose.onNode(hasTagStarting("item-$name")).performClick()
        compose.waitForTag("pdfReader", 20_000)
        compose.waitForTag("inkSurface", 20_000)
        settle()
    }

    /** Gives what must not happen the time to happen. */
    private fun settle() {
        compose.waitForIdle()
        SystemClock.sleep(1_500)
        compose.waitForIdle()
    }

    private fun wide() = assumeTrue("the strip needs a wide window ($TestWindow)", TestWindow.layout == AppLayout.Sidebar)

    /** Two fingers down and up in one place; it may wait for a second tap. */
    private fun tapWithTwoFingers() = touches.drag(touches.at(0.45f, 0.5f), touches.at(0.45f, 0.5f), points = 2, steps = 1, stepMs = 20, rest = false)

    @Test
    fun withTheStripOnTheReaderOpensWithIt() {
        wide()
        pdf("Mechanics")
        open("Mechanics")
        compose.waitForTag("pageStrip")
    }

    @Test
    fun withTheStripOffTheReaderOpensWithoutIt() {
        wide()
        pdf("Mechanics")
        settings.updatePdfPageStrip(false)
        open("Mechanics")
        assertFalse(exists("pageStrip"))
    }

    @Test
    fun aTwoFingerTapShowsAndHidesTheStrip() {
        wide()
        pdf("Mechanics")
        settings.updatePdfTwoFingerTap(PdfTwoFingerTap.PageStrip)
        open("Mechanics")
        compose.waitForTag("pageStrip")
        tapWithTwoFingers()
        compose.waitForNoTag("pageStrip")
        settle()
        tapWithTwoFingers()
        compose.waitForTag("pageStrip")
    }

    @Test
    fun withNothingATwoFingerTapLeavesTheStrip() {
        wide()
        pdf("Mechanics")
        settings.updatePdfTwoFingerTap(PdfTwoFingerTap.Nothing)
        open("Mechanics")
        compose.waitForTag("pageStrip")
        tapWithTwoFingers()
        settle()
        assertTrue(exists("pageStrip"))
    }

    /** Fingers that touch just after the pen never act (#191), so they don't touch the strip either. */
    @Test
    fun fingersWhileWritingLeaveTheStrip() {
        wide()
        pdf("Mechanics")
        settings.updatePdfTwoFingerTap(PdfTwoFingerTap.PageStrip)
        open("Mechanics")
        compose.waitForTag("pageStrip")
        val penUp = touches.drag(touches.at(0.3f, 0.4f), touches.at(0.6f, 0.4f), tool = MotionEvent.TOOL_TYPE_STYLUS, idle = false)
        // Within the pen's guard (300 ms by the event times), not before the pen is up.
        SystemClock.sleep(maxOf(0L, penUp - SystemClock.uptimeMillis()))
        val tapped = tapWithTwoFingers()
        assertTrue("the tap came too late to test the guard: ${tapped - penUp} ms", tapped - penUp < 280)
        settle()
        assertTrue(exists("pageStrip"))
        // The same tap later does act.
        tapWithTwoFingers()
        compose.waitForNoTag("pageStrip")
    }

    @Test
    fun aScanOffersToRecognizeItsText() {
        assumeTrue("needs text recognition", OcrBridge.available)
        pdf("Scan", scan = true)
        open("Scan")
        compose.waitForTag("scanAskBar", 20_000)
    }

    @Test
    fun withTheOfferOffAScanDoesNotAsk() {
        assumeTrue("needs text recognition", OcrBridge.available)
        pdf("Scan", scan = true)
        settings.updateOfferScanText(false)
        open("Scan")
        // Longer than the offer takes in the test above.
        SystemClock.sleep(5_000)
        compose.waitForIdle()
        assertFalse(exists("scanAskBar"))
        assertTrue(exists("pdfReader"))
    }
}
