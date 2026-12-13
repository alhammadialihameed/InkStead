// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.encryption.AppLockBridge
import org.inkstead.app.encryption.EncryptionBridge
import org.inkstead.app.lumen.LumenArea
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * All notes keeps its last list to draw it in the first frame when it comes back. After a notebook is locked or a
 * note encrypted elsewhere, that first frame must not show the old title or preview, with Lumen off and on.
 */
@RunWith(AndroidJUnit4::class)
class LockedListingCacheTest {
    @get:Rule val compose = createComposeRule()
    private val library = FlowLibrary("locked-listing")

    @After fun cleanUp() = library.delete()

    @Test fun aLockedNotebookLeavesNoOldTitleInAllNotes() = check(lumen = false)

    @Test fun aLockedNotebookLeavesNoOldTitleInLumenAllNotes() = check(lumen = true)

    private fun check(lumen: Boolean) {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val repository = library.repository
        val lib = repository.library
        val book = lib.createNotebookIn("", "Lab secret")
        val note = lib.createNote("", "Diary")
        lib.openNote(note.path).apply { setText("Quiet harbour words\n"); save() }
        val settings = AppSettings.inMemory().apply { this.lumen.set(LumenArea.Library, lumen) }
        val shown = mutableStateOf(true)
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides repository, LocalAppSettings provides settings) {
                InksteadTheme {
                    if (shown.value) LibraryScreen(repository, settings, "", SnackbarHostState(), onOpen = {}, onFolder = {})
                }
            }
        }
        compose.waitForText("Lab secret")
        val preview = runCatching { compose.waitForText("Quiet harbour", 3_000) }.isSuccess
        compose.runOnIdle { shown.value = false }
        compose.waitForIdle()

        val before = compose.runOnIdle { repository.encryptionRevision }
        val encryption = requireNotNull(EncryptionBridge.support?.service(lib)) { "no encryption in the native core" }
        encryption.setUp("correct horse battery staple", recoveryCode = false)
        encryption.encrypt(note.path)
        val locks = requireNotNull(AppLockBridge.support?.locks(lib)) { "no locked notebooks in the native core" }
        locks.lock(book.path)
        locks.lockAll()
        compose.waitOrSay("the lock to reach the app", 10_000) { repository.encryptionRevision > before }

        compose.runOnIdle { shown.value = true }
        compose.waitForIdle()
        assertTrue("old title in the first frame", compose.onAllNodesWithText("Lab secret", substring = true).fetchSemanticsNodes().isEmpty())
        if (preview) {
            assertTrue("old preview in the first frame",
                compose.onAllNodesWithText("Quiet harbour", substring = true).fetchSemanticsNodes().isEmpty())
        }
        // And not later either, once the list is read again.
        if (!lumen) compose.waitForText(text(org.inkstead.app.R.string.applock_locked_notebook)) else Thread.sleep(2_000)
        compose.waitForIdle()
        assertTrue(compose.onAllNodesWithText("Lab secret", substring = true).fetchSemanticsNodes().isEmpty())
    }
}
