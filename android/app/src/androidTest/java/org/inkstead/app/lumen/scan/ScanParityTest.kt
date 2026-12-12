// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.scan

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.Density
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.scan.*
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.SystemBarIcons
import org.junit.After
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test

/** Only the sensor and OCR output are fixtures. The imported pages use the real crop, filter and save UI. */
class ScanParityTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val dir = File(context.cacheDir, "scan-shot-${System.nanoTime()}").apply { mkdirs() }
    private val flow = ScanFlow(ScanOrigin.Library(""), File(dir, "pages"), smartScan = true)
    private val shots = InstrumentationRegistry.getArguments().getString("lumenShots") == "true"

    private enum class Step { Start, Denied, Missing, Camera, Review, Reading, Result }

    @After fun clean() { dir.deleteRecursively() }

    private fun invoice(): Bitmap {
        val bitmap = Bitmap.createBitmap(1200, 1800, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(Color.rgb(65, 53, 42))
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        canvas.rotate(2.2f, 600f, 900f)
        paint.color = Color.rgb(251, 250, 246)
        canvas.drawRect(150f, 279f, 1050f, 1521f, paint)
        paint.color = Color.rgb(28, 63, 148)
        canvas.drawCircle(949f, 378f, 38f, paint)
        fun line(text: String, y: Int, size: Int, bold: Boolean = false, x: Int = 214) {
            paint.typeface = if (bold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
            paint.color = if (size < 22) Color.DKGRAY else Color.BLACK
            paint.textSize = size.toFloat()
            canvas.drawText(text, x.toFloat(), y.toFloat(), paint)
        }
        line("Opto Mechanics GmbH", 378, 38, true)
        line("Laserweg 12  ·  07745 Jena", 418, 20)
        line("Invoice 2025-118", 508, 31, true)
        line("Date 4 Dec 2025  ·  Customer: Physics Dept., Lab 3", 542, 20)
        paint.strokeWidth = 3f
        canvas.drawLine(214f, 575f, 982f, 575f, paint)
        listOf("Item", "Kinematic trap mount KM100", "Post holder, 40 mm", "Objective adapter M32", "Total").forEachIndexed { index, name ->
            val y = 618 + index * 42
            line(name, y, 22, index == 0 || index == 4)
            line(listOf("Qty", "1", "2", "1", "")[index], y, 22, x = 732)
            line(listOf("Amount", "€ 412.00", "€ 38.00", "€ 64.50", "€ 514.50")[index], y, 22, index == 0 || index == 4, 855)
        }
        canvas.drawLine(214f, 750f, 982f, 750f, paint)
        paint.color = Color.rgb(201, 205, 213)
        paint.strokeWidth = 10f
        listOf(831f, 706f, 775f).forEachIndexed { i, end -> canvas.drawLine(214f, 890f + i * 22, end, 890f + i * 22, paint) }
        line("Pay within 30 days", 1010, 20)
        File(dir, "invoice.png").outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) }
        return bitmap
    }

    private fun ready(tag: String) {
        compose.waitUntil(15_000) { compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        compose.waitForIdle()
    }

    private fun click(tag: String) {
        ready(tag)
        val node = compose.onNodeWithTag(tag)
        if (node.fetchSemanticsNode().boundsInRoot.isEmpty) node.performScrollTo()
        node.performClick()
    }

    private fun series(mode: ReadingShot, scale: Float = 1f) {
        val sample = invoice()
        val uri = Uri.fromFile(File(dir, "invoice.png"))
        val pages = flow.importPhotos(context, listOf(uri, uri))
        assertEquals(2, pages.size)
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(CoreBridge.core, File(dir, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Scan, true) }
        val window = compose.activity.window
        var step by mutableStateOf(Step.Start)
        var found by mutableStateOf(false)
        var form by mutableStateOf(SaveForm(ScanDestination.Pdf, "Invoice 2025-118", "", true, languages = listOf("en", "nl")))
        var copied = ""
        compose.setContent {
            mode.Theme {
                val density = LocalDensity.current
                CompositionLocalProvider(LocalAppSettings provides settings, LocalDensity provides Density(density.density, scale)) {
                    SystemBarIcons(window)
                    when (step) {
                        Step.Start -> ScanStartScreen({ step = Step.Denied }, {}, {})
                        Step.Denied, Step.Missing -> ScanDeniedScreen(step == Step.Missing, {}, {}, {})
                        Step.Camera -> BoxWithConstraints(Modifier.fillMaxSize().background(androidx.compose.ui.graphics.Color(0xFF41352A)),
                            contentAlignment = Alignment.Center) {
                            val w = minOf(constraints.maxWidth * .92f, constraints.maxHeight * .63f)
                            val h = w * 1.5f
                            val x = constraints.maxWidth / 2f
                            val y = constraints.maxHeight / 2f
                            Image(sample.asImageBitmap(), null, Modifier.size(with(density) { w.toDp() }, with(density) { h.toDp() }))
                            val frame = floatArrayOf(x - .375f*w, y - .345f*h, x + .375f*w, y - .345f*h,
                                x + .375f*w, y + .345f*h, x - .375f*w, y + .345f*h)
                            android.graphics.Matrix().apply { setRotate(2.2f, x, y) }.mapPoints(frame)
                            ScanFrame(if (found) frame else null, searching = !found)
                            ScanCameraControls(flow, true, found, false, false, {}, {
                                flow.add(listOf(pages[flow.pages.size]))
                            }, { flow.selected = 0; step = Step.Review })
                        }
                        Step.Review -> {
                            ScanReviewScreen(flow, pluralStringResource(R.plurals.scan_pages, flow.pages.size, flow.pages.size), null,
                                onClose = {}, onAddPages = { step = Step.Camera }, onSave = { flow.saveOpen = true },
                                onRetake = { step = Step.Camera }, onToast = {})
                            if (flow.saveOpen) ScanSaveSheet(repository, flow, form, { form = it }, { flow.saveOpen = false },
                                { flow.saveOpen = false; step = Step.Reading }, recognitionAvailable = true)
                        }
                        Step.Reading, Step.Result -> {
                            val done = step == Step.Result
                            ScanRecognition(form.name, "Receipts", flow.pages.size, form.languages,
                                OcrState(if (done) 2 else 1, 2, !done),
                                if (done) "Opto Mechanics GmbH\nLaserweg 12 · 07745 Jena\n\nInvoice 2025-118\nDate 4 Dec 2025 · Customer: Physics Dept., Lab 3\n\nKinematic trap mount KM100   € 412.00\nPost holder, 40 mm   € 38.00\nObjective adapter M32   € 64.50\n\nTotal   € 514.50" else null,
                                { step = Step.Review }, {}, { copied = it }, {})
                        }
                    }
                }
            }
        }
        fun shot(name: String, tag: String) {
            ready(tag)
            if (shots) {
                val orientation = if (context.resources.configuration.orientation == android.content.res.Configuration.ORIENTATION_LANDSCAPE) "land" else "port"
                val prefix = if (scale > 1f) "large-" else ""
                mode.save("parity-scan", "$orientation-$prefix$name")
            }
        }
        shot("start", "scanStartContinue")
        click("scanStartContinue")
        shot("denied", "scanOpenSettings")
        compose.runOnIdle { step = Step.Missing }
        shot("no-camera", "scanChoosePhotos")
        compose.onNodeWithTag("scanOpenSettings").assertDoesNotExist()
        compose.runOnIdle { step = Step.Camera }
        shot("searching", "scanShutter")
        compose.runOnIdle { found = true }
        shot("camera", "scanFrame")
        click("scanShutter")
        shot("captured", "scanLatestImage")
        click("scanShutter")
        click("scanDone")
        shot("review", "scanPagePreview")
        compose.onNodeWithTag("scanFilter-Colour").assertIsSelected()
        click("scanCrop")
        shot("crop", "scanCropPhoto")
        repeat(4) {
            val node = compose.onNodeWithTag("scanCorner-$it").fetchSemanticsNode().config
            assertTrue(node[androidx.compose.ui.semantics.SemanticsProperties.ContentDescription].isNotEmpty())
            assertEquals(4, node[androidx.compose.ui.semantics.SemanticsActions.CustomActions].size)
        }
        click("scanCropDone")
        click("scanFilter-Greyscale")
        shot("greyscale", "scanPagePreview")
        click("scanSaveOpen")
        shot("save", "scanSaveSheet")
        compose.onNodeWithTag("scanSaveGo").performScrollTo().performClick()
        shot("recognising", "scanResultPause")
        compose.runOnIdle { step = Step.Result }
        shot("text", "scanRecognizedText")
        click("scanCopy")
        compose.runOnIdle { assertTrue(copied.contains("2025-118")) }
        click("scanResultBack")
        repeat(2) { click("scanDelete") }
        shot("empty", "scanNoPages")
    }

    @Test fun light() = series(ReadingShot.Light)
    @Test fun dark() = series(ReadingShot.Dark)
    @Test fun arabic() = series(ReadingShot.Arabic)
    @Test fun largeText() = series(ReadingShot.Light, 2f)

    @Test fun twentyPagesRenderAndSaveWithoutRetainingTheStack() {
        val sample = invoice()
        sample.recycle()
        val uri = Uri.fromFile(File(dir, "invoice.png"))
        flow.add(flow.importPhotos(context, List(20) { uri }))
        assertEquals(20, flow.pages.size)
        flow.pages = flow.pages.mapIndexed { i, page -> page.copy(filter = ScanFilter.entries[i % ScanFilter.entries.size]) }
        ScanDraft(flow.pages, 19).write(flow.dir)
        val restored = requireNotNull(ScanDraft.restore(flow.dir))
        assertEquals(flow.pages, restored.pages)
        val handler = Handler(Looper.getMainLooper())
        val repo = InkRepository(CoreBridge.core, File(dir, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val saved = ScanSaver.save(context, repo.library, restored, SaveForm(ScanDestination.Pdf, "Twenty", "", false))
        assertTrue(saved is ScanSaved.Pdf)
        val pdf = org.inkstead.app.core.DocumentBridge.documents.openDocument(repo.library, (saved as ScanSaved.Pdf).item.path)
        try {
            assertEquals(20, pdf.pageCount())
        } finally {
            pdf.close()
        }
    }
}
