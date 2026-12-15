// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextRange
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.encryption.EncryptionBridge
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.library.NoteSession
import org.inkstead.app.lumen.defaultLumenSettings
import org.inkstead.app.markdown.MarkdownEditorScreen
import org.inkstead.app.markdown.NoteNavigation
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.waitForNoTag
import org.inkstead.app.ui.waitForTag
import org.inkstead.app.ui.waitOrSay
import org.inkstead.app.ui.OpenDoc
import org.inkstead.app.workspace.MemoryWorkspaceStore
import org.inkstead.app.workspace.WorkspaceState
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
    companion object {
        // `-e lumenPortrait true` turns the tablet upright: the rail instead of the sidebar.
        @org.junit.ClassRule @JvmField val orientation = org.inkstead.app.lumen.reader.ReaderOrientation()
    }

    @get:Rule val compose = createAndroidComposeRule<androidx.activity.ComponentActivity>()
    private val library = FlowLibrary("note-tabs")
    private val settings = defaultLumenSettings()
    private val shown = mutableStateOf<String?>(null)
    private val open = mutableStateOf(listOf<String>())
    private var tabs: NoteTabSessions? = null

    /** Leave a settled frame for the external capture tool on visual review runs only. */
    private fun checkpoint(name: String) {
        val delay = androidx.test.platform.app.InstrumentationRegistry.getArguments()
            .getString("tabsCaptureMs")?.toLongOrNull() ?: return
        compose.waitForIdle()
        androidx.test.platform.app.InstrumentationRegistry.getInstrumentation()
            .sendStatus(2, android.os.Bundle().apply { putString("tabsScreen", name) })
        android.os.SystemClock.sleep(delay.coerceIn(0, 15_000))
    }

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
                // The app frame's encryption model, refreshed on every lock or unlock as EncryptionEffects does.
                val scope = androidx.compose.runtime.rememberCoroutineScope()
                val encryption = androidx.compose.runtime.remember {
                    org.inkstead.app.encryption.EncryptionModels.of(library.repository)?.let { org.inkstead.app.encryption.EncryptionActions(it, scope) }
                }
                if (encryption != null) {
                    androidx.compose.runtime.LaunchedEffect(library.repository.encryptionRevision) { encryption.model.refresh() }
                }
                val holder = rememberNoteTabSessions(library.repository, open.value, enabled = true)
                tabs = holder
                CompositionLocalProvider(LocalNoteTabSessions provides holder, org.inkstead.app.encryption.LocalEncryption provides encryption) {
                    val path = shown.value
                    if (path != null) key(path) {
                        MarkdownEditorScreen(library.repository, settings, path, null, false, NoteNavigation(
                            {}, { _, _ -> }, {}, onRelocated = { from, to ->
                                val state = WorkspaceState({ MemoryWorkspaceStore() }, scope, persistent = false)
                                open.value.forEach { state.open(OpenDoc.Note(it)) }
                                state.open(OpenDoc.Note(from))
                                state.relocateNote(from, to)
                                open.value = state.workspace.tabs.map { it.path }
                                shown.value = state.workspace.activeTab?.let { (state.docOf(it.path) as? OpenDoc.Note)?.path }
                            },
                        ))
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

    @Test fun repeatedRenamePersistsOnlyTheFinalNoteAfterCloseAndReopen() {
        val first = note("Untitled.md", "")
        val other = note("Other.md", "unchanged\n")
        start(first, other)
        fun rename(name: String) {
            compose.onNodeWithTag("noteMore").performClick()
            compose.waitForTag("noteRename")
            compose.onNodeWithTag("noteRename").performScrollTo().performClick()
            compose.waitForTag("nameField")
            compose.onNodeWithTag("nameField").performTextReplacement(name)
            compose.onNodeWithTag("nameConfirm").performClick()
            compose.waitOrSay("rename to $name") { shown.value == "$name.md" }
            compose.waitForTag("noteText")
            compose.runOnIdle {
                assertEquals(listOf("$name.md", other), open.value)
                assertEquals(setOf("$name.md"), tabs!!.openPaths)
            }
        }
        compose.onNodeWithTag("noteText").performTextReplacement("first draft\n")
        rename("Doughnut notes")
        val text = "first draft\n75% water\n"
        compose.onNodeWithTag("noteText").performTextReplacement(text)
        rename("Sourdough ratios")
        val last = "Sourdough ratios.md"
        compose.runOnIdle {
            shown.value = other
            open.value = listOf(other)
        }
        compose.waitOrSay("final tab closed") { compose.runOnIdle { last !in tabs!!.openPaths } }
        compose.runOnIdle { open.value = listOf(other, last) }
        switchTo(last)
        assertEquals(text, shownText().trimEnd('\n') + "\n")
        assertEquals(text, onDisk(last))
        assertEquals("unchanged\n", onDisk(other))
        assertFalse(library.root.resolve(first).exists())
        assertFalse(library.root.resolve("Doughnut notes.md").exists())
    }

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
        // Undo still takes back what was typed before the switch (the title bar's Undo; on a phone in More).
        if (compose.onAllNodesWithTag("noteUndo").fetchSemanticsNodes().isEmpty()) {
            compose.onNodeWithTag("noteMore").performClick()
            compose.waitForTag("noteUndo")
        }
        compose.onNodeWithTag("noteUndo").performClick()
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

    @Test fun theTabletFrameShowsTheTabsAndTheSidebarAndThePhoneStaysAsItWas() {
        val a = note("Thesis outline.md", ThesisSample.text)
        val b = note("Sourdough ratios.md", "# Sourdough ratios\n")
        val app = defaultLumenSettings()
        val window = compose.activity.window
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides library.repository, LocalAppSettings provides app) {
                // The Lumen shell's layout: the rail from 600 dp (an upright tablet), the drawer from 840 dp.
                val layout = org.inkstead.app.lumen.shell.LumenShell.appLayout(
                    org.inkstead.app.ui.WidthClass.of(androidx.compose.ui.unit.Dp(org.inkstead.app.ui.TestWindow.widthDp.toFloat())),
                )
                InksteadTheme {
                    org.inkstead.app.ui.SystemBarIcons(window)
                    org.inkstead.app.ui.AppFrame(layout) { CoreBridge.Version("9.9.9", isNative = true) }
                }
            }
        }
        compose.waitForIdle()
        compose.runOnIdle { org.inkstead.app.knowledge.KnowledgeNav.openPath(a, null) }
        compose.waitForTag("noteText")
        if (org.inkstead.app.ui.TestWindow.compact) checkpoint("phone")
        compose.runOnIdle { org.inkstead.app.knowledge.KnowledgeNav.openPath(b, null) }
        compose.waitOrSay("the second note in front") { runCatching { shownText().contains("Sourdough") }.getOrDefault(false) }
        if (org.inkstead.app.ui.TestWindow.widthDp < 600) {
            // The phone keeps its editor: no document tabs, no sidebar, and Back in the title bar.
            assertTrue(compose.onAllNodesWithTag("lumenDocTabs").fetchSemanticsNodes().isEmpty())
            assertTrue(compose.onAllNodesWithTag("lumenEditingFrame").fetchSemanticsNodes().isEmpty())
            compose.onNodeWithTag("noteBack").assertExists()
            return
        }
        compose.waitForTag("lumenDocTabs")
        compose.onNodeWithTag("lumenEditingFrame").assertExists()
        assertTrue("no Back beside the sidebar", compose.onAllNodesWithTag("noteBack").fetchSemanticsNodes().isEmpty())
        // Expanded: the sidebar beside the note; medium (upright): the rail.
        if (org.inkstead.app.ui.TestWindow.widthDp >= 840) compose.onNodeWithTag("sidebar").assertExists()
        else compose.onNodeWithTag("openDrawer").assertExists()
        assertEquals(2, compose.onAllNodesWithTag("lumenDocTab").fetchSemanticsNodes().size)
        compose.onNodeWithTag("noteText").performTextReplacement("# Sourdough ratios\n75% water\n")
        // Back to the first tab with a tap: the words of the second are saved, the first shows its own.
        compose.onAllNodesWithTag("lumenDocTab")[0].performClick()
        compose.waitOrSay("the first tab in front") { compose.showsTab("Thesis outline", "Chapters") }
        compose.waitOrSay("the second tab saved", 3_000) { onDisk(b).contains("75% water") }
        compose.onAllNodesWithTag("lumenDocTab")[1].performClick()
        compose.waitOrSay("the second tab with its words") { runCatching { shownText().contains("75% water") }.getOrDefault(false) }
        compose.onAllNodesWithTag("lumenDocTab")[0].performClick()
        compose.waitOrSay("the thesis is selected") { compose.showsTab("Thesis outline", "Chapters") }
        checkpoint("tabs")

        // Keep both tabs in view while inspecting the thesis.
        compose.onNodeWithTag("toggleInfo").performClick()
        compose.waitForTag("infoPanel")
        checkpoint("info")
        val pane = compose.onNodeWithTag("markdownEditor").fetchSemanticsNode().boundsInRoot
        if (pane.width / compose.density.density >= 700f && compose.density.fontScale <= 1f) {
            // The focused block can be below the table and outside the viewport.
            // The tab strip spans the editor column even when its text scrolls.
            val editor = compose.onNodeWithTag("lumenDocTabs").assertIsDisplayed().fetchSemanticsNode().boundsInRoot
            val properties = compose.onNodeWithTag("lumenProperties").assertIsDisplayed().fetchSemanticsNode().boundsInRoot
            val panel = compose.onNodeWithTag("infoPanel").assertIsDisplayed().fetchSemanticsNode().boundsInRoot
            android.util.Log.i("LumenTabLayout", "pane=$pane editor=$editor properties=$properties info=$panel")
            val rtl = compose.activity.resources.configuration.layoutDirection == android.view.View.LAYOUT_DIRECTION_RTL
            val beside = if (rtl) {
                panel.right <= editor.left && panel.right <= properties.left
            } else {
                editor.right <= panel.left && properties.right <= panel.left
            }
            assertTrue("Editor $editor and properties $properties beside Info $panel, rtl=$rtl",
                !panel.isEmpty && beside &&
                    properties.top < panel.bottom && properties.bottom > panel.top,
            )
        }
        compose.onNodeWithTag("infoTab-Links").performClick()
        compose.waitForTag("linksPanel")
        compose.onNodeWithTag("infoTab-Versions").performClick()
        compose.onNodeWithTag("infoClose").performClick()
        compose.waitForNoTag("infoTabs")
        // The narrow landscape toolbar must scroll all the way to More.
        val beforeMore = compose.noteBlocks()
        assertTrue(compose.showsTab("Thesis outline", "Chapters"))
        assertEquals(ThesisSample.text, library.repository.library.openNote(a).text())
        compose.onNodeWithTag("fmtMore").performScrollTo().assertIsDisplayed().performTouchInput { click(center) }
        compose.waitForTag("fmtMoreSheet")
        compose.onNodeWithTag("fmtNumbers").assertIsDisplayed()
        checkpoint("more")
        androidx.test.platform.app.InstrumentationRegistry.getInstrumentation()
            .sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
        compose.waitForNoTag("fmtMoreSheet")
        assertTrue(compose.showsTab("Thesis outline", "Chapters"))
        assertEquals(beforeMore, compose.noteBlocks())
        assertEquals(ThesisSample.text, library.repository.library.openNote(a).text())
        assertEquals(ThesisSample.text, onDisk(a))
        assertEquals(2, compose.onAllNodesWithTag("lumenDocTab").fetchSemanticsNodes().size)
        // Tap just outside Close on the title side, then tap the cross itself.
        val second = compose.onAllNodesWithTag("lumenDocTab")[1].assertIsDisplayed()
        val close = compose.onAllNodesWithTag("lumenDocTabClose")[1].assertIsDisplayed()
        val tab = second.fetchSemanticsNode().boundsInRoot
        val touch = close.fetchSemanticsNode().touchBoundsInRoot
        val density = compose.density.density
        android.util.Log.i("LumenTabTouch", "closeDp=${touch.width / density}x${touch.height / density}")
        val x = if (touch.center.x > tab.center.x) touch.left - 2 * density else touch.right + 2 * density
        assertTrue("the title beside Close is reachable", x > tab.left && x < tab.right)
        second.performTouchInput { click(androidx.compose.ui.geometry.Offset(x - tab.left, center.y)) }
        compose.waitOrSay("back to the second tab") { compose.showsTab("Sourdough ratios", "75% water") }
        assertEquals(2, compose.onAllNodesWithTag("lumenDocTab").fetchSemanticsNodes().size)
        close.performTouchInput { click(center) }
        compose.waitOrSay("one tab left") { compose.onAllNodesWithTag("lumenDocTab").fetchSemanticsNodes().size == 1 }
        assertTrue(compose.showsTab("Thesis outline", "Chapters"))

        // Landscape sidebar collapses to the rail and expands back without losing the open editor.
        if (org.inkstead.app.ui.TestWindow.widthDp >= 840) {
            compose.onNodeWithTag("collapseDrawer").performClick()
            compose.waitForTag("openDrawer")
            assertTrue(compose.showsTab("Thesis outline", "Chapters"))
            compose.onNodeWithTag("openDrawer").performClick()
            compose.waitForTag("sidebar")
            assertTrue(compose.showsTab("Thesis outline", "Chapters"))
        }

        // The "+" button adds a new note tab beside the open one.
        compose.onNodeWithTag("lumenDocTabNew").performClick()
        compose.waitOrSay("new note tab added") { compose.onAllNodesWithTag("lumenDocTab").fetchSemanticsNodes().size == 2 }
    }

    @Test fun aFailedEncryptedFileWriteLocksAndReopensFromTheNativeLog() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        kotlinx.coroutines.runBlocking { library.repository.start() }
        val lib = library.repository.library
        val encryption = checkNotNull(EncryptionBridge.support?.service(lib))
        val plain = lib.createNote("", "Journal").path
        val password = "correct horse battery staple"
        encryption.setUp(password, recoveryCode = false)
        val path = encryption.encrypt(plain).path
        val file = library.root.resolve(path)
        val original = file.readBytes()
        val tabs = NoteTabSessions(open = {
            val saver = ExecutorSaveScheduler()
            NoteTabSession(NoteSession(lib.openNote(it), saver, saveDelayMs = 60_000), saver)
        })
        val session = checkNotNull(tabs.acquire(path)).session
        val draft = "# Journal\nBefore locking\n"
        session.edit(draft)
        assertTrue(session.dirty)
        assertTrue(file.delete())
        assertTrue(file.mkdir())
        try {
            assertTrue(runCatching { encryption.lock() }.isFailure)
            assertFalse(encryption.status().unlocked)
            tabs.releaseWhere { it == path }
            assertTrue(tabs.openPaths.isEmpty())
            assertEquals("", session.text)
            assertTrue(runCatching { lib.openNote(path) }.isFailure)
        } finally {
            assertTrue(file.delete())
            file.writeBytes(original)
        }
        encryption.unlock(password)
        assertEquals(draft, lib.openNote(path).text())
    }

    @Test fun aLockHidesAnEncryptedTabAtOnceAndClosesItsNote() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        kotlinx.coroutines.runBlocking { library.repository.start() }
        val lib = library.repository.library
        val encryption = EncryptionBridge.support?.service(lib)
        assumeTrue("needs encryption in the core", encryption != null)
        encryption!!
        val plain = lib.createNote("", "Diary").path
        encryption.setUp("correct horse battery staple", recoveryCode = false)
        val sealed = encryption.encrypt(plain).path
        start(sealed)
        compose.onNodeWithTag("noteText").performTextReplacement("# Diary\nopen words\ntyped before the lock\n")
        val old = compose.runOnIdle { tabs!!.acquire(sealed)!!.also { tabs!!.leave(sealed) }.session }
        val before = compose.runOnIdle { library.repository.encryptionRevision }
        encryption.lock()
        compose.waitOrSay("the lock to reach the app", 10_000) { library.repository.encryptionRevision > before }
        compose.waitForTag("noteTabLocked")
        assertTrue("no text of the locked note", compose.onAllNodesWithTag("noteText").fetchSemanticsNodes().isEmpty())
        compose.runOnIdle {
            assertFalse(sealed in tabs!!.openPaths)
            assertTrue(old.retiredByLock)
            assertEquals("", old.text)
            assertTrue(tabs!!.place(sealed) == null)
        }
        checkpoint("covered")
        // Nothing typed was lost: the core saved the open note before it locked.
        encryption.unlock("correct horse battery staple")
        assertTrue(lib.openNote(sealed).text().contains("typed before the lock"))
        // Unlocked again: the same tab opens its note afresh, with the words typed before the lock.
        compose.waitOrSay("the tab to open again after the unlock", 10_000) {
            runCatching { shownText().contains("typed before the lock") }.getOrDefault(false)
        }
        assertTrue(compose.onAllNodesWithTag("noteTabLocked").fetchSemanticsNodes().isEmpty())
        checkpoint("reopened")
    }
}
