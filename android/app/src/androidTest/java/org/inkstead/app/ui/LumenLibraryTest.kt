// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.lumen.LumenArea
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The Lumen library behind its flag (LumenFlags library): on, the phone's Notes home, a folder and Recent draw the
 * Lumen screens with the old tags; off, nothing changes. The phone layout is composed at any window width.
 */
@RunWith(AndroidJUnit4::class)
class LumenLibraryTest {

    @get:Rule
    val compose = createComposeRule()

    private val version = CoreBridge.Version("9.9.9", isNative = true)

    private fun start(lumen: Boolean) {
        val settings = AppSettings.inMemory().also { it.lumen.set(LumenArea.Library, lumen) }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme { AppFrame(AppLayout.BottomBar) { version } }
            }
        }
        waitForTag("notesHome")
    }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    private fun has(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun flagOnDrawsTheLumenHomeWithTheSameRows() {
        start(lumen = true)
        assertTrue(has("lumenLargeTitle"))
        listOf("homeSync", "homeSearch", "home-recent", "home-pinned", "home-allNotes", "home-trash").forEach {
            compose.onNodeWithTag(it).performScrollTo().assertIsDisplayed()
        }
        compose.onNodeWithTag("newButton").assertIsDisplayed()
    }

    @Test
    fun flagOffKeepsTheOldHome() {
        start(lumen = false)
        assertTrue(!has("lumenLargeTitle"))
        compose.onNodeWithTag("homeSearch").assertIsDisplayed()
    }

    @Test
    fun anEmptyFolderAndRecentShowTheLumenEmptyBlock() {
        start(lumen = true)
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-More").performClick()
        // More opens All notes with its New menu, in the Lumen order.
        waitForTag("new-Folder")
        compose.onNodeWithTag("new-Folder").performClick()
        waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement("Physics")
        compose.onNodeWithTag("nameConfirm").performClick()
        waitForTag("lumenEmpty")

        compose.onNodeWithTag("placeBack").performClick()
        waitForTag("homeFolder-Physics")
        compose.onNodeWithTag("home-recent").performScrollTo().performClick()
        waitForTag("lumenEmpty")
    }
}
