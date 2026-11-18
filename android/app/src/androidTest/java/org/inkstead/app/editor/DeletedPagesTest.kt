// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.activity.ComponentActivity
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
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Delete page with Undo and Deleted pages (#274; PAG-08; docs/spec/tools/note-menu.md T6): Delete
 * page asks nothing, the snackbar's Undo brings the page back in its place, and a deleted page waits
 * under Deleted pages at the end of the Pages panel until Restore. Phone and tablet.
 */
@RunWith(AndroidJUnit4::class)
class DeletedPagesTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController

    private fun open() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Deleted").id)
        nb.addPage(1, "grid")
        nb.addPage(2, "dotted")
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    private val isPhone get() = compose.onAllNodes(hasTestTag("moreSheet")).fetchSemanticsNodes().isNotEmpty()

    private fun deleteFromMore() {
        compose.onNodeWithTag("more").performClick()
        compose.waitForIdle()
        if (isPhone) compose.onNodeWithTag("deletePage").performScrollTo()
        // The toast holds 4 s; stop the clock so the test sees it.
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag("deletePage").performClick()
        compose.mainClock.advanceTimeBy(1_000)
    }

    @Test
    fun undoBringsTheDeletedPageBackInItsPlace() {
        open()
        compose.runOnUiThread { controller.goToPage(1) }
        compose.waitForIdle()
        val middle = controller.state.pages[1].id
        deleteFromMore()
        assertEquals(2, controller.state.pages.size)
        compose.onNodeWithTag("toastAction").performClick()
        compose.mainClock.autoAdvance = true
        compose.waitForIdle()
        assertEquals(3, controller.state.pages.size)
        assertEquals(middle, controller.state.pages[1].id)
        assertEquals("the restored page is not open", middle, controller.state.currentPage.id)
        assertTrue(controller.state.deletedPages.isEmpty())
    }

    @Test
    fun deletedPagesRestoresAPage() {
        open()
        val first = controller.state.pages[0].id
        deleteFromMore()
        compose.mainClock.autoAdvance = true
        compose.waitForIdle()
        assertEquals(1, controller.state.deletedPages.size)
        compose.onNodeWithTag("togglePanel").performClick()
        compose.waitForIdle()
        val row = compose.onNodeWithTag("deletedPages")
        val minHeight = 48 * compose.activity.resources.displayMetrics.density - 1
        assertTrue("the Deleted pages row is under 48 dp", row.fetchSemanticsNode().size.height >= minHeight)
        row.performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("restorePage-1").performClick()
        compose.waitForIdle()
        assertEquals(3, controller.state.pages.size)
        assertEquals(first, controller.state.pages[0].id)
        assertTrue(controller.state.deletedPages.isEmpty())
        assertTrue(
            "Deleted pages still shows",
            compose.onAllNodes(hasTestTag("deletedPages")).fetchSemanticsNodes().isEmpty(),
        )
    }
}
