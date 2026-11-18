// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The phone's Notes home (#255, Android design `aHome`): the search bar with Settings, "Notes"
 * with the sync chip, the places with counts, the folders, and New in the FAB menu. The phone
 * layout is composed at any window width, so this runs on the tablet emulator too.
 */
@RunWith(AndroidJUnit4::class)
class NotesHomeTest {

    @get:Rule
    val compose = createComposeRule()

    private val version = CoreBridge.Version("9.9.9", isNative = true)

    @Before
    fun phone() {
        compose.setContent { InksteadTheme { AppFrame(AppLayout.BottomBar) { version } } }
        waitForTag("notesHome")
    }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    @Test
    fun homeShowsTheDrawnParts() {
        listOf("homeSearch", "homeSettings", "homeSync", "home-recent", "home-pinned", "home-allNotes", "home-tags", "home-trash").forEach {
            compose.onNodeWithTag(it).performScrollTo().assertIsDisplayed()
        }
        // The FAB floats over the list.
        compose.onNodeWithTag("newButton").assertIsDisplayed()
        compose.onNodeWithText("Search notes").assertIsDisplayed()
        compose.onNodeWithText("Folders").performScrollTo().assertIsDisplayed()
        // The home draws its own search bar: no top app bar, and no drawer (decision P8 A).
        assertTrue(compose.onAllNodesWithTag("placeBack").fetchSemanticsNodes().isEmpty())
        assertTrue(compose.onAllNodesWithTag("openDrawer").fetchSemanticsNodes().isEmpty())
    }

    @Test
    fun aRowOpensItsPlaceAndBackReturnsHome() {
        compose.onNodeWithTag("home-allNotes").performClick()
        waitForTag("library")
        compose.onNodeWithTag("placeBack").performClick()
        waitForTag("notesHome")

        compose.onNodeWithTag("homeSearch").performClick()
        waitForTag("placeBack")
        compose.onNodeWithTag("placeBack").performClick()
        waitForTag("notesHome")
    }

    @Test
    fun theFabMenuListsNewAndClosesAgain() {
        compose.onNodeWithTag("newButton").performClick()
        waitForTag("homeNewMenu")
        listOf("new-Notebook", "new-Note", "new-Whiteboard", "new-More").forEach {
            compose.onNodeWithTag(it).assertIsDisplayed()
        }
        compose.onNodeWithTag("newButton").performClick()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("homeNewMenu").fetchSemanticsNodes().isEmpty() }
    }

    @Test
    fun noteFromTheFabMenuOpensTheMarkdownEditor() {
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Note").performClick()
        waitForTag("nameField")
        compose.onNodeWithTag("nameConfirm").performClick()
        waitForTag("markdownEditor")
    }

    @Test
    fun aFolderMadeFromMoreShowsOnTheHome() {
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-More").performClick()
        // More opens All notes with its full New menu.
        waitForTag("new-Folder")
        compose.onNodeWithTag("new-Folder").performClick()
        waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement("Physics")
        compose.onNodeWithTag("nameConfirm").performClick()
        waitForTag("item-Physics")

        compose.onNodeWithTag("placeBack").performClick()
        waitForTag("homeFolder-Physics")
        compose.onNodeWithTag("homeFolder-Physics").performScrollTo().performClick()
        waitForTag("library")
    }
}
