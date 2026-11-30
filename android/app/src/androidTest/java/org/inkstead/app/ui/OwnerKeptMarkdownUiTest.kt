// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.knowledge.KnowledgeNewFlow
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.library.SortOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Flow 3's owner-kept rows in the Markdown editor, each used once on the stub library: Embed a note or file, a
 * Foldable callout, Save as a template, the template gallery's built-ins and Start blank, the graph's kind filters,
 * Present's split question, File gone with Save again, and a code block's options.
 */
@RunWith(AndroidJUnit4::class)
class OwnerKeptMarkdownUiTest {
    @get:Rule
    val compose = createComposeRule()

    private val repository = InkRepository.inMemory()

    @Before
    fun start() {
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides repository) {
                InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun noteText(): String =
        compose.onAllNodesWithTag("noteText").fetchSemanticsNodes().firstOrNull()?.config?.getOrNull(SemanticsProperties.EditableText)?.text.orEmpty()

    /** A new note named [name], open, in the Advanced editor (the Insert menu is there). */
    private fun newNote(name: String, advanced: Boolean = true) {
        if (exists("bottomBar")) compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        compose.openAllNotes()
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Note").performClick()
        compose.waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement(name)
        compose.onNodeWithTag("nameConfirm").performClick()
        compose.waitForTag("markdownEditor")
        compose.waitOrSay("simpleBar or formattingBar") { exists("simpleBar") || exists("formattingBar") }
        if (advanced && !exists("formattingBar")) {
            compose.onNodeWithTag("noteMore").performClick()
            compose.waitForTag("editorMode")
            compose.onNodeWithTag("editorMode").performClick()
            compose.waitForTag("editorModeSheet")
            compose.onNode(hasText(text(R.string.md_mode_advanced)) and hasAnyAncestor(hasTestTag("editorModeCards"))).performClick()
            compose.onNodeWithTag("editorModeDone").performClick()
            compose.waitForTag("formattingBar")
        }
    }

    private fun insert(item: String) {
        compose.onNodeWithTag("insertMenu").performClick()
        compose.waitForTag(item)
        compose.onNodeWithTag(item).performClick()
    }

    @Test
    fun embedANoteOrFile() {
        newNote("Waves")
        insert("menuEmbed")
        compose.waitForTag("embedPicker")
        compose.waitOrSay("a note to embed") { exists("embed-Waves") }
        compose.onNodeWithTag("embed-Waves").performClick()
        compose.waitOrSay("the embed written") { noteText().contains("![[Waves]]") }
    }

    @Test
    fun aFoldableCallout() {
        newNote("Tides")
        insert("menuCallout")
        compose.waitForTag("calloutFoldable")
        compose.onNodeWithTag("calloutFoldable").performClick()
        compose.onNodeWithTag("callout-note").performClick()
        compose.waitOrSay("a folded callout") { noteText().contains("> [!note]-") }
    }

    @Test
    fun saveAsATemplate() {
        newNote("Lab report")
        compose.onNodeWithTag("noteMore").performClick()
        compose.waitForTag("noteSaveTemplate")
        compose.onNodeWithTag("noteSaveTemplate").performClick()
        compose.waitForText(text(R.string.md_saved_as_template).substringBefore("%").trim())
    }

    @Test
    fun theGalleryOffersBuiltInsAndStartBlank() {
        compose.runOnUiThread { KnowledgeNewFlow.request = KnowledgeNewFlow.TEMPLATE to "" }
        compose.waitForTag("templateGallery")
        compose.waitOrSay("the built-ins") { exists("galleryCard-${text(R.string.md_tpl_daily)}") }
        // No templates of your own yet: it says how to make one, and Use reads Start blank on Blank.
        compose.waitForTag("galleryNone")
        compose.onNode(hasTestTag("galleryUse") and hasText(text(R.string.md_template_start_blank))).assertExists()
        // A built-in is a template like the others: picked, Use reads Use template.
        compose.onNodeWithTag("galleryCard-${text(R.string.md_tpl_meeting)}").performScrollTo().performClick()
        compose.onNode(hasTestTag("galleryUse") and hasText(text(R.string.f3_gallery_use))).assertExists()
    }

    @Test
    fun theGraphFiltersKinds() {
        newNote("Optics", advanced = false)
        compose.onNodeWithTag("toggleInfo").performClick()
        compose.waitForTag("infoTab-Graph")
        compose.onNodeWithTag("infoTab-Graph").performClick()
        compose.waitForTag("graphFilter")
        compose.onNodeWithTag("graphFilter").performClick()
        compose.waitForTag("graphDaily")
        // The three switches; what each leaves out is in GraphKindsTest. The menu stays open between them.
        listOf("graphDaily", "graphHandwriting", "graphFiles").forEach { tag ->
            compose.onNodeWithTag(tag).performScrollTo().performClick()
            compose.waitForIdle()
        }
        assertTrue(exists("graphFiles"))
    }

    @Test
    fun presentAsksHowToSplit() {
        newNote("Slides")
        compose.onNodeWithTag("noteText").performTextInput("# One\nA\n\n# Two\nB\n")
        // Saved before Present reads it.
        Thread.sleep(1_500)
        compose.onNodeWithTag("noteMore").performClick()
        compose.waitForTag("present")
        compose.onNodeWithTag("present").performClick()
        compose.waitForTag("presentSplit")
        compose.onNodeWithTag("presentSplit-H1").performClick()
        compose.waitForNoTag("presentSplit")
    }

    @Test
    fun fileGoneSavesAgain() {
        newNote("Gone")
        compose.onNodeWithTag("noteText").performTextInput("Still here")
        Thread.sleep(1_500)
        val path = compose.runOnUiThread { repository.library.recent(10).first { it.name == "Gone" }.path }
        compose.runOnUiThread { repository.library.trashItem(path); repository.changed() }
        compose.waitForTag("fileGone", 15_000)
        compose.onNodeWithTag("fileGone").assertExistsAndAct()
        // The note is back in the library, with the text that was on screen.
        compose.waitOrSay("Gone with its text") {
            compose.runOnUiThread {
                repository.library.listFolder("", SortOrder.Default).firstOrNull { it.name == "Gone" }
                    ?.let { repository.library.openNote(it.path).text().contains("Still here") } == true
            }
        }
    }

    private fun androidx.compose.ui.test.SemanticsNodeInteraction.assertExistsAndAct() {
        assertExists()
        compose.onNode(hasText(text(R.string.md_file_gone_save)) and hasAnyAncestor(hasTestTag("fileGone"))).performClick()
        compose.waitForNoTag("fileGone", 15_000)
    }

    @Test
    fun aCodeBlocksOptions() {
        newNote("Code")
        compose.onNodeWithTag("noteText").performTextInput("```kotlin\nval x = 1\n```\n\nAfter\n")
        compose.waitForTag("codeOptions", 15_000)
        compose.onNodeWithTag("codeOptions").performClick()
        compose.waitForTag("codeWrap")
        // Both are kept for every code block. The menu stays open after a tap.
        val knowledge = KnowledgeSettings.forApp(InstrumentationRegistry.getInstrumentation().targetContext)
        val wrap = knowledge.bool(KnowledgeSettings.CODE_WRAP)
        val numbers = knowledge.bool(KnowledgeSettings.CODE_LINE_NUMBERS)
        try {
            compose.onNodeWithTag("codeWrap").performClick()
            compose.waitForIdle()
            assertEquals(!wrap, knowledge.bool(KnowledgeSettings.CODE_WRAP))
            compose.onNodeWithTag("codeLineNumbers").performClick()
            compose.waitForIdle()
            assertEquals(!numbers, knowledge.bool(KnowledgeSettings.CODE_LINE_NUMBERS))
        } finally {
            knowledge.set(KnowledgeSettings.CODE_WRAP, wrap)
            knowledge.set(KnowledgeSettings.CODE_LINE_NUMBERS, numbers)
        }
    }
}
