// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The tablet editor's title bar and tray as `e2-write` draws them (#252): back, Pages, the title, Draw
 * with finger, Undo and Redo, the insert group, Share and More; Find, Info, the transcript, read
 * mode and the guides live in More and More tools. The tray has the six pens and tools and More tools.
 */
@RunWith(AndroidJUnit4::class)
class EditorBarTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun theTabletBarAndTrayFollowTheDesign() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        assumeTrue("the tablet bar", context.resources.configuration.screenWidthDp >= 600)
        TouchTestSettings.reset(context)
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Bar").id)
        lateinit var controller: EditorController
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
        fun has(tag: String) = compose.onAllNodes(hasTestTag(tag)).fetchSemanticsNodes().isNotEmpty()
        for (tag in listOf("notebookBack", "togglePanel", "notebookTitle", "undo", "redo", "shareNotebook", "more")) {
            assertTrue("$tag is not in the bar", has(tag))
        }
        for (tag in listOf("findButton", "notebookInfo", "transcriptButton", "readMode", "guides")) {
            assertTrue("$tag is still in the bar", !has(tag))
        }
        if (compose.hasPhoneToolbar()) {
            // A phone (A6): the pen in hand, the width and More tools in the docked toolbar.
            for (tag in listOf("phonePen", "phoneWidth", "tool-More")) assertTrue("$tag is not in the toolbar", has(tag))
        } else {
            for (tool in listOf("Ballpoint", "Fountain", "Pencil", "Highlighter", "Eraser", "Lasso")) {
                assertTrue("$tool is not in the tray", has("tool-$tool"))
            }
            for (tool in listOf("Shapes", "Text", "Tape", "Laser")) {
                assertTrue("$tool is still in the tray", !has("tool-$tool"))
            }
            assertTrue("no More tools in the tray", has("tool-More"))
        }
    }
}
