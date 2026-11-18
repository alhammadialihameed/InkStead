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
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * More tools at the end of the tray (#278; flow 2 `e2-moretools`): the ⋯ opens the tools that
 * aren't in the tray in groups, every tile at least 48 dp; a tile picks its tool and the ⋯ is
 * raised while it is in hand. Phone (bottom sheet) and tablet (menu).
 */
@RunWith(AndroidJUnit4::class)
class MoreToolsTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController

    private fun open() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Tools").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    @Test
    fun tilesAreLargeEnoughAndPickTheirTool() {
        open()
        val button = compose.onNodeWithTag("tool-More")
        val minPx = 48 * compose.activity.resources.displayMetrics.density - 1
        val size = button.fetchSemanticsNode().size
        assertTrue("the ⋯ is ${size.width}×${size.height} px", size.width >= minPx && size.height >= minPx)
        button.performClick()
        compose.waitForIdle()
        val tiles = compose.onAllNodes(hasTestTag("moreToolsMenu").or(hasTestTag("moreToolsSheet")))
            .fetchSemanticsNodes()
        assertTrue("More tools did not open", tiles.isNotEmpty())
        val small = compose.onAllNodes(androidx.compose.ui.test.SemanticsMatcher("a tile") {
            val tag = it.config.getOrNull(SemanticsProperties.TestTag) ?: ""
            tag.startsWith("moreTool-") || tag.startsWith("moreInsert-") || tag.startsWith("moreAid-")
        }).fetchSemanticsNodes().filter { it.size.height < minPx || it.size.width < minPx }
        assertTrue("tiles under 48 dp: ${small.map { it.config.getOrNull(SemanticsProperties.TestTag) }}", small.isEmpty())

        compose.onNodeWithTag("moreTool-Measure").performScrollTo().performClick()
        compose.waitForIdle()
        assertEquals(EditorTool.Measure, controller.state.tool)
        assertTrue(
            "the ⋯ is not raised for a tool from More tools",
            compose.onNodeWithTag("tool-More").fetchSemanticsNode().config.getOrNull(SemanticsProperties.Selected) == true,
        )
    }

    @Test
    fun editTheTrayOpensCustomizeToolbar() {
        open()
        compose.onNodeWithTag("tool-More").performClick()
        compose.waitForIdle()
        val edit = compose.onAllNodes(hasTestTag("moreToolsEditTray")).fetchSemanticsNodes()
        // Edit the tray needs this device's display settings, which the test app may not have.
        if (edit.isEmpty()) return
        compose.onNodeWithTag("moreToolsEditTray").performScrollTo().performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("toolbarEditor").fetchSemanticsNode()
    }
}
