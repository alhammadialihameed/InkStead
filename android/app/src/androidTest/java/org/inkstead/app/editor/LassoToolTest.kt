// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.canvas.CanvasPrefsStore
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.cos
import kotlin.math.sin

/**
 * The lasso on the page (docs/spec/tools/lasso.md): a loop shows the box and the menu (T1), and
 * the rectangle selects with a straight drag (T9). Synthetic stylus events go through the ink
 * surface.
 */
@RunWith(AndroidJUnit4::class)
class LassoToolTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private val touches by lazy { SurfaceTouches(compose) }

    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Before
    fun setUp() {
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
    }

    @After
    fun tearDown() {
        val store = CanvasPrefsStore(context)
        store.save(store.load().copy(lassoRect = false))
    }

    /** Opens the editor with the freeform lasso, or the rectangle (the lasso bar's setting, kept per device). */
    private fun open(rectangle: Boolean = false) {
        val store = CanvasPrefsStore(context)
        store.save(store.load().copy(lassoRect = rectangle))
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Lasso").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    private fun selected(): List<String>? {
        var ids: List<String>? = null
        compose.runOnUiThread { ids = controller.state.selection?.ids }
        return ids
    }

    /** How far down the stroke goes: low on the page, but on it (a phone has grey below the page). */
    private var low = 0.7f

    /** A stroke low on the page, then the lasso in hand. */
    private fun writeAndPickTheLasso(): String {
        var pageHeight = 0f
        compose.runOnUiThread { pageHeight = controller.scene.summary!!.height }
        low = touches.onPage(0.7f, pageHeight, margin = 0.1f)
        touches.drag(touches.at(0.4f, low), touches.at(0.6f, low), tool = MotionEvent.TOOL_TYPE_STYLUS)
        var id = ""
        compose.runOnUiThread { id = controller.scene.strokes().last().id }
        compose.onNodeWithTag("tool-Lasso").performClick()
        compose.waitForIdle()
        return id
    }

    @Test
    fun aLoopShowsTheBoxAndTheMenu() {
        open()
        val stroke = writeAndPickTheLasso()
        // An oval around the stroke.
        val (cx, cy) = touches.at(0.5f, low)
        val (rx, _) = touches.at(0.68f, low)
        val (_, ry) = touches.at(0.5f, low + 0.06f)
        val loop = (0..40).map { k ->
            val a = 2 * Math.PI * k / 40
            (cx + (rx - cx) * cos(a)).toFloat() to (cy + (ry - cy) * sin(a)).toFloat()
        }
        touches.trace(loop)
        assertEquals("the loop did not select the stroke", listOf(stroke), selected())
        compose.onNodeWithTag("selectionBar").assertExists()
        compose.onNodeWithTag("selectionCount").assertExists()
    }

    @Test
    fun theRectangleSelectsWithAStraightDrag() {
        open(rectangle = true)
        val stroke = writeAndPickTheLasso()
        // Corner to corner around the stroke.
        touches.drag(touches.at(0.35f, low - 0.05f), touches.at(0.65f, low + 0.05f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        assertEquals("the rectangle did not select the stroke", listOf(stroke), selected())
        compose.onNodeWithTag("selectionBar").assertExists()
    }

    @Test
    fun aStraightDragWithTheFreeformLassoSelectsNothing() {
        open()
        writeAndPickTheLasso()
        touches.drag(touches.at(0.35f, low - 0.05f), touches.at(0.65f, low + 0.05f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        assertNull(selected())
    }
}
