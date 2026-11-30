// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.ClipboardManager
import android.content.Context
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.capture.QuickCaptureScreen
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.history.HistoryBridge
import org.inkstead.app.history.NoteVersion
import org.inkstead.app.history.VersionContent
import org.inkstead.app.history.VersionHistoryDialog
import org.inkstead.app.history.VersionReason
import org.inkstead.app.history.VersionSource
import org.inkstead.app.history.VersionSourceKind
import org.inkstead.app.knowledge.KnowledgeRoutes
import org.inkstead.app.library.SortOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Flow 13 Other's owner-kept rows, each used once: Copy link to this item, Make a copy from version history, and the
 * app icon's New voice note. Quick capture's Move to a folder runs in its own activity on the app's own library, so it
 * is checked by hand.
 */
@RunWith(AndroidJUnit4::class)
class OwnerKeptOtherUiTest {
    @get:Rule
    val compose = createComposeRule()

    private val context: Context get() = InstrumentationRegistry.getInstrumentation().targetContext

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun copyLinkToThisItem() {
        val repository = InkRepository.inMemory()
        val item = compose.runOnUiThread { repository.library.createNote("", "Waves") }
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides repository) {
                InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        compose.openAllNotes()
        compose.waitForTag("itemMore-Waves")
        compose.onNodeWithTag("itemMore-Waves").performClick()
        compose.waitForTag("menuCopyLink")
        compose.onNodeWithTag("menuCopyLink").performClick()
        compose.waitForIdle()
        val clip = compose.runOnUiThread {
            context.getSystemService(ClipboardManager::class.java).primaryClip?.getItemAt(0)?.text?.toString()
        }
        assertEquals(KnowledgeRoutes.openLink(item.path), clip)
    }

    @Test
    fun makeACopyOfAVersion() {
        val version = NoteVersion("v1", System.currentTimeMillis() - 60_000, "", true, VersionReason.FIRST, null, null, 5)
        val source = object : VersionSource {
            override val kind = VersionSourceKind.NOTE
            override fun versions() = listOf(version)
            override fun content(version: NoteVersion, changes: Boolean): VersionContent = VersionContent.Text("Older")
            override fun restore(version: NoteVersion) = Unit
            override fun name(version: NoteVersion, name: String) = Unit
        }
        var copied: NoteVersion? = null
        compose.setContent { InksteadTheme { VersionHistoryDialog(source, onRestored = {}, onClose = {}, onMakeCopy = { copied = it }) } }
        compose.waitForTag("historyVersion")
        compose.onNodeWithTag("historyVersion").performClick()
        compose.waitForTag("historyCopy")
        compose.onNodeWithTag("historyCopy").performClick()
        compose.waitUntil(5_000) { copied != null }
        assertEquals("v1", copied?.id)
    }

    @Test
    fun theAppIconOffersANewVoiceNote() {
        val shortcuts = ShortcutManagerCompat.getShortcuts(context, ShortcutManagerCompat.FLAG_MATCH_MANIFEST)
        val voice = shortcuts.firstOrNull { it.id == "voice_note" }
        assertTrue("no voice_note shortcut in ${shortcuts.map { it.id }}", voice != null)
        assertEquals(KnowledgeRoutes.Link.Record, KnowledgeRoutes.parseLink(voice!!.intent.data.toString()))
    }

    @Test
    fun aQuickCaptureMovesToAFolder() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val lib = FlowLibrary("capture-okr")
        try {
            lib.repository.library.createFolder("", "Lab")
            compose.setContent {
                CompositionLocalProvider(LocalInkRepository provides lib.repository, LocalAppSettings provides AppSettings.inMemory()) {
                    InksteadTheme {
                        QuickCaptureScreen("note", "shortcut", locked = false, firstTime = true, onOpenInApp = {}, onClose = {}, openRepository = { lib.repository })
                    }
                }
            }
            compose.waitForTag("captureMove", 20_000)
            compose.onNodeWithTag("captureMove").performClick()
            // It starts in the capture's own folder, Inbox.
            compose.waitForText(context.getString(R.string.move_up))
            compose.onNode(hasText(context.getString(R.string.move_up)) and hasAnyAncestor(hasTestTag("moveList"))).performClick()
            compose.waitForText("Lab")
            compose.onNode(hasText("Lab") and hasAnyAncestor(hasTestTag("moveList"))).performClick()
            compose.onNodeWithTag("moveHere").performClick()
            compose.waitOrSay("the capture in Lab") { lib.repository.library.listFolder("Lab", SortOrder.Default).size == 1 }
        } finally {
            lib.delete()
        }
    }

    /** The real note, its real history and the copy that is made, on the native core. */
    @Test
    fun theCopyIsANewNoteWithTheOldText() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val lib = FlowLibrary("history-okr")
        try {
            val library = lib.repository.library
            val path = library.createNote("", "Waves").path
            val history = HistoryBridge.of(library)
            library.openNote(path).apply {
                setText("# Waves\n\n$OLD\n")
                save()
            }
            history.checkpointNote(path)
            val version = history.noteVersions(path).firstOrNull { OLD in history.versionText(path, it.id) }
            assertTrue("the core kept no version with the old text", version != null)
            library.openNote(path).apply {
                setText("# Waves\n\n$NEW\n")
                save()
            }
            val oldText = history.versionText(path, version!!.id)
            assertFalse(NEW in oldText)

            compose.startApp(lib)
            compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
            if (exists("bottomBar")) {
                compose.onNode(hasText(context.getString(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
            }
            compose.openAllNotes()
            compose.waitForTag("item-Waves")
            compose.onNodeWithTag("item-Waves").performClick()
            compose.waitForTag("markdownEditor")
            compose.onNodeWithTag("noteMore").performSemanticsAction(SemanticsActions.OnClick)
            compose.waitForTag("versionHistory")
            compose.onNodeWithTag("versionHistory").performSemanticsAction(SemanticsActions.OnClick)
            compose.waitForTag("historyVersion")
            // Newest first: the row of the version with the old text.
            val at = history.noteVersions(path).indexOfFirst { it.id == version.id }
            compose.onAllNodesWithTag("historyVersion")[at].performScrollTo().performClick()
            compose.waitForTag("historyCopy")
            compose.onNodeWithTag("historyCopy").performClick()

            fun copies() = library.listFolder("", SortOrder.Default).filter { it.name.startsWith("Waves (") }
            compose.waitOrSay("the copy") { copies().size == 1 }
            assertEquals(oldText, library.openNote(copies().single().path).text())
            // The note itself keeps its new text.
            assertTrue(NEW in library.openNote(path).text())
            compose.waitForText(context.getString(R.string.action_open))
        } finally {
            lib.delete()
        }
    }

    private companion object {
        const val OLD = "A wave carries energy."
        const val NEW = "Light is a wave too."
    }
}
