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
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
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
        val repository = InkRepository(CoreBridge.core, File(dir, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Import, enabled) }
        flow = ImportFlow(localized, repository, scope, SnackbarHostState()).apply { start("") }
        compose.setContent {
            CompositionLocalProvider(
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
        node("importStart").assertIsNotEnabled()
    }

    @Test
    fun sourcesOptionsAndPartialResult() {
        show(true)
        node("lumenImport").assertIsDisplayed()
        holdForReview()
        node("importApp-Noteful").performScrollTo().performClick()
        node("importChoose").assertIsDisplayed()
        node("importStart").assertIsNotEnabled()
        node("importOption-Ink").performScrollTo().performClick()
        compose.runOnIdle { assertEquals(false, flow.choices.keepInk) }
        node("importStart").performScrollTo()
        holdForReview()
        node("importBack").performClick()
        node("importApp-Other").performScrollTo().performClick()

        File(dir, "Lecture.md").writeText("# Lecture")
        val files = listOf("Lecture.md", "Missing.md").map {
            FileProvider.getUriForFile(context, context.packageName + ".files", File(dir, it))
        }
        compose.runOnIdle { flow.onPicked(files, tree = false) }
        compose.waitUntil(10_000) { flow.picked != null }
        node("importPicked").assertExists()
        node("importStart").performScrollTo().performClick()
        compose.waitUntil(15_000) { flow.outcome != null }
        node("lumenImportResult").assertIsDisplayed()
        assertEquals(1, flow.outcome?.count)
        assertEquals(listOf("Missing.md"), flow.outcome?.failed)
        compose.onNodeWithText("Missing.md").assertExists()
        if (review == "ar") compose.onNodeWithText("تعذّر استيرادها", useUnmergedTree = true).assertExists()
        node("reportSave").assertExists()
        node("reportShow").assertExists()
        holdForReview()
    }
}
