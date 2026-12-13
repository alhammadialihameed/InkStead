// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.importer

import org.inkstead.app.lumen.share.reviewShot
import org.inkstead.app.lumen.share.exchangeReview
import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.LayoutDirection
import androidx.core.content.FileProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.Locale
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.SortOrder
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.ImportFlow
import org.inkstead.app.ui.ImportSheet
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.RunningImport
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LumenImportHistoryTest {
    companion object {
        @JvmField @org.junit.ClassRule val orientation = org.inkstead.app.lumen.share.ExchangeOrientation()
    }

    @get:Rule val compose = createComposeRule()
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private val dir = File(context.cacheDir, "export/history-${System.nanoTime()}").apply { mkdirs() }
    private val scope = MainScope()
    private val handler = Handler(Looper.getMainLooper())
    private val repository = InkRepository(
        CoreBridge.core, File(dir, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) },
        appDataDir = File(dir, "private").apply { mkdirs() }.path,
    )

    @After fun tearDown() {
        scope.cancel()
        RunningImport.clear()
        dir.deleteRecursively()
    }

    private fun show(variant: String, enabled: Boolean = true): ImportFlow {
        val arabic = variant == "ar"
        val config = Configuration(context.resources.configuration).apply {
            setLocale(if (arabic) Locale.forLanguageTag("ar") else Locale.ENGLISH)
        }
        val localized = context.createConfigurationContext(config)
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Import, enabled) }
        val flow = ImportFlow(localized, repository, scope, SnackbarHostState()).apply { start("") }
        compose.setContent {
            // The localized context is no activity: the permission launcher keeps the activity's registry.
            val registry = checkNotNull(androidx.activity.compose.LocalActivityResultRegistryOwner.current)
            CompositionLocalProvider(
                androidx.activity.compose.LocalActivityResultRegistryOwner provides registry,
                LocalAppSettings provides settings,
                LocalContext provides localized,
                LocalResources provides localized.resources,
                androidx.compose.ui.platform.LocalDensity provides org.inkstead.app.lumen.share.reviewDensity(),
                LocalConfiguration provides config,
                LocalLayoutDirection provides if (arabic) LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = variant == "dark") { ImportSheet(flow, null) }
            }
        }
        return flow
    }

    private fun node(tag: String) = compose.onNodeWithTag(tag, useUnmergedTree = true)

    private fun await(tag: String) {
        compose.waitUntil(15_000) {
            compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        }
    }

    private fun click(tag: String) {
        await(tag)
        node(tag).performScrollTo().performClick()
    }

    private fun shot(variant: String, screen: String) {
        if (InstrumentationRegistry.getArguments().getString("lumenShots") != "true") return
        compose.waitForIdle()
        val device = if (context.resources.configuration.smallestScreenWidthDp >= 600) "tablet" else "phone"
        val output = File(context.filesDir, "lumen-review/import-history").apply { mkdirs() }
        // Let the window compositor present the new frame before taking a device screenshot.
        android.os.SystemClock.sleep(if (screen == "list") 1500 else 450)
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot())
        try {
            File(output, "$device-$variant-$screen.png").outputStream().use {
                check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it))
            }
        } finally {
            bitmap.recycle()
        }
    }

    @Test fun flagOffHidesHistory() {
        show("light", enabled = false)
        node("importSearch").assertExists()
        node("importHistory").assertDoesNotExist()
    }

    @Test fun emptyLibraryHasNoRuns() {
        show("light")
        click("importHistory")
        await("historyEmpty")
        node("historyEmpty").assertIsDisplayed()
    }

    @Test fun light() = importAndUndo("light")
    @Test fun dark() = importAndUndo("dark")
    @Test fun arabic() = importAndUndo("ar")

    @Test fun pdfLight() = pdfAndUndo("light")
    @Test fun pdfDark() = pdfAndUndo("dark")
    @Test fun pdfArabic() = pdfAndUndo("ar")

    private fun pdfAndUndo(variant: String) {
        val flow = show(variant)
        val source = File(dir, "Lecture.pdf")
        val pdf = android.graphics.pdf.PdfDocument()
        try {
            val info = android.graphics.pdf.PdfDocument.PageInfo.Builder(300, 400, 1).create()
            pdf.finishPage(pdf.startPage(info))
            source.outputStream().use { pdf.writeTo(it) }
        } finally {
            pdf.close()
        }
        val original = source.readBytes()
        val uri = FileProvider.getUriForFile(context, context.packageName + ".files", source)
        click("importApp-Other")
        compose.runOnIdle { flow.onPicked(listOf(uri), tree = false) }
        compose.waitUntil(10_000) { flow.picked != null }
        click("importStart")
        await("importPdfNotebook")
        node("importPdfRead").assertIsDisplayed()
        val read = node("importPdfRead").fetchSemanticsNode().boundsInRoot
        val notebook = node("importPdfNotebook").fetchSemanticsNode().boundsInRoot
        assertTrue(read.bottom < notebook.top)
        shot(variant, "pdf-choice")
        node("importPdfNotebook").assertIsEnabled().assertIsDisplayed()
        val start = android.os.SystemClock.elapsedRealtime()
        node("importPdfNotebook").performClick()
        compose.waitUntil(15_000) { flow.outcome != null || !flow.open }
        checkNotNull(flow.outcome) { "Import closed without a result at ${flow.step}" }
        val imported = android.os.SystemClock.elapsedRealtime()
        node("lumenImportResult").assertIsDisplayed()
        val visible = android.os.SystemClock.elapsedRealtime()
        InstrumentationRegistry.getInstrumentation().sendStatus(2, android.os.Bundle().apply {
            putString("importMs", "pdf ${imported - start} ${visible - imported}")
        })
        click("reportMore")
        assertEquals(1, repository.library.listFolder("", SortOrder.Default).size)
        click("importHistory")
        await("historyRun-0")
        shot(variant, "pdf-history")
        click("historyRun-0")
        await("historyPreview")
        assertEquals("pdf-notebook", (flow.history.page as HistoryPage.Report).value.run.source)
        click("historyPreview")
        click("historyConfirm")
        await("historyResult")
        assertEquals(1L, (flow.history.page as HistoryPage.Result).counts.moved)
        assertTrue(repository.library.listFolder("", SortOrder.Default).isEmpty())
        assertTrue(source.readBytes().contentEquals(original))
    }

    private fun importAndUndo(variant: String) {
        assertTrue(CoreBridge.core.isNative)
        val flow = show(variant)
        val source = File(dir, "Lecture.md").apply { writeText("# Lecture") }
        val uri = FileProvider.getUriForFile(context, context.packageName + ".files", source)
        click("importApp-Other")
        compose.runOnIdle { flow.onPicked(listOf(uri), tree = false) }
        compose.waitUntil(10_000) { flow.picked != null }
        click("importStart")
        click("reportMore")
        click("importHistory")
        await("historyRun-0")
        shot(variant, "list")
        click("historyRun-0")
        await("historyPreview")
        shot(variant, "report")
        click("historyPreview")
        await("historyConfirm")
        shot(variant, "preview")
        click("historyCancel")
        assertTrue(repository.library.listTrash().isEmpty())
        val imported = repository.library.listFolder("", SortOrder.Default).single()
        click("historyPreview")
        click("historyConfirm")
        await("historyResult")
        shot(variant, "result")
        assertEquals(1L, (flow.history.page as HistoryPage.Result).counts.moved)
        assertTrue(repository.library.listFolder("", SortOrder.Default).isEmpty())
        assertEquals(imported.name, repository.library.listTrash().single().name)
        assertEquals("# Lecture", source.readText())
        click("historyReopen")
        await("historyPrevious")
        node("historyPreview").assertDoesNotExist()
        assertEquals(1L, (flow.history.page as HistoryPage.Report).value.outcomes.moved)
        shot(variant, "previous")
    }

    @Test fun recentImportFollowsTheSources() {
        val flow = show(exchangeReview ?: "light")
        val source = File(dir, "Lecture.md").apply { writeText("# Lecture") }
        val uri = FileProvider.getUriForFile(context, context.packageName + ".files", source)
        click("importApp-Other")
        compose.runOnIdle { flow.onPicked(listOf(uri), tree = false) }
        compose.waitUntil(10_000) { flow.picked != null }
        click("importStart")
        click("reportMore")
        await("importRecent")
        node("importApp-Goodnotes").assertIsDisplayed()
        compose.reviewShot("Import")
        click("recentImport-0")
        await("historyReport")
        compose.reviewShot("ImportReport")
        compose.runOnIdle { flow.history.back() }
        await("importAll")
    }
}
