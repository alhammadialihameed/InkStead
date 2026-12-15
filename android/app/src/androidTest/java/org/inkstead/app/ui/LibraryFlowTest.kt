// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.lumen.LumenTestTheme
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Phase 4, flow 1 (Library) on the Android phone, walked as the design draws it: the empty library, a folder made
 * from the FAB that opens empty and goes back to the Notes home, All notes with notes and no folders, the count and
 * the sort menu (Sort by, the direction in the field's words, Grid or List), a tile's ··· menu, Move to Trash and Move
 * with Undo, and Recent when nothing was opened.
 * On the stub core, so every test starts with an empty library. The phone layout is composed at any window width.
 */
@RunWith(AndroidJUnit4::class)
class LibraryFlowTest {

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

    private fun waitForText(text: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithText(text, substring = true).fetchSemanticsNodes().isNotEmpty()
    }

    /** All notes with one note made from the FAB; the note opens, and Back leaves it. */
    private fun allNotesWithNote(name: String) {
        compose.onNodeWithTag("home-allNotes").performClick()
        waitForTag("library")
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Note").performClick()
        waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement(name)
        compose.onNodeWithTag("nameConfirm").performClick()
        waitForTag("noteBack")
        compose.onNodeWithTag("noteBack").performClick()
        waitForTag("item-$name")
    }

    @Test
    fun aFolderFromTheFabOpensEmptyAndBackIsTheNotesHome() {
        compose.onNodeWithTag("home-allNotes").performClick()
        waitForTag("library")
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Folder").performClick()
        waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement("Physics")
        compose.onNodeWithTag("nameConfirm").performClick()
        // `f1_folder_empty`: the line and New in this folder.
        waitForText("New in this folder")
        compose.onNodeWithText("Add a notebook, bring files in", substring = true).assertIsDisplayed()
        // A top-level folder goes back to the Notes home (`f1_a_pb_folder_phone`), which lists it.
        compose.onNodeWithTag("placeBack").performClick()
        waitForTag("notesHome")
        waitForTag("homeFolder-Physics")
    }

    @Test
    fun allNotesListsNotesNotFolders() {
        allNotesWithNote("Waves")
        compose.onNodeWithTag("placeBack").performClick()
        waitForTag("notesHome")
        // A folder from the home's FAB menu, made in All notes, opens; All notes still lists the note alone.
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Folder").performClick()
        waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement("Physics")
        compose.onNodeWithTag("nameConfirm").performClick()
        compose.leaveNewFolder("Physics")
        waitForTag("item-Waves")
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("item-Physics").fetchSemanticsNodes().isEmpty() }
    }

    @Test
    fun anEmptyLibrarySaysStartYourLibrary() {
        compose.onNodeWithTag("home-allNotes").performClick()
        waitForTag("emptyLibraryTitle")
        compose.onNodeWithText("Start your library").assertIsDisplayed()
        compose.onNodeWithText("Write something new, or bring what you already have.").assertIsDisplayed()
    }

    @Test
    fun theCountAndTheSortMenuAreAsDrawn() {
        allNotesWithNote("Physics")
        // A phone says "1 item"; a wider window "All notes" with the count.
        if (TestWindow.layout == AppLayout.BottomBar) compose.onNodeWithTag("shownHeader").assertTextEquals("1 item")

        compose.onNodeWithTag("sortButton").performClick()
        waitForTag("sortMenu")
        compose.onNodeWithText("Sort by").assertIsDisplayed()
        compose.onNodeWithTag("sort-Modified").performClick()
        // The sort button now reads "Date edited"; the direction says what it means for dates.
        compose.onNode(hasText("Newest first") and hasAnyAncestor(hasTestTag("sortMenu"))).assertIsDisplayed()
        compose.onNode(hasText("Oldest first") and hasAnyAncestor(hasTestTag("sortMenu"))).assertIsDisplayed()
        compose.onNodeWithTag("sort-Name").performClick()
        compose.onNode(hasText("A to Z") and hasAnyAncestor(hasTestTag("sortMenu"))).assertIsDisplayed()
        // Grid or List sits in the same menu.
        compose.onNodeWithTag("sortLayout-List").performClick()
        waitForTag("libraryList")
    }

    @Test
    fun aTilesMoreButtonOpensItsMenu() {
        allNotesWithNote("Physics")
        compose.onNodeWithTag("itemMore-Physics").performClick()
        waitForTag("menuTrash")
        compose.onNodeWithText("Move to…").assertIsDisplayed()
    }

    @Test
    fun movedToTrashComesBackWithUndo() {
        allNotesWithNote("Physics")
        compose.onNodeWithTag("item-Physics").performTouchInput { longClick() }
        compose.onNodeWithTag("menuTrash").performClick()
        // `f1_trashed`: "“Physics” moved to Trash" with Undo.
        waitForText("moved to Trash")
        compose.onNodeWithText("Undo").performClick()
        waitForTag("item-Physics")
    }

    @Test
    fun movedComesBackWithUndo() {
        allNotesWithNote("Waves")
        compose.onNodeWithTag("placeBack").performClick()
        waitForTag("notesHome")
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Folder").performClick()
        waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement("Physics")
        compose.onNodeWithTag("nameConfirm").performClick()
        compose.leaveNewFolder("Physics")
        // Move Waves into Physics: "“Waves” moved to Physics" with Undo for 10 s (Ali 2026-11-26).
        waitForTag("item-Waves")
        compose.onNodeWithTag("item-Waves").performTouchInput { longClick() }
        compose.onNodeWithText("Move to…").performClick()
        waitForTag("moveList")
        compose.onNode(hasText("Physics") and hasAnyAncestor(hasTestTag("moveList"))).performClick()
        compose.onNodeWithTag("moveHere").performClick()
        waitForText("moved to")
        compose.onNodeWithText("Undo").performClick()
        // Back where it was: Physics is empty again.
        compose.onNodeWithTag("placeBack").performClick()
        waitForTag("homeFolder-Physics")
        compose.onNodeWithTag("homeFolder-Physics").performClick()
        waitForText("New in this folder")
    }

    @Test
    fun recentWithNothingOpenedLeadsToAllNotes() {
        compose.onNodeWithTag("home-recent").performClick()
        waitForText("Nothing opened yet")
        compose.onNodeWithText("Notebooks, notes and PDFs you open show up here", substring = true).assertIsDisplayed()
        compose.onNodeWithText("Go to All notes").performClick()
        waitForTag("library")
    }

}
