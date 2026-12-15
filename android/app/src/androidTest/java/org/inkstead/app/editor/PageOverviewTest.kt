// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The page overview (#278; PAG-08; flow 2 `e2-overview`, `e2-overview-select`): More › Page overview
 * shows every page; Select picks pages for the bar at the bottom, whose actions are 48 dp; deleted
 * pages wait at the end. Phone and tablet.
 */
@RunWith(AndroidJUnit4::class)
class PageOverviewTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController
    private lateinit var lib: org.inkstead.app.ink.InkLibraryHandle

    private fun open(beforeOverview: () -> Unit = {}) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        TouchTestSettings.reset(context)
        val core = StubCore()
        lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Overview").id)
        nb.addPage(1, "grid")
        nb.addPage(2, "dotted")
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { LumenTestTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
        beforeOverview()
        compose.onNodeWithTag("more").performClick()
        compose.waitForIdle()
        if (compose.onAllNodes(hasTestTag("moreSheet")).fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("pageOverview").performScrollTo()
        }
        compose.onNodeWithTag("pageOverview").performClick()
        compose.waitForIdle()
    }

    private fun page(i: Int) = compose.onNodeWithTag("overviewPage-$i")

    /** The window is phone-sized (under 600 dp): the overview bar's phone form (A4). */
    private val phone get() = compose.activity.resources.configuration.screenWidthDp < 600

    /** PAG-28: a turned page's thumbnail has the turned outline, at once and back again. */
    @Test
    fun aTurnedPageShowsItsTurnedOutline() {
        open()
        fun wide(i: Int) = page(i).fetchSemanticsNode().size.let { it.width > it.height }
        assertTrue(!wide(1))
        compose.onNodeWithTag("overviewSelect").performClick()
        page(1).performClick()
        // A phone has one Rotate, a quarter turn right each tap (A4); a tablet Rotate left and right.
        compose.onNodeWithTag(if (phone) "overviewRotate" else "overviewRotateRight").performClick()
        compose.waitForIdle()
        assertTrue("page 2 turned shows wide", wide(1))
        assertTrue("page 1 stays upright", !wide(0))
        if (phone) {
            compose.onNodeWithTag("overviewRotate").performClick()
            compose.waitForIdle()
            compose.onNodeWithTag("overviewRotate").performClick()
            compose.waitForIdle()
            compose.onNodeWithTag("overviewRotate").performClick()
        } else {
            compose.onNodeWithTag("overviewRotateLeft").performClick()
        }
        compose.waitForIdle()
        assertTrue("page 2 upright again", !wide(1))
    }

    @Test
    fun selectDuplicateAndDelete() {
        open()
        for (i in 0..2) page(i).fetchSemanticsNode()
        val minHeight = 48 * compose.activity.resources.displayMetrics.density - 1
        compose.onNodeWithTag("overviewSelect").performClick()
        page(0).performClick()
        page(1).performClick()
        compose.onNodeWithTag("overviewTitle", useUnmergedTree = true).assertTextEquals("2 selected")
        // On a phone Paper and Bookmark are under More (A4).
        val onBar = if (phone) listOf("overviewDuplicate", "overviewMoveTo", "overviewDelete", "overviewMore") else listOf("overviewDuplicate", "overviewPaper", "overviewBookmark", "overviewMoveTo", "overviewDelete")
        for (tag in onBar) {
            val node = compose.onNodeWithTag(tag).fetchSemanticsNode()
            val h = node.size.height
            assertTrue("$tag is $h px high (< 48 dp)", h >= minHeight)
            // On the screen, not cut off at its edge (a phone's bar ran off it, with Move to and Delete).
            assertTrue("$tag is off the screen: ${node.boundsInRoot}", node.boundsInRoot.height >= minHeight && node.boundsInRoot.width > 0f)
        }
        compose.onNodeWithTag("overviewDuplicate").performClick()
        compose.waitForIdle()
        assertEquals(5, controller.state.pages.size)

        // Each copy follows its page: delete the copies at 1 and 3.
        page(1).performClick()
        page(3).performClick()
        compose.onNodeWithTag("overviewDelete").performClick()
        compose.waitForIdle()
        assertEquals(3, controller.state.pages.size)
        assertEquals(2, controller.state.deletedPages.size)
        // The deleted pages are at the end of the overview, each with Restore (A3).
        compose.onNodeWithTag("overviewGrid").performScrollToNode(hasTestTag("overviewDeleted"))
        compose.onNodeWithTag("overviewDeleted").fetchSemanticsNode()
        compose.onNodeWithTag("overviewGrid").performScrollToNode(hasTestTag("restorePage-2"))

        compose.onNodeWithTag("overviewDone").performClick()
        compose.waitForIdle()
        assertTrue("Done did not close the overview", compose.onAllNodes(hasTestTag("overview")).fetchSemanticsNodes().isEmpty())
    }

    /** #287: Move to sends the chosen page to another notebook; the toast over the overview undoes it. */
    @Test
    fun moveToAnotherNotebookAndUndo() {
        open()
        val other = lib.createNotebook("Lab reports")
        compose.onNodeWithTag("overviewSelect").performClick()
        page(2).performClick()
        compose.onNodeWithTag("overviewMoveTo").performClick()
        compose.waitForIdle()
        compose.onNodeWithText("Lab reports").performClick()
        compose.mainClock.autoAdvance = false
        compose.mainClock.advanceTimeBy(500)
        assertEquals(2, controller.state.pages.size)
        assertEquals("the page went to the other notebook", 2, lib.openNotebook(other.id).pages().size)
        compose.onNodeWithTag("overviewToastAction").performClick()
        compose.mainClock.autoAdvance = true
        compose.waitForIdle()
        assertEquals(3, controller.state.pages.size)
        assertEquals(1, lib.openNotebook(other.id).pages().size)
    }

    /**
     * A scroll changes only the open page, which the editor keeps apart from the rest of its state (#570): the
     * overview must still mark the page that is open, not the one the notebook opened on.
     */
    @Test
    fun theOverviewMarksThePageAScrollWentTo() {
        open { compose.runOnUiThread { controller.goToPage(2) }; compose.waitForIdle() }
        fun current(i: Int) = page(i).fetchSemanticsNode().config.getOrNull(androidx.compose.ui.semantics.SemanticsProperties.Selected) == true
        assertTrue("the overview marks page 1, not the open page 3", current(2) && !current(0))
    }

    @Test
    fun tappingAPageOpensIt() {
        open()
        page(2).performClick()
        compose.waitForIdle()
        assertEquals(2, controller.state.currentIndex)
        assertTrue(compose.onAllNodes(hasTestTag("overview")).fetchSemanticsNodes().isEmpty())
    }
}
