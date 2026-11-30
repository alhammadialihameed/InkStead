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
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.library.SortOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Flow 1's owner-kept rows on the stub library: Move here on an empty folder, the name clash, I only have PDFs. */
@RunWith(AndroidJUnit4::class)
class OwnerKeptLibraryUiTest {
    @get:Rule
    val compose = createComposeRule()

    private val repository = InkRepository.inMemory()

    @Before
    fun start() {
        compose.runOnUiThread {
            repository.library.createFolder("", "Physics")
            repository.library.createNote("", "Waves")
        }
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides repository) {
                InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
        if (exists("bottomBar")) compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        compose.openAllNotes()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun names(folder: String) = compose.runOnUiThread { repository.library.listFolder(folder, SortOrder.Default).map { it.name } }

    @Test
    fun anEmptyFolderMovesNotesHere() {
        // A new folder opens at once, empty (flow 1).
        compose.onNodeWithTag("newButton").performClick()
        compose.waitForTag("new-Folder")
        compose.onNodeWithTag("new-Folder").performClick()
        compose.waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement("Optics")
        compose.onNodeWithTag("nameConfirm").performClick()
        compose.waitForTag("emptyTertiary")
        compose.onNodeWithTag("emptyTertiary").performClick()
        compose.waitForTag("moveHere")
        compose.waitForTag("moveHereItem-Waves")
        compose.onNodeWithTag("moveHereItem-Waves").performClick()
        compose.onNodeWithTag("moveHereGo").performClick()
        compose.waitForNoTag("moveHere")
        compose.waitUntil(5_000) { "Waves" in names("Optics") }
    }

    @Test
    fun aTakenNameOffersTheNextFreeOne() {
        compose.onNodeWithTag("newButton").performClick()
        compose.waitForTag("new-Folder")
        compose.onNodeWithTag("new-Folder").performClick()
        compose.waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement("Physics")
        compose.onNodeWithTag("nameConfirm").performClick()
        compose.waitForTag("nameClash")
        compose.onNodeWithTag("nameClashUse").performClick()
        compose.waitUntil(5_000) { "Physics (2)" in names("") }
        assertTrue("Physics (2)" in names(""))
    }

    @Test
    fun anotherAppsStepsOfferOnlyPdfs() {
        compose.waitForTag("importButton")
        compose.onNodeWithTag("importButton").performClick()
        compose.waitForTag("importApp-Goodnotes")
        compose.onNodeWithTag("importApp-Goodnotes").performScrollTo().performClick()
        compose.waitForTag("importOnlyPdfs")
    }

    @Test
    fun aTakenNameCanBeChangedInstead() {
        compose.onNodeWithTag("newButton").performClick()
        compose.waitForTag("new-Folder")
        compose.onNodeWithTag("new-Folder").performClick()
        compose.waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement("Physics")
        compose.onNodeWithTag("nameConfirm").performClick()
        compose.waitForTag("nameClashOther")
        compose.onNodeWithTag("nameClashOther").performClick()
        // The name dialog again, with the taken name in it.
        compose.waitForTag("nameField")
        val field = compose.onNodeWithTag("nameField").fetchSemanticsNode().config.getOrNull(SemanticsProperties.EditableText)?.text
        assertEquals("Physics", field)
        compose.onNodeWithTag("nameField").performTextReplacement("Chemistry")
        compose.onNodeWithTag("nameConfirm").performClick()
        compose.waitUntil(5_000) { "Chemistry" in names("") }
        assertFalse("Physics (2)" in names(""))
    }
}
