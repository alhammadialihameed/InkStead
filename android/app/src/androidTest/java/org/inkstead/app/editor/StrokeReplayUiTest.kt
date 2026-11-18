// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Replay strokes (#278, flow 2 `e2-replay`): More › Replay strokes swaps the tray for the replay bar,
 * whose buttons are 48 dp; speed cycles 1×, 2×; close brings the tray back. Phone and tablet.
 */
@RunWith(AndroidJUnit4::class)
class StrokeReplayUiTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun theBarReplacesTheTray() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Replay").id)
        val page = nb.openPage(nb.pages()[0].id)
        for (y in listOf(100f, 140f, 180f)) {
            page.addStroke(PenDefaults.defaultStyle(PenTool.Ballpoint), (0..20).map { InkPoint(50f + it * 5f, y, 0.5f, 1.2f, 0f, it * 8) })
        }
        page.save()
        lateinit var controller: EditorController
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
        compose.onNodeWithTag("more").performClick()
        compose.waitForIdle()
        if (compose.onAllNodes(hasTestTag("moreSheet")).fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("replayStrokes").performScrollTo()
        }
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag("replayStrokes").performClick()
        compose.mainClock.advanceTimeBy(500)
        val minPx = 48 * compose.activity.resources.displayMetrics.density - 1
        for (tag in listOf("replayPlay", "replaySpeed", "replayClose")) {
            val size = compose.onNodeWithTag(tag).fetchSemanticsNode().size
            assertTrue("$tag is $size px", size.width >= minPx && size.height >= minPx)
        }
        assertTrue("the tray is still there", compose.onAllNodes(hasTestTag("toolTray")).fetchSemanticsNodes().isEmpty())
        fun speed() = compose.onNodeWithTag("replaySpeed").fetchSemanticsNode().config.getOrNull(SemanticsProperties.StateDescription)
        assertEquals("1×", speed())
        compose.onNodeWithTag("replaySpeed").performClick()
        compose.mainClock.advanceTimeBy(100)
        assertEquals("2×", speed())
        compose.onNodeWithTag("replayClose").performClick()
        compose.mainClock.autoAdvance = true
        compose.waitForIdle()
        assertTrue("Close left the bar", compose.onAllNodes(hasTestTag("replayBar")).fetchSemanticsNodes().isEmpty())
        compose.onNodeWithTag("toolTray").fetchSemanticsNode()
    }
}
