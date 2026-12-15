// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.lumen.LumenTestTheme
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The phone's Notes home (#255, Phase 4 flow 1, design `f1_library_phone`): Search in the top bar,
 * "Notes" with the sync chip, the places with counts, the folders, and New in the FAB menu;
 * Settings is on Today's bar. The phone layout is composed at any window width, so this runs on
 * the tablet emulator too.
 */
@RunWith(AndroidJUnit4::class)
class NotesHomeTest {

    @get:Rule
    val compose = createComposeRule()

    private val version = CoreBridge.Version("9.9.9", isNative = true)

    @Before
    fun phone() {
        compose.setContent { LumenTestTheme { AppFrame(AppLayout.BottomBar) { version } } }
        waitForTag("notesHome")
    }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    @Test
    fun homeShowsTheDrawnParts() {
        listOf("homeSearch", "homeSync", "home-recent", "home-pinned", "home-allNotes", "home-tags", "home-trash").forEach {
            compose.onNodeWithTag(it).performScrollTo().assertIsDisplayed()
        }
        // The FAB floats over the list.
        compose.onNodeWithTag("newButton").assertIsDisplayed()
        compose.onNodeWithText("Folders").performScrollTo().assertIsDisplayed()
        // The home draws its own bar with no Back, Settings is not on it, and there is no drawer (decision P8 A).
        assertTrue(compose.onAllNodesWithTag("placeBack").fetchSemanticsNodes().isEmpty())
        assertTrue(compose.onAllNodesWithTag("todaySettings").fetchSemanticsNodes().isEmpty())
        assertTrue(compose.onAllNodesWithTag("openDrawer").fetchSemanticsNodes().isEmpty())
    }

    @Test
    fun settingsIsOnTodaysBar() {
        // Today is also the title of the Today screen, so tap it inside the bar.
        compose.onNode(hasText("Today") and hasAnyAncestor(hasTestTag("bottomBar")), useUnmergedTree = true).performClick()
        waitForTag("todaySettings")
        compose.onNodeWithTag("todaySettings").assertIsDisplayed()
    }

    @Test
    fun aRowOpensItsPlaceAndBackReturnsHome() {
        compose.onNodeWithTag("home-allNotes").performClick()
        waitForTag("library")
        compose.onNodeWithTag("placeBack").performClick()
        waitForTag("notesHome")

        compose.onNodeWithTag("homeSearch").performClick()
        waitForTag("searchBack")
        compose.onNodeWithTag("searchBack").performClick()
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
        // Create opens the new, empty folder (flow 1), and Back from a top-level folder is the home.
        compose.waitUntil(5_000) { compose.onAllNodesWithText("New in this folder").fetchSemanticsNodes().isNotEmpty() }

        compose.onNodeWithTag("placeBack").performClick()
        waitForTag("homeFolder-Physics")
        compose.onNodeWithTag("homeFolder-Physics").performScrollTo().performClick()
        waitForTag("library")
    }
}
