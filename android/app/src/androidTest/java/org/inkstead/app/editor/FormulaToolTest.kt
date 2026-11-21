// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.SystemClock
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.canvas.CanvasPrefsStore
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.CanvasSelection
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.inkstead.app.math.SearchMathBridge
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Formulas in the editor (docs/spec/tools/formula.md): Insert as formula places an object (T4);
 * lasso then Math shows the handwriting, and the formula goes back to it (T1, T3, T6). Needs the
 * M5 math in the build; reading handwriting also needs a recognizer (not in the F-Droid build).
 */
@RunWith(AndroidJUnit4::class)
class FormulaToolTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private val touches by lazy { SurfaceTouches(compose) }
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Before
    fun setUp() {
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        // The rectangle lasso: a straight drag selects.
        val store = CanvasPrefsStore(context)
        store.save(store.load().copy(lassoRect = true))
    }

    @After
    fun tearDown() {
        val store = CanvasPrefsStore(context)
        store.save(store.load().copy(lassoRect = false))
    }

    private fun open() {
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Formula").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    private fun formulas(): List<CanvasObject> {
        var list = emptyList<CanvasObject>()
        compose.runOnUiThread { list = controller.scene.objects().filter { Json.obj(it.json)["type"] == "math" } }
        return list
    }

    @Test
    fun insertAsFormulaPlacesAnObject() {
        assumeTrue("no M5 math in this build", SearchMathBridge.math != null)
        open()
        compose.onNodeWithTag("tool-More").performClick()
        compose.onNodeWithTag("moreInsert-formula").performScrollTo().performClick()
        compose.onNodeWithTag("mathSheet").assertExists()
        compose.onNodeWithTag("mathFormula").performTextInput("2x+1=5")
        compose.onNodeWithTag("mathInsert").performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("mathSheet").assertDoesNotExist()
        val placed = formulas().single()
        assertEquals("2x+1=5", (Json.obj(placed.json)["latex"] as String).replace(" ", ""))
    }

    @Test
    fun lassoThenMathShowsTheHandwritingAndTheFormulaGoesBackToIt() {
        val math = SearchMathBridge.math
        assumeTrue("no handwriting recognizer in this build", math != null && math.canRecognize)
        open()
        // "x + 1" in four pen strokes, in the upper half: on a phone the lower part of the view
        // is the grey below the page.
        val y0 = 0.35f
        val y1 = 0.41f
        val lines = listOf(0.30f to 0.34f, 0.34f to 0.30f)
        for ((a, b) in lines) touches.drag(touches.at(a, y0), touches.at(b, y1), tool = MotionEvent.TOOL_TYPE_STYLUS)
        touches.drag(touches.at(0.38f, 0.38f), touches.at(0.42f, 0.38f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        touches.drag(touches.at(0.46f, y0), touches.at(0.46f, y1), tool = MotionEvent.TOOL_TYPE_STYLUS)
        var strokes = emptyList<String>()
        compose.runOnUiThread { strokes = controller.scene.strokes().takeLast(4).map { it.id } }
        compose.onNodeWithTag("tool-Lasso").performClick()
        touches.drag(touches.at(0.27f, 0.32f), touches.at(0.50f, 0.44f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        compose.onNodeWithTag("selectionMore").performClick()
        // The More menu scrolls on a tablet; on a phone it is short enough not to.
        val mathItem = compose.onNodeWithText(context.getString(R.string.math_math))
        runCatching { mathItem.performScrollTo() }
        mathItem.performClick()
        compose.onNodeWithTag("mathSheet").assertExists()
        // T1, T3: the handwriting it reads is in the sheet.
        compose.onNodeWithTag("mathHandwriting").assertExists()
        // Reading takes a moment; type it where nothing was read.
        SystemClock.sleep(1500)
        compose.waitForIdle()
        val field = compose.onNodeWithTag("mathFormula")
        val text = field.fetchSemanticsNode().config.getOrNull(SemanticsProperties.EditableText)?.text.orEmpty()
        if (text.isBlank()) field.performTextInput("x+1")
        compose.onNodeWithTag("mathInsert").performClick()
        compose.waitForIdle()
        val formula = formulas().single()
        // T6: select it, then More › Back to handwriting.
        compose.runOnUiThread { controller.select(CanvasSelection(emptyList(), listOf(formula.id))) }
        compose.waitForIdle()
        compose.onNodeWithTag("selectionMore").performClick()
        compose.onNodeWithText(context.getString(R.string.math_back_to_handwriting)).performScrollTo().performClick()
        compose.waitForIdle()
        var selected: List<String>? = null
        compose.runOnUiThread {
            assertNull("the formula is still on the page", controller.scene.objectOf(formula.id))
            selected = controller.state.selection?.ids
        }
        assertEquals(strokes.toSet(), selected?.toSet())
    }
}
