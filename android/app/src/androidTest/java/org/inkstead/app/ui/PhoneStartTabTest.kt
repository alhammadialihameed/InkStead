// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Where the phone opens (Ali 2026-11-26, as on the iPhone): on Notes for a new or empty library, otherwise on the last
 * tab used; the tabs are Notes, Today, Study, Tasks, Voice. On the stub core, so the library starts empty.
 */
@RunWith(AndroidJUnit4::class)
class PhoneStartTabTest {

    @get:Rule
    val compose = createComposeRule()

    private val version = CoreBridge.Version("9.9.9", isNative = true)
    private val settings = AppSettings.inMemory()

    private fun start() {
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme { AppFrame(AppLayout.BottomBar) { version } }
            }
        }
    }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    private fun tab(label: String) = compose.onNode(hasText(label) and hasAnyAncestor(hasTestTag("bottomBar")), useUnmergedTree = true)

    @Test
    fun anEmptyLibraryOpensOnNotesEvenAfterToday() {
        settings.phoneTab = PhoneTab.Today.name
        start()
        waitForTag("notesHome")
        compose.waitUntil(5_000) { settings.phoneTab == PhoneTab.Notes.name }
    }

    @Test
    fun theTabShownIsRemembered() {
        start()
        waitForTag("notesHome")
        tab("Today").performClick()
        waitForTag("todaySettings")
        compose.waitUntil(5_000) { settings.phoneTab == PhoneTab.Today.name }
    }

    @Test
    fun notesIsFirstAndTodaySecond() {
        start()
        waitForTag("bottomBar")
        val x = listOf("Notes", "Today", "Study", "Tasks", "Voice").map { tab(it).fetchSemanticsNode().boundsInRoot.left }
        assertEquals(x.sorted(), x)
        assertTrue(x.distinct().size == 5)
    }
}
