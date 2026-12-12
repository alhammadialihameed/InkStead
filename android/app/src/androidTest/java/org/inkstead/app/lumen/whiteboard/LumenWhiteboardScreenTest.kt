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
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.Rule
import org.junit.Test

class LumenWhiteboardScreenTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private fun open(enabled: Boolean, board: Boolean = true, language: String = "en", dark: Boolean = false) {
        val core = StubCore()
        val library = core.openLibrary("test", null)
        val id = if (board) requireNotNull(StubCanvas.library(library)!!.createWhiteboard("", "Design").notebookId)
        else library.createNotebook("Paper").id
        val notebook = library.openNotebook(id)
        val controller = compose.runOnIdle {
            EditorController(core, library, notebook, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Whiteboard, enabled) }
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
        compose.onNodeWithTag("minimap").assertIsDisplayed()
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
        compose.onNodeWithTag("minimap").assertIsDisplayed()
        compose.waitForIdle()
        boardShot(variant)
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
