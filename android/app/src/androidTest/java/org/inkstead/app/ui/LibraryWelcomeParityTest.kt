// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.os.Handler
import android.os.Looper
import androidx.appcompat.app.AppCompatDelegate
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.SortOrder
import org.inkstead.app.library.SyncedSettings
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LibraryWelcomeParityTest {
    @get:Rule
    val compose = createComposeRule()

    private val repository = InkRepository(
        StubCore(), "library-welcome-parity", null, { null },
        { Handler(Looper.getMainLooper()).post(it) },
    )
    private val library get() = repository.library
    private val settings = AppSettings.inMemory()
    private val snackbar = SnackbarHostState()

    private fun showFolder(path: String) {
        compose.setContent {
            InksteadTheme {
                LibraryScreen(repository, settings, path, snackbar, onOpen = {}, onFolder = {})
            }
        }
    }

    @Test
    fun clearRecentFromTheListAndStripKeepsTheNote() {
        val note = library.createNote("", "Biology")
        library.markOpened(note.path)
        val showRecent = mutableStateOf(true)
        compose.setContent {
            InksteadTheme {
                if (showRecent.value) RecentScreen(repository, onOpen = {}, snackbar = snackbar)
                else LibraryScreen(repository, settings, "", snackbar, onOpen = {}, onFolder = {})
            }
        }
        compose.waitForTag("recentList")
        compose.onNodeWithTag("clearRecent").performClick()
        compose.waitForTag("emptyState")
        assertEquals(note.path, library.item(note.path).path)

        compose.runOnIdle {
            library.markOpened(note.path)
            showRecent.value = false
        }
        compose.waitForTag("recentStrip")
        compose.onNodeWithTag("clearRecent").performClick()
        compose.waitForNoTag("recentStrip")
        compose.onNodeWithTag("item-Biology").assertExists()
    }

    @Test
    fun emptyFolderMovesSelectedNotesFromAnotherFolder() {
        val source = library.createFolder("", "Source")
        val target = library.createFolder("", "Target")
        val note = library.createNote(source.path, "Biology")
        val other = library.createNote(source.path, "Physics")
        showFolder(target.path)

        compose.waitForTag("emptyState")
        compose.onNodeWithText(text(R.string.move_here)).performClick()
        compose.onNodeWithTag("moveHereConfirm").assertIsNotEnabled()
        val candidate = "moveHereItem-${note.path}"
        compose.waitForTag(candidate)
        compose.onNodeWithTag(candidate).performClick()
        compose.onNodeWithTag("moveHereConfirm").performClick()

        compose.waitForTag("item-Biology")
        assertEquals(listOf(other.path), library.listFolder(source.path, SortOrder.Default).map { it.path })
        assertEquals("Target/Biology.md", library.item("Target/Biology.md").path)
    }

    @Test
    fun newFolderClashLetsTheUserEditTheOriginalName() {
        val parent = library.createFolder("", "Classes")
        library.createFolder(parent.path, "Biology")
        showFolder(parent.path)

        compose.waitForTag("newButton")
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Folder").performClick()
        compose.onNodeWithTag("nameField").performTextReplacement("Biology")
        compose.onNodeWithTag("nameConfirm").performClick()
        compose.waitForTag("nameClashUse")
        assertEquals(listOf("Biology"), library.listFolder(parent.path, SortOrder.Default).map { it.name })

        compose.onNodeWithTag("nameClashEdit").performClick()
        compose.onNodeWithTag("nameField").assertTextContains("Biology")
        compose.onNodeWithTag("nameField").performTextReplacement("Botany")
        compose.onNodeWithTag("nameConfirm").performClick()
        compose.waitForTag("item-Botany")
    }

    @Test
    fun renameUsesTheSuggestedNameOnlyWhenAccepted() {
        val original = library.createNote("", "Botany")
        val other = library.createNote("", "Biology")
        val saved = mutableStateOf(false)
        compose.setContent {
            InksteadTheme {
                if (!saved.value) {
                    LibraryNameDialog(repository, "", onDismiss = {}, onError = {}, item = original) {
                        saved.value = true
                    }
                }
            }
        }
        compose.onNodeWithTag("nameField").performTextReplacement("Biology")
        compose.onNodeWithTag("nameConfirm").performClick()
        compose.waitForTag("nameClashUse")
        compose.onNodeWithTag("nameClashUse").assertTextContains("Biology (2)", substring = true)
        assertEquals(original.path, library.item(original.path).path)
        compose.onNodeWithTag("nameClashUse").performClick()
        compose.waitUntil(5_000) { saved.value }
        assertEquals(setOf(other.path, "Biology (2).md"), library.listFolder("", SortOrder.Default).map { it.path }.toSet())
    }

    @Test
    fun welcomeOffersThreeLanguagesAndSavesTheChoiceBeforeStarting() {
        val previous = AppCompatDelegate.getApplicationLocales()
        val written = mutableMapOf<String, String>()
        settings.syncWriter = { key, value -> written[key] = value }
        try {
            compose.setContent {
                CompositionLocalProvider(LocalAppSettings provides settings) {
                    InksteadTheme { FirstRun(folderOffered = false) {} }
                }
            }
            compose.onNodeWithTag("onboardingLanguage")
                .assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.ContentDescription))
                .assert(SemanticsMatcher.keyNotDefined(SemanticsProperties.Text))
                .performScrollTo()
                .performClick()
            compose.onNodeWithTag("onboarding-language-English").assertTextContains("English")
            compose.onNodeWithTag("onboarding-language-Dutch").assertTextContains("Nederlands")
            compose.onNodeWithTag("onboarding-language-Arabic").assertTextContains("العربية")
            compose.onNodeWithTag("onboarding-language-Dutch").performClick()
            compose.waitForNoTag("onboarding-language-Dutch")
            compose.runOnIdle { assertEquals("\"nl\"", written[SyncedSettings.LANGUAGE]) }
            compose.onNodeWithTag("onboardingStart").performScrollTo().performClick()
            compose.waitForTag("onboarding-device")
        } finally {
            compose.runOnIdle { AppCompatDelegate.setApplicationLocales(previous) }
        }
    }
}
