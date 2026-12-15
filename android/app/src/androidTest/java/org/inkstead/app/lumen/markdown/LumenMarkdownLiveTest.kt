// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.withKeyDown
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.click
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
import org.inkstead.app.ui.waitOrSay
import org.inkstead.app.ui.tagsOnScreen
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assume.assumeFalse
import org.junit.Assume.assumeTrue
import org.junit.ClassRule
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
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

    private fun open(name: String, text: String, shot: ReadingShot = ReadingShot.Light, line: Int? = 7): java.io.File {
        val file = library.root.resolve("$name.md").apply { writeText(text) }
        // A second note in the same test goes into the editor already on screen (content is set once per test).
        showing?.let { now ->
            compose.runOnIdle { now.value = name }
            return file
        }
        val settings = AppSettings.inMemory().apply {
            lumen.set(LumenArea.Markdown, true)
            editorModes.deviceDefault = EditorMode.Advanced
        }
        val shown = mutableStateOf<String?>(name).also { showing = it }
        close = { compose.runOnIdle { shown.value = null }; compose.waitForNoTag("markdownEditor") }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides library.repository) {
                shot.Theme {
                    shown.value?.let { note ->
                        androidx.compose.runtime.key(note) {
                            MarkdownEditorScreen(library.repository, settings, "$note.md", line, shot == ReadingShot.Dark,
                                NoteNavigation({}, { _, _ -> }, {}))
                        }
                    }
                }
            }
        }
        return file
    }

    private var showing: androidx.compose.runtime.MutableState<String?>? = null
    private var close: () -> Unit = {}

    private val mixed = "# Plan\n\n| Chapter | الحالة | Words |\n| --- | :-: | --: |\n| Intro | مسودة أولى | 10 |\n| **Theory** | draft مع شرح | a\\|b |\n\nAfter\n"

    @Test fun aCellEditIsOneUndoAndLeavesTheRestOfTheNoteAlone() {
        gridOn()
        val file = open("Cells", mixed)
        compose.waitForTag("liveTable")
        compose.onNodeWithTag("cell-2-0").assertTextEquals("Theory")
        compose.onNodeWithTag("cell-2-2").assertTextEquals("a|b")
        compose.onNodeWithTag("cell-1-0").performClick()
        compose.waitForTag("cellField")
        compose.onNodeWithTag("cellField").performTextReplacement("Introduction")
        // Enter goes down the column, Next along the row.
        compose.onNodeWithTag("cellField").performTextInput("\n")
        // The next cell opens once the core has read the table again, off the main thread.
        compose.waitOrSay("the next cell, after ${file.readText()}", 5_000) {
            runCatching { compose.onNodeWithTag("cellField").assertTextEquals("**Theory**") }.isSuccess
        }
        compose.onNodeWithTag("cellField").performImeAction()
        compose.onNodeWithTag("cellField").assertTextEquals("draft مع شرح")
        compose.onNodeWithTag("cellField").performTextReplacement("جاهز ready | ok")
        compose.onNodeWithTag("cellField").performImeAction()
        compose.waitUntil(5_000) { runCatching { compose.onNodeWithTag("cell-2-1").assertTextEquals("جاهز ready | ok") }.isSuccess }
        compose.onNodeWithTag("cell-1-0").assertTextEquals("Introduction")
        // Undo, Redo and Undo again: each time the grid shows what the note holds.
        bar("noteUndo")
        cellShows("cell-2-1", "draft مع شرح", "undo")
        compose.onNodeWithTag("cell-1-0").assertTextEquals("Introduction")
        bar("noteRedo")
        cellShows("cell-2-1", "جاهز ready | ok", "redo")
        bar("noteUndo")
        cellShows("cell-2-1", "draft مع شرح", "second undo")
        // The next edit writes only its own cell: the undone words never come back.
        compose.onNodeWithTag("cell-1-2").performClick()
        compose.waitForTag("cellField")
        compose.onNodeWithTag("cellField").performTextReplacement("11")
        compose.onNodeWithTag("cellField").performImeAction()
        cellShows("cell-1-2", "11", "the next edit")
        cellShows("cell-2-1", "draft مع شرح", "the next edit")
        close()
        val saved = mixed.replace("Intro ", "Introduction ").replace("| 10 |", "| 11 |")
        compose.waitOrSay("the saved note to match the grid", 5_000) { file.readText() == saved }
    }

    @Test fun aTaskBoxTicksTheFileByOneCharacterAndOneUndo() {
        val text = "# Errands\n\n- [ ] Buy milk\n- [x] Call the dentist\n\nEnd\n"
        val file = open("Errands", text)
        compose.waitForTag("noteText")
        compose.waitForIdle()
        val field = compose.onNodeWithTag("noteText")
        fun shown() = field.fetchSemanticsNode().config[SemanticsProperties.EditableText].text
        // A tap on the drawn box, where the text field lays out the "[ ]" of "Buy milk".
        val layouts = mutableListOf<androidx.compose.ui.text.TextLayoutResult>()
        field.performSemanticsAction(SemanticsActions.GetTextLayoutResult) { it(layouts) }
        val layout = layouts.first()
        val box = text.indexOf("[ ]")
        val line = layout.getLineForOffset(box)
        val x = minOf(layout.getBoundingBox(box).left, layout.getBoundingBox(box + 2).left) + 8f
        val y = (layout.getLineTop(line) + layout.getLineBottom(line)) / 2f
        field.performTouchInput { click(androidx.compose.ui.geometry.Offset(x, y)) }
        val ticked = text.replace("- [ ] Buy", "- [x] Buy")
        compose.waitOrSay("the box ticked, the text is ${shown()}", 5_000) { shown() == ticked }
        // One undo step takes it back, character for character.
        bar("noteUndo")
        compose.waitOrSay("undo to give the note back, it is ${shown()}", 5_000) { shown() == text }
        // TalkBack's action on the other box unticks it.
        val actions = compose.onAllNodes(androidx.compose.ui.test.SemanticsMatcher.keyIsDefined(SemanticsActions.CustomActions), useUnmergedTree = true)
            .fetchSemanticsNodes().flatMap { it.config[SemanticsActions.CustomActions] }
        val untick = actions.first { "Call the dentist" in it.label }
        compose.runOnIdle { untick.action() }
        val unticked = text.replace("- [x] Call", "- [ ] Call")
        compose.waitOrSay("the second box unticked, the text is ${shown()}", 5_000) { shown() == unticked }
        close()
        compose.waitOrSay("the saved note to be exact, it is ${file.readText()}", 5_000) { file.readText() == unticked }
    }

    /** Undo or Redo as a writer reaches it: in the bar, or under More on a phone. */
    private fun bar(tag: String) {
        if (compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isEmpty()) {
            compose.onNodeWithTag("noteMore").performClick()
            compose.waitForTag(tag)
        }
        compose.onNodeWithTag(tag).performClick()
        compose.waitForIdle()
    }

    private fun cellShows(tag: String, words: String, after: String) {
        runCatching {
            compose.waitUntil(5_000) { runCatching { compose.onNodeWithTag(tag).assertTextEquals(words) }.isSuccess }
        }.onFailure {
            val cell = runCatching { compose.onNodeWithTag(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Text) }.getOrNull()
            throw AssertionError("$tag after $after: $cell, expected $words; tags: ${compose.tagsOnScreen()}", it)
        }
    }

    @Test fun caretAndSelectionHoldInAMixedCell() {
        gridOn()
        open("Mixed", mixed)
        compose.waitForTag("liveTable")
        compose.onNodeWithTag("cell-2-1").performClick()
        compose.waitForTag("cellField")
        val field = compose.onNodeWithTag("cellField")
        val words = "draft مع شرح"
        val arabic = TextRange(words.indexOf("مع"), words.length)
        field.performTextInputSelection(arabic)
        assertEquals(arabic, field.fetchSemanticsNode().config[SemanticsProperties.TextSelectionRange])
        field.performTextInput("with notes")
        field.assertTextEquals("draft with notes")
        field.performTextInputSelection(TextRange(0))
        field.performTextInput("أول ")
        field.assertTextEquals("أول draft with notes")
        assertEquals(TextRange(4), field.fetchSemanticsNode().config[SemanticsProperties.TextSelectionRange])
    }

    @Test fun theTableOpensAsTextForANewRow() {
        gridOn()
        val file = open("Rows", mixed)
        compose.waitForTag("liveTable")
        compose.onNodeWithTag("cell-1-0").performClick()
        compose.waitForTag("tableAsText")
        compose.onNodeWithTag("tableAsText").performClick()
        compose.waitForNoTag("liveTable")
        close()
        assertEquals(mixed, file.readText())
    }

    private fun gridOn() = assumeTrue("The table grid is off in this round (LumenMarkdownText.TABLE_GRID)", LumenMarkdownText.TABLE_GRID)

    @Test fun withoutTheGridATableIsItsText() {
        assumeFalse("the grid is on", LumenMarkdownText.TABLE_GRID)
        open("Plain", mixed)
        compose.waitForTag("noteText")
        compose.waitForIdle()
        android.os.SystemClock.sleep(500)
        compose.onNodeWithTag("liveTable").assertDoesNotExist()
        compose.onNodeWithTag("noteText").assertTextContains("| Intro |", substring = true)
    }

    @Test fun anUnsafeTableStaysText() {
        open("Ragged", "# T\n\n| A | B |\n| --- | --- |\n| one |\n| 1 | 2 | 3 |\n")
        compose.waitForTag("noteText")
        compose.waitForIdle()
        android.os.SystemClock.sleep(500)
        compose.onNodeWithTag("liveTable").assertDoesNotExist()
    }

    @Test fun typingStaysSmoothInALongNoteWithATable() {
        gridOn()
        val long = mixed + "\n" + (1..2000).joinToString("\n") { if (it % 7 == 0) "سطر $it مع **كلمات**" else "Line $it with **bold** words." }
        // One typed letter through the test's input costs the same fixed time on a slow emulator in any note, so the
        // long note is held against the short one: a cell's typing never touches the note around it.
        val short = cellTypingMedian("Short", mixed)
        close()
        val inLong = cellTypingMedian("Long", long)
        android.util.Log.i("LumenMarkdownLive", "cell typing median: short $short ms, 2000 lines $inLong ms")
        org.junit.Assert.assertTrue("2000 lines $inLong ms against $short ms", inLong < short + 50)
    }

    private fun cellTypingMedian(name: String, text: String): Long {
        // Opened as from the library, at its top. Opened at a line, the editor takes the focus there and brings the long
        // field's top to the top of the screen: the table then lies above it (no bounds) and a tap lands nowhere.
        open(name, text, line = null)
        compose.waitForTag("liveTable", 20_000)
        compose.onNodeWithTag("cell-1-0").performClick()
        compose.waitForTag("cellField")
        val took = ArrayList<Long>()
        val field = compose.onNodeWithTag("cellField")
        repeat(20) {
            val start = android.os.SystemClock.uptimeMillis()
            field.performTextInput("a")
            compose.waitForIdle()
            took += android.os.SystemClock.uptimeMillis() - start
        }
        // The median keeps one slow frame of a busy device out.
        android.util.Log.i("LumenMarkdownLive", "cell typing in $name: $took")
        return took.sorted()[took.size / 2]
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
        val paragraph = ThesisSample.paragraph
        val body = ThesisSample.body
        file.writeText(ThesisSample.text)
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
        if (LumenMarkdownText.TABLE_GRID) {
            compose.waitForTag("liveTable")
            compose.onNodeWithTag("cell-1-1").performScrollTo().performClick()
            compose.waitForTag("cellField")
            capture("cell")
            compose.onNodeWithTag("cellField").performImeAction()
            compose.waitForIdle()
            compose.onNodeWithTag("fmtHideKeyboard").performSemanticsAction(SemanticsActions.OnClick)
            compose.waitForIdle()
        }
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

internal object ThesisSample {
    const val paragraph = "Working title: *Finite-time Carnot engines with a single trapped bead*. Main question: does the **Carnot bound** still hold when the cycle runs in seconds? See [[Lab meeting 3 Dec]] and [[Reading list]]."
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
    val text = "---\nstatus: Drafting\ndue: 2027-02-01\nsupervisor: Dr. Okafor\ntags: [thesis, outline]\n---\n$body\n"
}
