// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.lumen.LumenTestTheme
import org.junit.Assert.assertEquals
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Select in the tablet library (#313, design f1 "Select"): Select in the toolbar, the count with
 * Select all and Done, checks on the covers, and Move and Delete for all the picked items at once.
 * On the stub core, so every test starts with an empty library.
 */
@RunWith(AndroidJUnit4::class)
class LibrarySelectTest {

    @get:Rule
    val compose = createComposeRule()

    private val version = CoreBridge.Version("9.9.9", isNative = true)

    @Before
    fun tablet() {
        assumeTrue("the sidebar layout needs an expanded window ($TestWindow)", TestWindow.layout == AppLayout.Sidebar)
        compose.setContent { LumenTestTheme { AppFrame(AppLayout.Sidebar) { version } } }
        waitForTag("library")
        // All notes lists notes only (flow 1), so the folders to pick are made in a folder of their own.
        newFolder("Class", backTo = null)
        listOf("Alpha", "Beta", "Gamma").forEach { newFolder(it, backTo = "Class") }
    }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    private fun waitGone(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isEmpty()
    }

    /** Makes the folder [name] where the library is, which opens it; then back up to [backTo] unless null. */
    private fun newFolder(name: String, backTo: String?) {
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Folder").performClick()
        waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement(name)
        compose.onNodeWithTag("nameConfirm").performClick()
        if (backTo != null) compose.leaveNewFolder(name, backTo) else compose.waitForFolder(name)
    }

    private fun count() = compose.onNodeWithTag("selectCount")

    @Test
    fun selectPicksItemsAndDoneEndsIt() {
        compose.onNodeWithTag("selectButton").performClick()
        waitForTag("selectToolbar")
        count().assertTextEquals("0 selected")
        // Nothing picked: the actions wait.
        compose.onNodeWithTag("selectMove").assertIsNotEnabled()
        compose.onNodeWithTag("selectDelete").assertIsNotEnabled()
        assertEquals(3, compose.onAllNodesWithTag("selectCheck-off", useUnmergedTree = true).fetchSemanticsNodes().size)

        compose.onNodeWithTag("item-Alpha").performClick()
        compose.onNodeWithTag("item-Beta").performClick()
        count().assertTextEquals("2 selected")
        assertEquals(2, compose.onAllNodesWithTag("selectCheck-on", useUnmergedTree = true).fetchSemanticsNodes().size)
        // A second tap unpicks.
        compose.onNodeWithTag("item-Beta").performClick()
        count().assertTextEquals("1 selected")

        compose.onNodeWithTag("selectAll").performClick()
        count().assertTextEquals("3 selected")

        compose.onNodeWithTag("selectDone").performClick()
        waitGone("selectToolbar")
        waitGone("selectionBar")
        compose.onNodeWithTag("selectButton").assertIsDisplayed()
    }

    @Test
    fun moveTakesEveryPickedItem() {
        compose.onNodeWithTag("selectButton").performClick()
        waitForTag("selectToolbar")
        compose.onNodeWithTag("item-Alpha").performClick()
        compose.onNodeWithTag("item-Beta").performClick()
        compose.onNodeWithTag("selectMove").performClick()
        waitForTag("moveList")
        compose.onNodeWithText("Move 2 items").assertIsDisplayed()
        // The picked folders are not offered as a destination.
        compose.onNode(hasText("Gamma") and hasAnyAncestor(hasTestTag("moveList"))).performClick()
        compose.onNodeWithTag("moveHere").performClick()
        waitGone("item-Alpha")
        waitGone("item-Beta")
        waitGone("selectToolbar")
        compose.onNodeWithTag("item-Gamma").assertIsDisplayed()
    }

    @Test
    fun deleteTrashesThePickedItemsWithUndo() {
        compose.onNodeWithTag("selectButton").performClick()
        waitForTag("selectToolbar")
        compose.onNodeWithTag("item-Alpha").performClick()
        compose.onNodeWithTag("item-Gamma").performClick()
        compose.onNodeWithTag("selectDelete").performClick()
        waitGone("item-Alpha")
        waitGone("item-Gamma")
        compose.onNodeWithText("2 items moved to Trash").assertIsDisplayed()
        // Delete ends Select (flow 1, `f1_deleted`).
        waitGone("selectToolbar")

        compose.onNodeWithText("Undo").performClick()
        waitForTag("item-Alpha")
        waitForTag("item-Gamma")
    }
}
