// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.importer

import android.content.res.Configuration
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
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
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.ImportFlow
import org.inkstead.app.ui.ImportSheet
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.RunningImport
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LumenImportSheetTest {
    @get:Rule val compose = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val review = InstrumentationRegistry.getArguments().getString("importReview")
    private val dir = File(context.cacheDir, "export/import-${System.nanoTime()}").apply { mkdirs() }
    private val scope = MainScope()
    private lateinit var repository: InkRepository
    private lateinit var flow: ImportFlow

    @After
    fun tearDown() {
        scope.cancel()
        RunningImport.clear()
        dir.deleteRecursively()
    }

    private fun show(enabled: Boolean) {
        val arabic = review == "ar"
        val config = Configuration(context.resources.configuration).apply {
            setLocale(if (arabic) Locale.forLanguageTag("ar") else Locale.ENGLISH)
        }
        val localized = context.createConfigurationContext(config)
        val handler = Handler(Looper.getMainLooper())
        repository = InkRepository(CoreBridge.core, File(dir, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Import, enabled) }
        flow = ImportFlow(localized, repository, scope, SnackbarHostState()).apply { start("") }
        compose.setContent {
            // The localized context is no activity: the permission launcher keeps the activity's registry.
            val registry = checkNotNull(androidx.activity.compose.LocalActivityResultRegistryOwner.current)
            CompositionLocalProvider(
                androidx.activity.compose.LocalActivityResultRegistryOwner provides registry,
                LocalAppSettings provides settings,
                LocalContext provides localized,
                LocalResources provides localized.resources,
                LocalConfiguration provides config,
                LocalLayoutDirection provides if (arabic) LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = review == "dark") { ImportSheet(flow, null) }
            }
        }
    }

    private fun node(tag: String) = compose.onNodeWithTag(tag, useUnmergedTree = true)

    private fun holdForReview() {
        compose.waitForIdle()
        if (review != null) SystemClock.sleep(12_000)
    }

    @Test
    fun flagOffKeepsTheOriginalSearchAndSource() {
        show(false)
        node("lumenImport").assertDoesNotExist()
        node("importSearch").performTextReplacement("Noteful")
        node("importApp-Noteful").performScrollTo().performClick()
        node("importChoose").assertExists()
        node("importDestination").assertDoesNotExist()
        node("importStart").assertIsNotEnabled()
    }

    @Test
    fun sourcesOptionsAndPartialResult() {
        show(true)
        node("lumenImport").assertIsDisplayed()
        node("importApp-Goodnotes").assertIsDisplayed()
        check(node("importHistory").fetchSemanticsNode().positionInRoot.y >
            node("importApp-Other").fetchSemanticsNode().positionInRoot.y)
        holdForReview()
        node("importSearch").assertDoesNotExist()
        node("importApp-Noteful").assertDoesNotExist()
        node("importAll").performScrollTo().performClick()
        node("importSearch").performTextReplacement("Noteful")
        node("importApp-Noteful").performScrollTo().performClick()
        node("importChoose").assertIsDisplayed()
        node("importStart").assertIsNotEnabled()
        node("importOption-Ink").performScrollTo().performClick()
        compose.runOnIdle { assertEquals(false, flow.choices.keepInk) }
        node("importStart").performScrollTo()
        holdForReview()
        node("importBack").performClick()
        node("importAllBack").performClick()
        node("importApp-Other").performScrollTo().performClick()

        File(dir, "Lecture.md").writeText("# Lecture")
        val files = listOf("Lecture.md", "Missing.md").map {
            FileProvider.getUriForFile(context, context.packageName + ".files", File(dir, it))
        }
        compose.runOnIdle { flow.onPicked(files, tree = false) }
        compose.waitUntil(10_000) { flow.picked != null }
        node("importPicked").assertExists()
        node("importStart").performScrollTo()
        node("importStart").assertIsEnabled().assertIsDisplayed()
        val start = android.os.SystemClock.elapsedRealtime()
        node("importStart").performClick()
        compose.waitUntil(15_000) { flow.outcome != null || !flow.open }
        checkNotNull(flow.outcome) { "Import closed without a result at ${flow.step}" }
        val imported = android.os.SystemClock.elapsedRealtime()
        node("lumenImportResult").assertIsDisplayed()
        val visible = android.os.SystemClock.elapsedRealtime()
        InstrumentationRegistry.getInstrumentation().sendStatus(2, android.os.Bundle().apply {
            putString("importMs", "partial ${imported - start} ${visible - imported}")
        })
        assertEquals(1, flow.outcome?.count)
        assertEquals(listOf("Missing.md"), flow.outcome?.failed)
        compose.onNodeWithText("Missing.md").assertExists()
        if (review == "ar") compose.onNodeWithText("تعذّر استيرادها", useUnmergedTree = true).assertExists()
        node("reportSave").assertExists()
        node("reportShow").assertExists()
        holdForReview()
        node("reportMore").performScrollTo().performClick()
        node("importAll").assertExists()
        compose.runOnIdle {
            assertEquals(null, flow.picked)
            assertEquals(null, flow.outcome)
            assertEquals(0, flow.arrived.size)
            assertEquals(0, flow.progress.total)
        }
    }

    private fun pick(vararg names: String) {
        val uris = names.map { FileProvider.getUriForFile(context, context.packageName + ".files", File(dir, it)) }
        compose.runOnIdle { flow.onPicked(uris, tree = false) }
        compose.waitUntil(10_000) { flow.picked != null }
    }

    @Test
    fun destinationAndStopWhileAwayKeepOnlyWrittenFiles() {
        show(true)
        val folder = repository.library.createFolder("", "Course")
        val existing = File(dir, "Existing.md").apply { writeText("# Existing") }
        repository.library.importFile(existing.path, folder.path)
        File(dir, "First.md").writeText("# First")
        File(dir, "Last.md").writeText("# Last")
        node("importApp-Other").performScrollTo().performClick()
        node("importDestination").performScrollTo().performClick()
        val tag = "importFolder-${folder.path}"
        compose.waitUntil(10_000) { compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        node(tag).performClick()
        compose.waitUntil(10_000) {
            SemanticsProperties.Disabled !in node("importHere").fetchSemanticsNode().config
        }
        node("importHere").performClick()
        pick("First.md", "Existing.md", "Last.md")
        compose.runOnIdle {
            flow.run(lumen = true)
            flow.close()
        }
        compose.waitUntil(15_000) { RunningImport.needsDecision }
        compose.runOnIdle {
            assertEquals(false, RunningImport.sheetOpen)
            assertEquals(1, RunningImport.progress?.done)
            RunningImport.onStopImport?.invoke()
            flow.showProgress()
        }
        compose.waitUntil(15_000) { flow.outcome != null }
        assertEquals(true, flow.outcome?.stopped)
        assertEquals(1, flow.outcome?.count)
        assertEquals(folder.path, flow.outcome?.folder)
        assertEquals(2, repository.library.listFolder(folder.path, org.inkstead.app.library.SortOrder.Default).size)
        node("lumenImportResult").assertIsDisplayed()
        holdForReview()
    }

    @Test
    fun plainPdfCanStillOpenWithoutConversion() {
        show(true)
        node("importApp-Other").performScrollTo().performClick()
        val pdf = android.graphics.pdf.PdfDocument()
        try {
            val page = pdf.startPage(android.graphics.pdf.PdfDocument.PageInfo.Builder(300, 400, 1).create())
            pdf.finishPage(page)
            File(dir, "Plain.pdf").outputStream().use { pdf.writeTo(it) }
        } finally {
            pdf.close()
        }
        pick("Plain.pdf")
        node("importStart").performScrollTo().performClick()
        compose.waitUntil(15_000) { flow.outcome != null || flow.pdfChoice != null }
        node("importPdfRecover").assertDoesNotExist()
        node("importPdfNotebook").assertExists()
        node("importPdfRead").performClick()
        compose.waitUntil(15_000) { flow.outcome != null }
        assertEquals(1, flow.outcome?.files)
        assertEquals("Plain.pdf", flow.outcome?.items?.single()?.name)
    }

    @Test
    fun recoverInkOnlyAfterChoosingIt() {
        show(true)
        node("importApp-Other").performScrollTo().performClick()
        InstrumentationRegistry.getInstrumentation().context.assets.open("import/Ink.pdf").use { input ->
            File(dir, "Ink.pdf").outputStream().use { input.copyTo(it) }
        }
        pick("Ink.pdf")
        node("importStart").performScrollTo().performClick()
        compose.waitUntil(15_000) { flow.pdfChoice != null || flow.outcome != null }
        node("importPdfRead").assertExists()
        node("importPdfNotebook").assertDoesNotExist()
        assertEquals(0, repository.library.listFolder("", org.inkstead.app.library.SortOrder.Default).size)
        holdForReview()
        node("importPdfRecover").performClick()
        compose.waitUntil(15_000) { flow.outcome != null }
        assertEquals(1, flow.outcome?.notebooks?.single()?.strokes)
        assertEquals(1, flow.outcome?.count)
        assertEquals("Ink.pdf", flow.outcome?.items?.single()?.name)
    }
}
