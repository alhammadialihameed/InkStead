// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.lumen.reader.ReaderOrientation
import org.inkstead.app.markdown.EditorMode
import org.inkstead.app.markdown.MarkdownEditorScreen
import org.inkstead.app.markdown.NoteNavigation
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.waitForNoTag
import org.inkstead.app.ui.waitForTag
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.ClassRule
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LumenMarkdownLiveTest {
    companion object {
        @ClassRule @JvmField val orientation = ReaderOrientation()
    }

    @get:Rule val compose = createComposeRule()
    private val library = FlowLibrary("markdown-live")

    @After fun cleanUp() = library.delete()

    @Test fun copyAndTypeAcrossHiddenMarkers() {
        val settings = AppSettings.inMemory().apply {
            lumen.set(LumenArea.Markdown, true)
            editorModes.deviceDefault = EditorMode.Advanced
        }
        val text = "Read **Carnot** today."
        library.root.resolve("Class.md").writeText(text)
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides library.repository) {
                ReadingShot.Light.Theme {
                    MarkdownEditorScreen(library.repository, settings, "Class.md", 7, false,
                        NoteNavigation({}, { _, _ -> }, {}))
                }
            }
        }
        compose.waitForTag("noteText")
        val field = compose.onNodeWithTag("noteText")
        field.performClick()
        val range = TextRange(text.indexOf("**"), text.indexOf(" today"))
        field.performTextInputSelection(range)
        field.performSemanticsAction(SemanticsActions.CopyText)
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val clipboard = checkNotNull(context.getSystemService(android.content.ClipboardManager::class.java))
        compose.waitUntil(5_000) { clipboard.primaryClip?.getItemAt(0)?.text?.toString() == "**Carnot**" }
        field.performTextInputSelection(range)
        field.performTextInput("Clausius")
        assertEquals("Read Clausius today.", field.fetchSemanticsNode().config[SemanticsProperties.EditableText].text.trimEnd())
    }

    @Test fun light() = checkLive(ReadingShot.Light)
    @Test fun dark() = checkLive(ReadingShot.Dark)
    @Test fun arabic() = checkLive(ReadingShot.Arabic)

    private fun checkLive(shot: ReadingShot) {
        val settings = AppSettings.inMemory().apply {
            lumen.set(LumenArea.Markdown, true)
            editorModes.deviceDefault = EditorMode.Advanced
        }
        val folder = library.root.resolve("Thesis").apply { mkdirs() }
        folder.resolve("Lab meeting 3 Dec.md").writeText("Put it in the [[Thesis outline]] as chapter 4.")
        folder.resolve("Thesis plan.md").writeText("Compare the chapters with [[Thesis outline]].")
        folder.resolve("Reading list.md").writeText("Check the sources before I finish the Thesis outline.")
        val file = folder.resolve("Thesis outline.md")
        val paragraph = "Working title: *Finite-time Carnot engines with a single trapped bead*. Main question: does the **Carnot bound** still hold when the cycle runs in seconds? See [[Lab meeting 3 Dec]] and [[Reading list]]."
        val body = """
            # Thesis outline
            $paragraph
            ## Chapters

            | Chapter | Status | Words |
            | --- | --- | --- |
            | 1 Introduction | Draft | 2140 |
            | 2 Theory | Outline | 860 |
            | 3 Setup | Notes | 410 |
            | 4 Results | Waiting for data | - |

            ## This week
            - [x] Re-run the drift check
            - [ ] Book the trap for Thursday
        """.trimIndent()
        file.writeText("---\nstatus: Drafting\ndue: 2027-02-01\nsupervisor: Dr. Okafor\ntags: [thesis, outline]\n---\n$body\n")
        val before = file.readBytes()
        val open = mutableStateOf(true)
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides library.repository) {
                shot.Theme {
                    if (open.value) MarkdownEditorScreen(library.repository, settings, "Thesis/Thesis outline.md", 7,
                        shot == ReadingShot.Dark, NoteNavigation({ open.value = false }, { _, _ -> }, {}))
                }
            }
        }
        compose.waitForTag("lumenProperties")
        val field = compose.onNodeWithTag("noteText")
        val end = body.indexOf(paragraph) + paragraph.length
        val selection = TextRange(body.indexOf("**Carnot"), end)
        field.performTextInputSelection(selection)
        val semantics = field.fetchSemanticsNode().config
        assertEquals(selection, semantics[SemanticsProperties.TextSelectionRange])
        assertEquals(body.substring(selection.start, end), semantics[SemanticsProperties.EditableText].text.substring(selection.start, end))
        field.performTextInputSelection(TextRange(end))
        compose.onNodeWithTag("fmtHideKeyboard").performSemanticsAction(SemanticsActions.OnClick)
        compose.waitForIdle()
        fun capture(state: String) {
            if (InstrumentationRegistry.getArguments().getString("lumenShots") == "true") {
                android.os.SystemClock.sleep(500)
                shot.save("markdown", state)
            }
        }
        capture("active")
        compose.onNodeWithTag("toggleInfo").performClick()
        compose.waitForTag("infoTab-Links")
        compose.onNodeWithTag("infoTab-Links").performClick()
        compose.waitForTag("ref-Lab meeting 3 Dec")
        compose.onNodeWithTag("linkMention").performScrollTo().assertIsDisplayed()
        capture("mentions")
        compose.runOnIdle { open.value = false }
        compose.waitForNoTag("lumenNoteBar")
        assertArrayEquals(before, file.readBytes())
    }
}
