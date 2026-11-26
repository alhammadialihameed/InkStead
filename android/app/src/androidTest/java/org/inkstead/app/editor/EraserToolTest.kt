// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.junit.Assume.assumeTrue
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.EraserMode
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The eraser on the page (docs/spec/tools/eraser.md): tapping the active eraser switches its mode
 * (T2), one motion across three strokes is one undo (T3), Clear page asks first and is one undo
 * (T7), and the side button erases only while held (T9). Synthetic stylus events go through the
 * ink surface.
 */
@RunWith(AndroidJUnit4::class)
class EraserToolTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private val touches by lazy { SurfaceTouches(compose) }
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Before
    fun setUp() {
        TouchTestSettings.reset(context)
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Eraser").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    private fun strokeIds(): Set<String> {
        var ids = emptySet<String>()
        compose.runOnUiThread { ids = controller.scene.strokes().map { it.id }.toSet() }
        return ids
    }

    private fun write(y: Float, tool: Int = MotionEvent.TOOL_TYPE_STYLUS, buttons: Int = 0) =
        touches.drag(touches.at(0.3f, y), touches.at(0.7f, y), tool = tool, buttons = buttons)

    private fun mode(text: Int) = SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, context.getString(text))

    @Test
    fun tappingTheActiveEraserTogglesTheMode() {
        // The tray's eraser says its mode; a phone picks tools from the fan (A6).
        assumeTrue("the floating tray", !compose.hasPhoneToolbar())
        val eraser = compose.onNodeWithTag("tool-Eraser")
        eraser.performClick()
        compose.waitForIdle()
        eraser.assert(mode(R.string.eraser_precise))
        eraser.performClick()
        compose.waitForIdle()
        eraser.assert(mode(R.string.eraser_whole))
        assertEquals(EraserMode.WholeStroke, controller.state.eraserMode)
        eraser.performClick()
        compose.waitForIdle()
        eraser.assert(mode(R.string.eraser_precise))
    }

    @Test
    fun oneMotionAcrossThreeStrokesIsOneUndo() {
        val before = strokeIds()
        for (y in listOf(0.4f, 0.45f, 0.5f)) write(y)
        val drawn = strokeIds()
        assertEquals(before.size + 3, drawn.size)
        compose.tapTool("Eraser")
        compose.waitForIdle()
        // Precise: down through the middle of all three, each cut in two.
        touches.drag(touches.at(0.5f, 0.36f), touches.at(0.5f, 0.54f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        assertEquals("the motion did not cut all three", before.size + 6, strokeIds().size)
        compose.onNodeWithTag("undo").performClick()
        compose.waitForIdle()
        assertEquals("one undo did not bring back all three", drawn, strokeIds())
    }

    @Test
    fun clearPageAsksFirstAndIsOneUndo() {
        for (y in listOf(0.4f, 0.45f)) write(y)
        val drawn = strokeIds()
        compose.tapTool("Eraser")
        compose.waitForIdle()
        val clear = compose.onNodeWithTag("eraser.eraseAll")
        // With no filter the eraser menu offers Clear page, at the end of the filter row, which
        // scrolls sideways on a phone.
        compose.onNodeWithText(context.getString(R.string.cv_clear_page)).assertExists()

        // Cancel leaves the page as it was.
        clear.performScrollTo().performClick()
        compose.onNodeWithTag("eraser.confirmErase").assertExists()
        compose.onNodeWithText(context.getString(R.string.cancel)).performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("eraser.confirmErase").assertDoesNotExist()
        assertEquals("Cancel changed the page", drawn, strokeIds())

        // Erase clears it; one undo brings everything back.
        clear.performScrollTo().performClick()
        compose.onNodeWithTag("eraser.confirmErase").performClick()
        compose.waitForIdle()
        assertTrue("the page is not clear", strokeIds().isEmpty())
        compose.onNodeWithTag("undo").performClick()
        compose.waitForIdle()
        assertEquals("one undo did not restore the page", drawn, strokeIds())
    }

    @Test
    fun theSideButtonErasesOnlyWhileHeld() {
        val before = strokeIds()
        // Left of the stub's sample rectangle (360 pt across): a precise cut through it would leave a piece.
        touches.drag(touches.at(0.3f, 0.4f), touches.at(0.5f, 0.4f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        assertEquals(before.size + 1, strokeIds().size)
        // Along the same line and past its ends, with the side button held.
        touches.drag(touches.at(0.25f, 0.4f), touches.at(0.55f, 0.4f), tool = MotionEvent.TOOL_TYPE_STYLUS, buttons = MotionEvent.BUTTON_STYLUS_PRIMARY)
        assertEquals("the side button did not erase", before, strokeIds())
        // Released, the pen writes again: the tool in hand never changed.
        write(0.5f)
        assertEquals("after the button the pen did not write", before.size + 1, strokeIds().size)
        assertTrue(controller.state.tool != EditorTool.Eraser)
    }
}
