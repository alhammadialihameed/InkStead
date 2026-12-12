// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.math

import android.content.res.Configuration
import android.os.SystemClock
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.util.Locale
import org.inkstead.app.canvas.CanvasController
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.CanvasScreenState
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.math.MathRequest
import org.inkstead.app.math.MathSheets
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LumenMathSheetTest {
    @get:Rule val compose = createComposeRule()

    private val review = InstrumentationRegistry.getArguments().getString("mathReview")

    private var editor: EditorController? = null

    @After
    fun closeEditor() {
        compose.runOnIdle { editor?.close() }
    }

    private fun show(enabled: Boolean) {
        val core = StubCore()
        val library = core.openLibrary("test", null)
        val notebook = library.openNotebook(library.createNotebook("Math").id)
        val screen = compose.runOnIdle {
            val controller = EditorController(core, library, notebook, ExecutorSaveScheduler(), { it.run() }, canvas = StubCanvas)
            editor = controller
            CanvasScreenState(CanvasController(controller)).apply { math = MathRequest.Typed }
        }
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val arabic = review == "ar"
        val config = Configuration(context.resources.configuration).apply {
            setLocale(if (arabic) Locale.forLanguageTag("ar") else Locale.ENGLISH)
        }
        val resources = context.createConfigurationContext(config).resources
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Math, enabled) }
        compose.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalResources provides resources,
                LocalConfiguration provides config,
                LocalLayoutDirection provides if (arabic) LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = review == "dark") {
                    MathSheets(screen) {}
                }
            }
        }
        compose.onNodeWithTag("mathFormula").performTextReplacement("2+3")
        compose.onNodeWithTag("mathEvaluate").performScrollTo().performClick()
    }

    @Test
    fun classicSheet() {
        show(false)
        compose.onNodeWithTag("mathSymbol-2").assertDoesNotExist()
        compose.onNodeWithText("= 5").assertExists()
        compose.onNodeWithTag("lumenMathResult").assertDoesNotExist()
    }

    @Test
    fun lumenSheet() {
        show(true)
        compose.onNodeWithTag("lumenMathResult").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("\u2066= 5\u2069").assertExists()
        if (review != null) SystemClock.sleep(15_000)
        compose.onNodeWithTag("mathSymbol-2").performScrollTo().performClick()
        compose.onNodeWithTag("lumenMathResult").assertDoesNotExist()
        compose.onNodeWithTag("mathEvaluate").performScrollTo().performClick()
        compose.onNodeWithText("\u2066= 11\u2069").assertExists()
    }
}
