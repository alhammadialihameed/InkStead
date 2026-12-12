// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.whiteboard

import android.content.res.Configuration
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.LayoutDirection
import java.util.Locale
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.NotebookEditorScreen
import org.inkstead.app.ink.EditorController
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ink.StickyNote
import org.inkstead.app.ink.InkRect
import org.inkstead.app.canvas.CanvasController
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.Rule
import org.junit.Test

class LumenWhiteboardScreenTest {
    companion object {
        @org.junit.BeforeClass @JvmStatic fun rotate() = org.inkstead.app.lumen.notebook.LumenNotebookTrayTest.rotateTablet()
        @org.junit.AfterClass @JvmStatic fun restore() = org.inkstead.app.lumen.notebook.LumenNotebookTrayTest.restoreTablet()
    }

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val notes = FlowLibrary("whiteboard")
    private var editor: EditorController? = null

    @org.junit.After fun close() {
        compose.runOnIdle { editor?.close() }
        notes.delete()
    }

    private fun open(enabled: Boolean, board: Boolean = true, language: String = "en", dark: Boolean = false) {
        val repo = notes.repository
        val id = if (board) {
            val library = requireNotNull(CanvasBridge.support.library(repo.library))
            requireNotNull(library.createWhiteboard("", if (language == "ar") "خطة البحث" else "Thesis plan").notebookId)
        } else repo.createNotebook("Paper").id
        val controller = compose.runOnIdle { repo.openEditor(id).also { editor = it } }
        if (board) compose.runOnIdle {
            val canvas = CanvasController(controller)
            val ar = language == "ar"
            canvas.addObjectJson(frameJson(InkRect(-60f, -70f, 600f, 420f), if (ar) "البحث" else "Research"))
            val stacked = compose.activity.resources.configuration.orientation == Configuration.ORIENTATION_PORTRAIT
            val dx = if (stacked) 0f else 550f
            val dy = if (stacked) 410f else 0f
            canvas.addObjectJson(frameJson(InkRect(-60f + dx, -70f + dy, 600f, 420f), if (ar) "التجربة" else "Experiment"))
            listOf("Measure heat", "Plot pressure", "Test the cycle", "Compare results").forEachIndexed { index, text ->
                val translated = listOf("قياس الحرارة", "رسم الضغط", "اختبار الدورة", "مقارنة النتائج")
                val x = 30f + 240f * (index % 2) + dx * (index / 2)
                val y = 36f + dy * (index / 2)
                checkNotNull(canvas.addObjectJson(StickyNote.newJson(x, y, StickyNote.COLORS[index], false, if (ar) translated[index] else text)))
                if (index % 2 == 1) checkNotNull(canvas.connect(null, "auto", x - 70f, y + 84f, null, "auto", x, y + 84f))
                if (index == 2) {
                    if (stacked) canvas.connect(null, "auto", 355f, 206f, null, "auto", x + 85f, y)
                    else canvas.connect(null, "auto", 440f, 120f, null, "auto", x, y + 84f)
                }
            }
        }
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Whiteboard, enabled); tips.turnOff() }
        val config = Configuration(compose.activity.resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) }
        val resources = compose.activity.createConfigurationContext(config).resources
        compose.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalResources provides resources,
                LocalConfiguration provides config,
                LocalLayoutDirection provides if (language == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = dark) { NotebookEditorScreen(controller, onBack = {}) }
            }
        }
    }

    @Test
    fun boardUsesNotebookTrayAndFit() {
        open(true)
        compose.onNodeWithTag("lumen.tray").assertIsDisplayed()
        compose.onNodeWithTag("whiteboard.zoom").assertIsDisplayed()
        compose.onNodeWithTag("fitContent").assertDoesNotExist()
        compose.onNodeWithTag("whiteboard.fit").performClick()
        if (compose.activity.resources.configuration.screenWidthDp >= 600) compose.onNodeWithTag("minimap").assertIsDisplayed()
        else compose.onNodeWithTag("minimap").assertDoesNotExist()
        compose.onNodeWithTag("whiteboard.actions").assertIsDisplayed()
        compose.onNodeWithTag("whiteboard.empty").assertDoesNotExist()
    }

    @Test fun exportActionsRemainReachableWithLargeText() {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 2f)) {
                InksteadTheme {
                    BoardExportSheet(List(12) { null }, false, false, { _, _ -> }, {}, {})
                }
            }
        }
        for (action in listOf("save", "share", "notebook", "whole")) {
            compose.onNodeWithTag("whiteboard.$action").performScrollTo().assertIsDisplayed()
        }
    }

    private fun shot(variant: String, language: String = "en", dark: Boolean = false) {
        open(true, language = language, dark = dark)
        compose.onNodeWithTag("whiteboard.fit").performClick()
        if (compose.activity.resources.configuration.screenWidthDp >= 600) compose.onNodeWithTag("minimap").assertIsDisplayed()
        else compose.onNodeWithTag("minimap").assertDoesNotExist()
        compose.onNodeWithTag("whiteboard.actions").assertIsDisplayed()
        compose.waitForIdle()
        boardShot(variant)
        compose.onNodeWithTag("whiteboard.connector").performClick()
        compose.onNodeWithTag("whiteboard.pen").performClick()
        compose.onNodeWithTag("whiteboard.zoomIn").performClick()
        compose.onNodeWithTag("whiteboard.zoomOut").performClick()
        compose.onNodeWithTag("whiteboard.frames").performClick()
        compose.onNodeWithTag("whiteboard.add").performClick()
        compose.onNodeWithTag("whiteboard.frames").performClick()
        compose.onNodeWithTag("whiteboard.present").performClick()
        compose.onNodeWithTag("whiteboard.end").assertIsDisplayed()
        boardShot("$variant-present")
        compose.onNodeWithTag("whiteboard.end").performClick()
        compose.onNodeWithTag("whiteboard.frames").performClick()
        compose.onNodeWithTag("whiteboard.export").performClick()
        compose.onNodeWithTag("whiteboard.whole").assertIsDisplayed()
        compose.onNodeWithTag("whiteboard.notebook").assertIsDisplayed()
        boardShot("$variant-export")
        compose.onNodeWithTag("whiteboard.png").performClick()
        compose.onNodeWithTag("whiteboard.view").performClick().assertIsSelected()
        compose.onNodeWithTag("whiteboard.paper").performScrollTo().performClick()
        compose.onNodeWithTag("whiteboard.share").performScrollTo().assertIsDisplayed()
        compose.onNodeWithTag("whiteboard.save").assertIsDisplayed()
        boardShot("$variant-export-view")
    }

    @Test fun lightEnglish() = shot("light-en")
    @Test fun darkEnglish() = shot("dark-en", dark = true)
    @Test fun lightArabic() = shot("light-ar", language = "ar")

    @Test
    fun offKeepsClassicMap() {
        open(false)
        compose.onNodeWithTag("fitContent").assertIsDisplayed()
        compose.onNodeWithTag("minimap").assertIsDisplayed()
        compose.onNodeWithTag("whiteboard.fit").assertDoesNotExist()
        compose.onNodeWithTag("lumen.tray").assertDoesNotExist()
    }

    @Test
    fun paperIgnoresBoardFlag() {
        open(true, board = false)
        compose.onNodeWithTag("inkSurface").assertIsDisplayed()
        compose.onNodeWithTag("whiteboard.fit").assertDoesNotExist()
        compose.onNodeWithTag("lumen.tray").assertDoesNotExist()
    }
}
