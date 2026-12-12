// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.markdown.EditorMode
import org.inkstead.app.ui.AppFrame
import org.inkstead.app.ui.AppLayout
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.WidthClass
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The Markdown editor behind LumenFlags.markdown, at compact and tablet widths with the stub core: on, the Lumen title bar, the
 * empty note, the docked formatting bar with Hide keyboard and the properties card; off, the editor as it was.
 */
@RunWith(AndroidJUnit4::class)
class LumenMarkdownEditorTest {
    @get:Rule
    val compose = createComposeRule()

    private val version = CoreBridge.Version("9.9.9", isNative = true)

    private fun open(settings: AppSettings) {
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme { AppFrame(AppLayout.BottomBar) { version } }
            }
        }
        waitForTag("notesHome")
    }

    private fun lumenOn(mode: EditorMode = EditorMode.Simple) = AppSettings.inMemory().also {
        it.lumen.set(LumenArea.Markdown, true)
        it.editorModes.deviceDefault = mode
    }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    private fun gone(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isEmpty()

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
    fun flagOnShowsTheLumenBarAndTheEmptyNote() {
        open(lumenOn())
        newNote("Waves")
        waitForTag("lumenNoteBar")
        compose.onNodeWithTag("noteTitle").assertTextContains("Waves")
        // The line under the title: where the note is and the open view.
        compose.onNodeWithTag("noteFolder").assertTextContains("Live", substring = true)
        compose.onNodeWithTag("lumenEmptyNote").assertIsDisplayed()
        // Simple has no templates; Start writing puts the caret in the note.
        assertTrue(gone("lumenUseTemplate"))
        compose.onNodeWithTag("lumenStartWriting").performClick()
        compose.onNodeWithTag("noteText").performTextReplacement("# Waves\nThe tide turns at six.")
        compose.waitUntil(5_000) { gone("lumenEmptyNote") }
        // The Simple bar keeps its buttons and ends with Hide keyboard.
        waitForTag("simpleBar")
        compose.onNodeWithTag("simpleBold").assertIsDisplayed()
        compose.onNodeWithTag("fmtHideKeyboard").performClick()
        compose.onNodeWithTag("simpleBar").assertIsDisplayed()
        compose.onNodeWithTag("simpleLink").assertIsDisplayed()
    }

    @Test
    fun flagOnDrawsThePropertiesAsACardInAdvanced() {
        open(lumenOn(EditorMode.Advanced))
        newNote("Thesis")
        waitForTag("lumenNoteBar")
        // A tap in the note brings the formatting bar.
        compose.onNodeWithTag("lumenStartWriting").performClick()
        compose.onNodeWithTag("lumenUseTemplate").assertExists()
        compose.onNodeWithTag("noteText").performTextReplacement("---\nstatus: Draft\ntags: [thesis, outline]\n---\n# Thesis\nChapters.")
        waitForTag("lumenProperties")
        compose.onNodeWithTag("propertyTag-thesis").assertExists()
        compose.onNodeWithTag("lumenAddProperty").assertExists()
        waitForTag("formattingBar")
        val editor = compose.onNodeWithTag("markdownEditor").fetchSemanticsNode()
        val width = with(compose.density) { editor.size.width.toDp() }
        listOf("fmtBullets", "fmtTask", "fmtLink", "fmtMore", "fmtHideKeyboard").forEach {
            compose.onNodeWithTag(it).assertIsDisplayed()
        }
        if (WidthClass.of(width).isCompact) {
            assertTrue(gone("fmtStrike"))
            compose.onNodeWithTag("fmtMore").performClick()
            waitForTag("fmtMoreSheet")
            compose.onNodeWithTag("fmtStrike").assertTextContains("Strikethrough")
            listOf("fmtCode", "fmtQuote", "fmtWebLink", "fmtNumbers", "insertTable").forEach { compose.onNodeWithTag(it).assertExists() }
            compose.onNodeWithTag("fmtCode").performClick()
            compose.waitUntil(5_000) { gone("fmtMoreSheet") }
            compose.onNodeWithTag("noteMore").performClick()
        } else {
            // Wide editors expose formatting and the outline directly on their bars.
            listOf("fmtStrike", "fmtHighlight", "fmtCode", "fmtQuote").forEach {
                compose.onNodeWithTag(it).assertIsDisplayed()
            }
            compose.onNodeWithTag("fmtCode").performClick()
            compose.onNodeWithTag("fmtMore").performClick()
            waitForTag("fmtMoreSheet")
            compose.onNodeWithTag("insertTable").assertExists()
            compose.onNodeWithTag("fmtNumbers").performClick()
            compose.waitUntil(5_000) { gone("fmtMoreSheet") }
            compose.onNodeWithTag("toggleOutline").assertIsDisplayed()
        }
        compose.onNodeWithTag("toggleOutline").performClick()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("outlineItem", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        // A heading jumps the caret there and closes the sheet.
        compose.onAllNodesWithTag("outlineItem", useUnmergedTree = true)[0].performClick()
        compose.waitUntil(5_000) { gone("outline") }
        // Add property opens Note info at its Info tab.
        compose.onNodeWithTag("lumenAddProperty").performClick()
        waitForTag("infoPanel")
    }

    @Test
    fun flagOffKeepsTheClassicEditor() {
        val settings = AppSettings.inMemory().also { it.editorModes.deviceDefault = EditorMode.Advanced }
        open(settings)
        newNote("Waves")
        waitForTag("noteTitle")
        assertTrue(gone("lumenNoteBar"))
        assertTrue(gone("lumenEmptyNote"))
        compose.onNodeWithTag("noteText").performTextReplacement("---\nstatus: Draft\n---\n# Waves\nTide.")
        // The classic chip line: its status chip, and no Lumen card.
        waitForTag("statusChip")
        assertTrue(gone("lumenProperties"))
        waitForTag("formattingBar")
        assertTrue(gone("fmtStrike"))
        assertTrue(gone("fmtHideKeyboard"))
    }
}
