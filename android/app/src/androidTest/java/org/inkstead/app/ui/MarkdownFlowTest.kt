// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.assertTextEquals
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
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Phase 4, flow 3 (Markdown) on the phone frame: a new note opens in Advanced by default under Lumen and can switch to
 * Simple from More, Note info has a Links tab, and More renames the note (with the links toast) and moves it to the
 * trash (with Undo in the library). On the stub core, so every test starts with an empty library.
 */
@RunWith(AndroidJUnit4::class)
class MarkdownFlowTest {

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

    /** A new note from All notes' FAB, open in the editor. */
    private fun newNote(name: String) {
        compose.onNodeWithTag("home-allNotes").performClick()
        waitForTag("library")
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Note").performClick()
        waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement(name)
        compose.onNodeWithTag("nameConfirm").performClick()
        waitForTag("markdownEditor")
    }

    @Test
    fun aNewNoteOpensInAdvanced() {
        newNote("Waves")
        waitForTag("formattingBar")
        compose.onNodeWithTag("viewMode").assertExists()
        compose.onNodeWithTag("simpleBold").assertDoesNotExist()
        // More names the editor and offers the other one.
        compose.onNodeWithTag("noteMore").performClick()
        waitForTag("editorMode")
        compose.onNodeWithText("Editor: Advanced").assertExists()
    }

    @Test
    fun explicitSimpleChoiceShowsTheSimpleBar() {
        newNote("Waves")
        waitForTag("formattingBar")
        compose.onNodeWithTag("noteMore").performClick()
        waitForTag("editorMode")
        compose.onNodeWithTag("editorMode").performScrollTo().performClick()
        waitForTag("editorModeSheet")
        compose.onNode(hasText("Simple") and hasAnyAncestor(hasTestTag("editorModeCards"))).performScrollTo().performClick()
        compose.onNodeWithTag("editorModeDone").performScrollTo().performClick()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("editorModeSheet").fetchSemanticsNodes().isEmpty() }
        waitForTag("simpleBold")
        compose.onNodeWithTag("formattingBar").assertDoesNotExist()
        compose.onNodeWithTag("viewMode").assertDoesNotExist()
        compose.onNodeWithTag("noteMore").performClick()
        waitForTag("editorMode")
        compose.onNodeWithText("Editor: Simple").assertExists()
    }

    @Test
    fun noteInfoHasALinksTab() {
        newNote("Waves")
        compose.onNodeWithTag("toggleInfo").performClick()
        waitForTag("infoTab-Links")
        compose.onNodeWithTag("infoTab-Links").performClick()
        waitForTag("linksEmpty")
        compose.onNodeWithText("No links yet").assertExists()
    }

    @Test
    fun renameFromMoreSaysSoAndKeepsTheNoteOpen() {
        newNote("Waves")
        compose.onNodeWithTag("noteMore").performClick()
        waitForTag("noteRename")
        compose.onNodeWithTag("noteRename").performScrollTo().performClick()
        waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement("Tides")
        compose.onNodeWithTag("nameConfirm").performClick()
        waitForText("Renamed.")
        compose.waitUntil(5_000) {
            runCatching { compose.onNodeWithTag("noteTitle").assertTextEquals("Tides"); true }.getOrDefault(false)
        }
    }

    @Test
    fun moveToTrashClosesTheNoteAndUndoBringsItBack() {
        newNote("Waves")
        compose.onNodeWithTag("noteMore").performClick()
        waitForTag("noteTrash")
        compose.onNodeWithTag("noteTrash").performScrollTo().performClick()
        waitForText("moved to Trash")
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("markdownEditor").fetchSemanticsNodes().isEmpty() }
        compose.onNodeWithText("Undo").performClick()
        waitForTag("item-Waves")
    }
}
