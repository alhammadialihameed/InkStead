// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.withKeyDown
import androidx.compose.ui.text.TextRange
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.encryption.EncryptionBridge
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.markdown.EditorMode
import org.inkstead.app.markdown.MarkdownEditorScreen
import org.inkstead.app.markdown.NoteNavigation
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.waitForNoTag
import org.inkstead.app.ui.waitForTag
import org.inkstead.app.ui.waitOrSay
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The Lumen document tabs (tablet, board Tablet-Markdown) keep every word: a tab switch saves the note it leaves and
 * keeps its session, undo and caret; closing a tab saves it; the window's saved state brings the places back; a lock
 * hides an encrypted tab at once and closes its note.
 */
@OptIn(ExperimentalTestApi::class)
@RunWith(AndroidJUnit4::class)
class LumenNoteTabsTest {
    @get:Rule val compose = createComposeRule()
    private val library = FlowLibrary("note-tabs")
    private val settings = AppSettings.inMemory().apply {
        lumen.set(LumenArea.Markdown, true)
        editorModes.deviceDefault = EditorMode.Advanced
    }
    private val shown = mutableStateOf<String?>(null)
    private val open = mutableStateOf(listOf<String>())
    private var tabs: NoteTabSessions? = null

    @After fun cleanUp() = library.delete()

    private fun note(name: String, text: String): String {
        library.root.resolve(name).writeText(text)
        return name
    }

    /** The editor of the tab in front, as the Lumen tablet frame gives it its note. */
    private fun start(first: String, vararg more: String) {
        open.value = listOf(first) + more
        shown.value = first
        compose.setContent { Host() }
        compose.waitForTag("noteText")
    }

    @androidx.compose.runtime.Composable
    private fun Host() {
        CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides library.repository) {
            InksteadTheme {
                val holder = rememberNoteTabSessions(library.repository, open.value, enabled = true)
                tabs = holder
                CompositionLocalProvider(LocalNoteTabSessions provides holder) {
                    val path = shown.value
                    if (path != null) key(path) {
                        MarkdownEditorScreen(library.repository, settings, path, null, false, NoteNavigation({}, { _, _ -> }, {}))
                    }
                }
            }
        }
    }

    private fun switchTo(path: String?) {
        compose.runOnIdle { shown.value = path }
        if (path != null) compose.waitForTag("noteText") else compose.waitForNoTag("noteText")
    }

    private fun shownText(): String =
        compose.onNodeWithTag("noteText").fetchSemanticsNode().config[SemanticsProperties.EditableText].text

    private fun shownSelection(): TextRange =
        compose.onNodeWithTag("noteText").fetchSemanticsNode().config[SemanticsProperties.TextSelectionRange]

    private fun onDisk(name: String) = library.root.resolve(name).readText()

    @Test fun aTabSwitchSavesTheTextAndKeepsUndoAndTheCaret() {
        val a = note("Thesis outline.md", "# Thesis outline\nChapters.\n")
        val b = note("Sourdough ratios.md", "# Sourdough ratios\n")
        start(a, b)
        val typed = "# Thesis outline\nChapters.\nOne: introduction.\n"
        compose.onNodeWithTag("noteText").performTextReplacement(typed)
        compose.onNodeWithTag("noteText").performTextInputSelection(TextRange(20))
        val held = compose.runOnIdle { tabs!!.acquire(a)!!.also { tabs!!.leave(a) } }

        switchTo(b)
        // Saved when the tab went to the back, without waiting for the save delay.
        compose.waitOrSay("the switch to save the note it left", 3_000) { onDisk(a) == typed }
        compose.onNodeWithTag("noteText").performTextReplacement("# Sourdough ratios\n75% water\n")

        switchTo(a)
        assertEquals(typed, shownText().trimEnd('\n') + "\n")
        assertEquals("the caret where it was left", TextRange(20), shownSelection())
        compose.runOnIdle {
            val back = tabs!!.acquire(a)!!
            tabs!!.leave(a)
            assertTrue("the same session behind the tab", back === held)
            assertTrue("undo kept", back.session.canUndo)
        }
        // Undo still takes back what was typed before the switch.
        compose.onNodeWithTag("noteText").performKeyInput { withKeyDown(Key.CtrlLeft) { pressKey(Key.Z) } }
        compose.waitOrSay("undo after the switch") { !shownText().contains("introduction") }
        compose.waitOrSay("the other tab's words on disk", 3_000) { onDisk(b).contains("75% water") }
    }

    @Test fun closingATabSavesItsNoteAndClosesIt() {
        val a = note("A.md", "# A\n")
        val b = note("B.md", "# B\n")
        start(a, b)
        compose.onNodeWithTag("noteText").performTextReplacement("# A\nlast words\n")
        // The tab closes: B comes to the front and A leaves the open tabs.
        compose.runOnIdle {
            shown.value = b
            open.value = listOf(b)
        }
        compose.waitForTag("noteText")
        compose.waitOrSay("the closed tab saved", 3_000) { onDisk(a) == "# A\nlast words\n" }
        compose.runOnIdle { assertFalse(a in tabs!!.openPaths) }
    }

    @Test fun theSavedStateBringsTheCaretBackAndNoTextIsLost() {
        val a = note("A.md", "# A\nfirst line\nsecond line\n")
        open.value = listOf(a)
        shown.value = a
        val restoration = StateRestorationTester(compose)
        restoration.setContent { Host() }
        compose.waitForTag("noteText")
        compose.onNodeWithTag("noteText").performTextReplacement("# A\nfirst line\nsecond line\nthird line\n")
        compose.onNodeWithTag("noteText").performTextInputSelection(TextRange(8))
        // The activity is saved and made again, as after the process ended in the background.
        restoration.emulateSavedInstanceStateRestore()
        compose.waitForTag("noteText")
        compose.waitOrSay("the note saved", 3_000) { onDisk(a).contains("third line") }
        assertTrue(shownText().contains("third line"))
        assertEquals("the caret from the saved state", TextRange(8), shownSelection())
    }

    @Test fun aLockHidesAnEncryptedTabAtOnceAndClosesItsNote() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val lib = library.repository.library
        val encryption = EncryptionBridge.support?.service(lib)
        assumeTrue("needs encryption in the core", encryption != null)
        encryption!!
        val plain = note("Diary.md", "# Diary\nopen words\n")
        encryption.setUp("correct horse battery staple", recoveryCode = false)
        val sealed = encryption.encrypt(plain).path
        start(sealed)
        compose.onNodeWithTag("noteText").performTextReplacement("# Diary\nopen words\ntyped before the lock\n")
        val before = compose.runOnIdle { library.repository.encryptionRevision }
        encryption.lock()
        compose.waitOrSay("the lock to reach the app", 10_000) { library.repository.encryptionRevision > before }
        compose.waitForTag("noteTabLocked")
        assertTrue("no text of the locked note", compose.onAllNodesWithTag("noteText").fetchSemanticsNodes().isEmpty())
        compose.runOnIdle { assertFalse(sealed in tabs!!.openPaths) }
        // Nothing typed was lost: the core saved the open note before it locked.
        encryption.unlock("correct horse battery staple")
        assertTrue(lib.openNote(sealed).text().contains("typed before the lock"))
    }
}
