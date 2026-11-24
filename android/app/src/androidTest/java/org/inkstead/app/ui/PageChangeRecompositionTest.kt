// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.EditorCompositions
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Scrolling through a notebook goes from page to page. Each page change wrote the page into the tab's saved place,
 * which was the workspace's Compose state the app around the editor reads (the phone emulator's trace of a scroll,
 * 24 November 2026; WorkspacePagesTest checks the state itself). The notebook's host must stay as it is.
 *
 * The editor screen itself ran again once per page change, because it read the editor's state as one value; the
 * open page now lives apart (PageScrollRecompositionTest). Here the Pages panel opens and closes between the page
 * changes on a phone, which the screen does show, so this test keeps its looser bound.
 */
@RunWith(AndroidJUnit4::class)
class PageChangeRecompositionTest {

    @get:Rule
    val compose = createComposeRule()

    private val version = CoreBridge.Version("9.9.9", isNative = true)

    private val phoneWidth get() =
        InstrumentationRegistry.getInstrumentation().targetContext.resources.configuration.screenWidthDp < 600

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = compose.waitUntil(5_000) { exists(tag) }

    @Test
    fun goingToAnotherPageDoesNotRebuildTheNotebooksHost() {
        compose.setContent { InksteadTheme { AppFrame(if (phoneWidth) AppLayout.BottomBar else AppLayout.Sidebar) { version } } }
        waitFor("newButton")
        compose.onNodeWithTag("newButton").performClick()
        waitFor("new-Notebook")
        compose.onNodeWithTag("new-Notebook").performClick()
        compose.waitForIdle()
        if (exists("nameConfirm")) compose.onNodeWithTag("nameConfirm").performClick()
        waitFor("notebookEditor")
        // Two more pages, then the Pages panel.
        repeat(2) {
            compose.onNodeWithTag("more").performClick()
            waitFor("addPage")
            compose.onNodeWithTag("addPage").performClick()
            waitFor("templateConfirm")
            compose.onNodeWithTag("templateConfirm").performClick()
            compose.waitForIdle()
        }
        if (!exists("pageThumb-0")) compose.onNodeWithTag("togglePanel").performClick()
        waitFor("pageThumb-0")
        compose.onNodeWithTag("pageThumb-0").performClick()
        compose.waitForIdle()
        // On a phone the panel covers the page and closes when a page opens; open it again for the next.
        if (!exists("pageThumb-1")) compose.onNodeWithTag("togglePanel").performClick()
        waitFor("pageThumb-1")

        val host = EditorCompositions.host
        val screen = EditorCompositions.screen
        compose.onNodeWithTag("pageThumb-1").performClick()
        compose.waitForIdle()
        if (!exists("pageThumb-2")) compose.onNodeWithTag("togglePanel").performClick()
        waitFor("pageThumb-2")
        compose.onNodeWithTag("pageThumb-2").performClick()
        compose.waitForIdle()

        assertEquals("the notebook's host was built again for 2 page changes", 0, EditorCompositions.host - host)
        // Today: once per page change (see above); it must not grow.
        val screens = EditorCompositions.screen - screen
        assertTrue("the editor screen ran $screens times for 2 page changes", screens <= 2)
    }
}
