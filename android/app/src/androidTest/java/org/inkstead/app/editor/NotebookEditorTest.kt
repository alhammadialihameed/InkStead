// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.SystemClock
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCore
import org.inkstead.app.ui.TestWindow
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class NotebookEditorTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController

    @Before
    fun setUp() {
        // Start as on a device where a pen was already used: fingers scroll, the pen writes.
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        TouchTestSettings.reset(context)
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Test").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) })
        }
        compose.setContent { LumenTestTheme { NotebookEditorScreen(controller, onBack = {}) } }
    }

    /** Sends a stylus stroke across the middle of the ink surface. */
    private fun drawWithStylus() {
        val bounds = compose.onNodeWithTag("inkSurface").fetchSemanticsNode().boundsInWindow
        val origin = IntArray(2).also { compose.activity.window.decorView.getLocationOnScreen(it) }
        val y = origin[1] + bounds.top + bounds.height / 3
        val x0 = origin[0] + bounds.left + bounds.width * 0.3f
        val x1 = origin[0] + bounds.left + bounds.width * 0.7f
        val props = arrayOf(MotionEvent.PointerProperties().apply { id = 0; toolType = MotionEvent.TOOL_TYPE_STYLUS })
        val down = SystemClock.uptimeMillis()
        fun send(action: Int, t: Long, x: Float) {
            val coords = arrayOf(MotionEvent.PointerCoords().apply { this.x = x; this.y = y; pressure = 0.6f; size = 0.01f })
            val e = MotionEvent.obtain(down, t, action, 1, props, coords, 0, 0, 1f, 1f, 0, 0, android.view.InputDevice.SOURCE_STYLUS, 0)
            InstrumentationRegistry.getInstrumentation().sendPointerSync(e)
            e.recycle()
        }
        send(MotionEvent.ACTION_DOWN, down, x0)
        for (i in 1..20) send(MotionEvent.ACTION_MOVE, down + i * 8, x0 + (x1 - x0) * i / 20)
        send(MotionEvent.ACTION_UP, down + 168, x1)
        compose.waitForIdle()
    }

    @Test
    fun stylusStrokeIsAddedAndUndone() {
        compose.onNodeWithTag("lumen.tray").assertIsDisplayed()
        compose.onNodeWithTag("toolTray").assertIsDisplayed()
        compose.onNodeWithTag("undo").assertIsNotEnabled()
        drawWithStylus()
        compose.runOnUiThread { assertEquals(1, controller.scene.size) }
        compose.onNodeWithTag("undo").assertIsEnabled().performClick()
        compose.runOnUiThread { assertEquals(0, controller.scene.size) }
    }

    @Test
    fun addPageAndOpenThePagesPanel() {
        // Add page is in More, as in the flow 2 prototype.
        compose.onNodeWithTag("more").performClick()
        compose.onNodeWithTag("addPage").performClick()
        compose.onNodeWithTag("template-grid").performClick()
        compose.onNodeWithTag("templateConfirm").performClick()
        compose.runOnUiThread {
            assertEquals(2, controller.state.pages.size)
            assertEquals(1, controller.state.currentIndex)
            assertEquals("grid", controller.state.currentPage.template)
        }
        // Lumen places Pages in More on compact widths and directly in the top bar on wide widths.
        if (TestWindow.compact) {
            compose.onNodeWithTag("togglePanel").assertDoesNotExist()
            compose.onNodeWithTag("more").performClick()
            compose.onNodeWithTag("morePagesPanel").assertIsDisplayed().performClick()
        } else {
            compose.onNodeWithTag("togglePanel").assertIsDisplayed().performClick()
        }
        compose.onNodeWithTag("pagesPanel").assertIsDisplayed()
        compose.onNodeWithTag("pageThumb-0").assertIsDisplayed().assertIsNotSelected()
        compose.onNodeWithTag("pageThumb-1").assertIsDisplayed().assertIsSelected()
        compose.onNodeWithTag("panelAddPage").assertIsDisplayed()
        compose.onNodeWithTag("pageThumb-0").performClick()
        compose.waitForIdle()
        compose.runOnUiThread { assertEquals(0, controller.state.currentIndex) }
        compose.onNodeWithTag("pageThumb-0").assertIsSelected()
        compose.onNodeWithTag("pageThumb-1").assertIsNotSelected()
    }

    @Test
    fun tappingTheActivePenOpensThePenBox() {
        compose.tapTool("Ballpoint")
        compose.onNodeWithTag("penBox").assertIsDisplayed()
        compose.tapTool("Highlighter")
        compose.runOnUiThread { assertEquals("Highlighter", controller.state.tool.name) }
    }
}
