// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

import android.os.Handler
import android.os.Looper
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.ink.StubCore
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LibraryScreen
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.Place
import org.inkstead.inkdesign.LocalReduceMotion
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** The large title of a place moves into the shell's bar as the page scrolls, and the library opens at that title. */
@RunWith(AndroidJUnit4::class)
class LumenTitleCollapseFrameTest {
    @get:Rule
    val compose = createComposeRule()

    private fun count(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().size

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) { count(tag) > 0 }

    private fun frame(reduceMotion: Boolean = false, content: @androidx.compose.runtime.Composable () -> Unit) {
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides AppSettings.inMemory(), LocalReduceMotion provides reduceMotion) {
                InksteadTheme {
                    LumenTabletFrame(
                        nav = LumenNav.Rail,
                        place = Place.AllNotes,
                        root = Place.AllNotes,
                        extraPlaces = false,
                        title = "All notes",
                        ownsTitle = true,
                        sidebar = {},
                        placeContent = { content() },
                        overlays = {},
                        snackbar = SnackbarHostState(),
                        backEnabled = false,
                        onPlace = {},
                        onQuickOpen = {},
                        onOpenSettings = {},
                        newButton = {},
                        actions = {},
                    )
                }
            }
        }
    }

    @androidx.compose.runtime.Composable
    private fun Page() = LazyColumn(Modifier.fillMaxSize().testTag("page")) {
        item { Text("All notes", modifier = Modifier.testTag("large").lumenLargeTitle()) }
        items(60) { Text("Row $it", modifier = Modifier.height(48.dp)) }
    }

    @Test
    fun theTitleMovesIntoTheBarAndBack() {
        frame { Page() }
        compose.onNodeWithTag("large").assertIsDisplayed()
        assertEquals(0, count("barTitle"))

        compose.onNodeWithTag("page").performScrollToIndex(40)
        waitForTag("barTitle")
        compose.onNodeWithTag("barTitle").assertIsDisplayed()

        compose.onNodeWithTag("page").performScrollToIndex(0)
        compose.waitUntil(5_000) { count("barTitle") == 0 }
        compose.onNodeWithTag("large").assertIsDisplayed()
    }

    @Test
    fun withReduceMotionTheTitleLeavesTheBarAtOnce() {
        frame(reduceMotion = true) { Page() }
        compose.onNodeWithTag("page").performScrollToIndex(40)
        waitForTag("barTitle")
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag("page").performScrollToIndex(0)
        // A fade would keep the title composed for its 160 ms or more.
        repeat(4) { compose.mainClock.advanceTimeByFrame() }
        assertEquals(0, count("barTitle"))
    }

    @Test
    fun aPageWithoutALargeTitleKeepsItInTheBar() {
        frame { LumenNoLargeTitle() }
        waitForTag("barTitle")
    }

    @Test
    fun theLibraryStaysAtItsTitleWhenRecentAndTheCardArriveLate() {
        val repository = InkRepository(StubCore(), "lumen-title-collapse", null, { null }, { Handler(Looper.getMainLooper()).post(it) })
        val notes = (1..30).map { repository.library.createNote("", "Note $it") }
        val settings = AppSettings.inMemory().also {
            it.lumen.set(LumenArea.Shell, true)
            it.lumen.set(LumenArea.Library, true)
        }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme { LibraryScreen(repository, settings, "", SnackbarHostState(), onOpen = {}, onFolder = {}) }
            }
        }
        waitForTag("lumenLargeTitle")
        // The card first, then Recent: the order in which the title used to go in above the card.
        compose.runOnIdle { settings.updateReadyCard(true) }
        compose.waitForIdle()
        compose.onNodeWithTag("lumenLargeTitle").assertIsDisplayed()
        kotlinx.coroutines.runBlocking { repository.markRecent(notes.first().path) }
        waitForTag("recentStrip")
        compose.onNodeWithTag("lumenLargeTitle").assertIsDisplayed()
        assertEquals(1, count("lumenLargeTitle"))
    }
}
