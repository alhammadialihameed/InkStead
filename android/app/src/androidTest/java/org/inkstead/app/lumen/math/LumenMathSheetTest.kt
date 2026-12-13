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
import androidx.compose.ui.test.onAllNodesWithTag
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
import org.inkstead.app.ink.CanvasSelection
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.editor.NotebookEditorScreen
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.waitForTag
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
    companion object {
        @org.junit.BeforeClass @JvmStatic fun rotate() = org.inkstead.app.lumen.notebook.LumenNotebookTrayTest.rotateTablet()
        @org.junit.AfterClass @JvmStatic fun restore() = org.inkstead.app.lumen.notebook.LumenNotebookTrayTest.restoreTablet()
    }

    @get:Rule val compose = createComposeRule()

    private val review = InstrumentationRegistry.getArguments().getString("mathReview")

    private var notes: FlowLibrary? = null
    private var editor: EditorController? = null

    @After
    fun closeEditor() {
        compose.runOnIdle { editor?.close() }
        notes?.delete()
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
        // What can be done follows the formula: a sum has nothing to solve.
        compose.onNodeWithTag("mathSolve").assertDoesNotExist()
        compose.onNodeWithTag("mathSymbol-2").performScrollTo().performClick()
        compose.onNodeWithTag("lumenMathResult").assertDoesNotExist()
        compose.onNodeWithTag("mathEvaluate").performScrollTo().performClick()
        compose.onNodeWithText("\u2066= 11\u2069").assertExists()
    }

    private fun selectedInk(shot: ReadingShot) {
        val library = FlowLibrary("math-ink").also { notes = it }
        val repo = library.repository
        val id = repo.createNotebook("Quadratic equations").id
        val settings = AppSettings.inMemory().apply {
            lumen.set(LumenArea.Math, true)
            lumen.set(LumenArea.Notebook, true)
            tips.turnOff()
        }
        val controller = compose.runOnIdle {
            val c = repo.openEditor(id)
            editor = c
            c.selectTool(EditorTool.Fountain)
            fun line(vararg xy: Int) {
                c.commitStroke(xy.toList().chunked(2).mapIndexed { i, p ->
                    InkPoint(p[0].toFloat(), p[1].toFloat(), .58f, 1.2f, 0f, i * 8)
                })
            }
            // x² − 5x + 6 = 0
            line(60, 110, 67, 117, 78, 136)
            line(80, 110, 69, 122, 57, 136)
            line(81, 99, 86, 95, 92, 96, 93, 101, 82, 111, 95, 110)
            line(108, 121, 127, 120)
            line(161, 103, 144, 104, 141, 118, 150, 114, 157, 117, 159, 126, 154, 134, 145, 136, 139, 131)
            line(171, 112, 180, 122, 188, 136)
            line(190, 111, 180, 123, 169, 136)
            line(204, 121, 226, 120)
            line(216, 109, 214, 133)
            line(259, 103, 250, 105, 242, 117, 241, 130, 248, 136, 257, 133, 260, 124, 255, 118, 248, 118, 242, 124)
            line(276, 116, 299, 115)
            line(276, 126, 299, 125)
            line(327, 103, 319, 107, 315, 120, 316, 132, 324, 136, 332, 130, 336, 116, 334, 106, 327, 103)
            c.selectTool(EditorTool.Lasso)
            check(c.select(CanvasSelection(c.scene.strokes().map { it.id }, emptyList())))
            c
        }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides repo) {
                shot.Theme { NotebookEditorScreen(controller, onBack = {}) }
            }
        }
        compose.waitForTag("selectionMath")
        compose.onNodeWithTag("selectionMath").performScrollTo().performClick()
        compose.waitForTag("mathHandwriting")
        compose.onNodeWithTag("mathFormula").performTextReplacement("x^2-5x+6=0")
        compose.onNodeWithTag("mathSolve").performScrollTo().performClick()
        compose.onNodeWithTag("lumenMathResult").performScrollTo().assertIsDisplayed()
        compose.waitForIdle()
        SystemClock.sleep(650)
        compose.onNodeWithTag("mathHandwriting").performScrollTo().assertIsDisplayed()
        compose.waitForIdle()
        SystemClock.sleep(650)
        shot.save("math", "ink")
        compose.onNodeWithTag("mathInsertResult").assertExists()
        compose.onNodeWithTag("mathDegrees").performScrollTo().performClick()
        // The settings are the sheet's own: a change takes the old answer away at once.
        compose.onNodeWithTag("lumenMathResult").assertDoesNotExist()
        compose.onNodeWithTag("mathRadians").performScrollTo().performClick()
        shot.save("math", "settings")
        // The formula field still has the keyboard: the first Back closes it, as everywhere on Android.
        repeat(2) {
            if (compose.onAllNodesWithTag("mathSheet").fetchSemanticsNodes().isNotEmpty()) {
                InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
                compose.waitForIdle()
                SystemClock.sleep(400)
            }
        }
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("mathSheet").fetchSemanticsNodes().isEmpty() }
    }

    @Test fun selectedLight() = selectedInk(ReadingShot.Light)
    @Test fun selectedDark() = selectedInk(ReadingShot.Dark)
    @Test fun selectedArabic() = selectedInk(ReadingShot.Arabic)
}
