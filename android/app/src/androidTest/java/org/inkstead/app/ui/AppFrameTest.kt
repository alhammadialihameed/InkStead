// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class AppFrameTest {

    @get:Rule
    val compose = createComposeRule()

    private val version = CoreBridge.Version("9.9.9", isNative = true)

    @Test
    fun tabletShowsSidebarAndCoreVersionInSettings() {
        compose.setContent { InksteadTheme { AppFrame(AppLayout.Sidebar) { version } } }

        compose.onNodeWithTag("sidebar").assertIsDisplayed()
        compose.onNodeWithTag("libraryGrid").assertIsDisplayed()
        compose.onNodeWithText("Voice notes").assertIsDisplayed()

        compose.onNodeWithContentDescription("Settings").performClick()
        compose.onNodeWithTag("coreVersion").assertTextContains("9.9.9")
    }

    @Test
    fun phoneShowsBottomBarWithFiveTabs() {
        compose.setContent { InksteadTheme { AppFrame(AppLayout.BottomBar) { version } } }

        compose.onNodeWithTag("bottomBar").assertIsDisplayed()
        listOf("Today", "Notes", "Study", "Tasks", "Voice").forEach {
            compose.onNodeWithText(it).assertIsDisplayed()
        }
        compose.onNodeWithTag("libraryGrid").assertIsDisplayed()
    }

    @Test
    fun newNotebookOpensTheEditor() {
        compose.setContent { InksteadTheme { AppFrame(AppLayout.Sidebar) { version } } }

        compose.onNodeWithTag("newNotebook").performClick()
        compose.onNodeWithTag("notebookEditor").assertIsDisplayed()
        compose.onNodeWithTag("pageContext").assertTextContains("Page 1 of 1")
    }
}
