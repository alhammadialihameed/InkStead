// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.SystemClock
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** The page flow on a tablet (PAG-09, #198, #199): pages below each other, or one at a time. */
@RunWith(AndroidJUnit4::class)
class PageFlowTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private val touches by lazy { SurfaceTouches(compose) }

    @Before
    fun setUp() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        org.inkstead.app.ui.AppSettings.prefs(context).edit().remove(org.inkstead.app.ui.AppSettings.KEY_FINGER).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Flow").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
            controller.addPage("lined")
            controller.addPage("lined")
            controller.goToPage(0)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    private fun page(): Int {
        var k = -1
        compose.runOnUiThread { k = controller.state.currentIndex }
        return k
    }

    private fun strokes(): Int {
        var n = 0
        compose.runOnUiThread { n = controller.scene.size }
        return n
    }

    @Test
    fun scrollingOnAndComingToRestOpensTheNextPage() {
        val ink = strokes()
        touches.drag(touches.at(0.5f, 0.7f), touches.at(0.5f, 0.2f))
        // The page number shows while the flow moves (PAG-09).
        compose.onNodeWithTag("flowPageNumber").assertExists()
        for (attempt in 1..10) {
            if (page() == 1) break
            touches.drag(touches.at(0.5f, 0.7f), touches.at(0.5f, 0.2f))
            SystemClock.sleep(200)
        }
        assertEquals("the view did not go on to the next page", 1, page())
        // The scroll drew nothing on either page.
        compose.runOnUiThread { assertEquals(ink, controller.scene.size) }
    }

    @Test
    fun thePenWritesOnThePageBelowAndThatPageOpens() {
        // The bottom of page 1 in the middle of the view, page 2 below it.
        compose.runOnUiThread {
            val p = controller.state.currentPage
            touches.surface().centreOn(p.width / 2, p.height - 40f)
        }
        compose.waitForIdle()
        val next = strokes()
        touches.drag(touches.at(0.3f, 0.75f), touches.at(0.5f, 0.75f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        assertEquals("the page below did not open", 1, page())
        var after = 0
        compose.runOnUiThread { after = controller.scene.size }
        // Page 2 has the stub's shape, and now the stroke.
        assertEquals(next + 1, after)
    }

    @Test
    fun sideBySideASwipeTurnsThePageInTheReadingDirection() {
        compose.runOnUiThread { controller.setFlowDirection(FlowDirection.Horizontal) }
        compose.waitForIdle()
        val ink = strokes()
        touches.drag(touches.at(0.8f, 0.5f), touches.at(0.3f, 0.5f), steps = 8, stepMs = 10, rest = false)
        SystemClock.sleep(600)
        compose.waitForIdle()
        assertEquals("a swipe to the left did not turn to the next page", 1, page())
        // It rests on the page: whole and centred.
        compose.runOnUiThread {
            val t = touches.surface().currentTransform
            val p = controller.state.currentPage
            assertEquals((touches.surface().width - p.width * t.scale) / 2, t.offsetX, 2f)
        }
        touches.drag(touches.at(0.2f, 0.5f), touches.at(0.7f, 0.5f), steps = 8, stepMs = 10, rest = false)
        SystemClock.sleep(600)
        compose.waitForIdle()
        assertEquals("a swipe to the right did not turn back", 0, page())
        compose.runOnUiThread { assertEquals(ink, controller.scene.size) }
        // An Arabic notebook: the next page is on the left, so a swipe to the right turns to it.
        compose.runOnUiThread { controller.setRightToLeft(true) }
        compose.waitForIdle()
        touches.drag(touches.at(0.2f, 0.5f), touches.at(0.7f, 0.5f), steps = 8, stepMs = 10, rest = false)
        SystemClock.sleep(600)
        compose.waitForIdle()
        assertEquals("right to left: a swipe to the right did not turn to the next page", 1, page())
    }
}
