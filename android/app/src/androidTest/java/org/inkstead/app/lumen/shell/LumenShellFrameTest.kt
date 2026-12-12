// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.library.SortOrder
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppFrame
import org.inkstead.app.ui.AppLayout
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The Lumen shell (LumenArea.Shell): with the flag on the phone has Today, Notes and Search and Back from Search
 * returns to Notes; the tablet's drawer opens Today; with the flag off the frame is the one before. The phone layout is
 * composed at any window width, so this runs on the tablet emulator too.
 */
@RunWith(AndroidJUnit4::class)
class LumenShellFrameTest {
    @get:Rule
    val compose = createAndroidComposeRule<androidx.activity.ComponentActivity>()

    private val version = CoreBridge.Version("9.9.9", isNative = true)
    private val fixture = FlowLibrary("lumen-shell-frame")

    @After fun cleanUp() = fixture.delete()

    private fun frame(layout: AppLayout, shell: Boolean, extraPlaces: Boolean = false, also: List<LumenArea> = emptyList()) {
        val settings = AppSettings.inMemory()
        settings.lumen.set(LumenArea.Shell, shell)
        settings.lumen.set(LumenArea.ExtraPlaces, extraPlaces)
        also.forEach { settings.lumen.set(it, true) }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides fixture.repository) {
                InksteadTheme { AppFrame(layout) { version } }
            }
        }
    }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    private fun none(tag: String) = assertTrue(tag, compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isEmpty())

    @Test
    fun thePhoneHasTodayNotesAndSearch() {
        frame(AppLayout.BottomBar, shell = true)
        waitForTag("notesHome")
        listOf("tab-Today", "tab-Notes", "tab-Search").forEach { compose.onNodeWithTag(it).assertIsDisplayed() }
        compose.onNodeWithTag("tab-Notes").assertIsSelected()
        // The places outside the first Lumen release are hidden.
        listOf("tab-Study", "tab-Tasks", "tab-Voice").forEach(::none)
    }

    @Test
    fun onlyCompactLumenTasksReplacesTheTopBar() {
        frame(AppLayout.BottomBar, shell = true, extraPlaces = true, also = listOf(LumenArea.Tasks))
        waitForTag("notesHome")
        compose.onNodeWithTag("tab-Tasks").performClick()
        waitForTag("tasksScreen")
        compose.onNodeWithTag("tab-Tasks").assertIsSelected()
        compose.onNodeWithTag("bottomBar").assertIsDisplayed()
        if (org.inkstead.app.ui.TestWindow.compact) none("quickOpen") else waitForTag("quickOpen")
        compose.onNodeWithTag("tab-Today").performClick()
        waitForTag("todaySettings")
    }

    @Test
    fun classicTasksKeepsTheShellBar() {
        frame(AppLayout.BottomBar, shell = true, extraPlaces = true)
        waitForTag("notesHome")
        compose.onNodeWithTag("tab-Tasks").performClick()
        waitForTag("tasksScreen")
        compose.onNodeWithTag("quickOpen").assertIsDisplayed()
    }

    @Test
    fun backFromSearchReturnsToNotes() {
        frame(AppLayout.BottomBar, shell = true)
        waitForTag("notesHome")
        compose.onNodeWithTag("tab-Search").performClick()
        waitForTag("search")
        compose.onNodeWithTag("tab-Search").assertIsSelected()
        // The system Back through the activity's dispatcher, where the gesture's callbacks are. Not as a key: Search
        // focuses its field, and where the soft keyboard then shows (the tablet emulator), the first Back key only
        // closes the keyboard, as it does for people.
        compose.runOnUiThread { compose.activity.onBackPressedDispatcher.onBackPressed() }
        waitForTag("notesHome")
        compose.onNodeWithTag("tab-Notes").assertIsSelected()
    }

    @Test
    fun settingsIsOnTodaysBar() {
        frame(AppLayout.BottomBar, shell = true)
        waitForTag("notesHome")
        compose.onNodeWithTag("tab-Today").performClick()
        waitForTag("todaySettings")
        compose.onNodeWithTag("todaySettings").assertIsDisplayed()
    }

    @Test
    fun theBarKeepsTheTitleOfAPlaceWithoutItsOwn() {
        // The old Today has its title only in the bar.
        frame(AppLayout.BottomBar, shell = true)
        waitForTag("notesHome")
        compose.onNodeWithTag("tab-Today").performClick()
        waitForTag("barTitle")
    }

    @Test
    fun theBarLeavesOutATitleThePlaceDrawsItself() {
        // The Lumen Today draws "Today" large, so the bar has no title (LumenShell.ownsTitle).
        frame(AppLayout.BottomBar, shell = true, also = listOf(LumenArea.Today))
        waitForTag("notesHome")
        compose.onNodeWithTag("tab-Today").performClick()
        waitForTag("todaySettings")
        none("barTitle")
    }

    @Test
    fun theTabletsNewOpensTheLibrarysNewMenu() {
        // With the Lumen library, New in the rail or the drawer is the library's own menu (LumenNewMenuEntries):
        // only that menu has Import.
        frame(AppLayout.Sidebar, shell = true, also = listOf(LumenArea.Library))
        waitForTag("newButton")
        compose.onAllNodesWithTag("newButton")[0].performClick()
        waitForTag("new-Import")
        compose.onNodeWithTag("new-Notebook").assertIsDisplayed()
    }

    @Test
    fun theBrandedFieldOpensSearchAndKeepsNotesHomeForBack() {
        frame(AppLayout.BottomBar, shell = true, extraPlaces = true, also = listOf(LumenArea.Library))
        waitForTag("topSearch")
        compose.onNodeWithTag("topSearch").performClick()
        waitForTag("search")
        compose.onNodeWithTag("placeBack").performClick()
        waitForTag("notesHome")
        compose.onNodeWithTag("tab-Notes").assertIsSelected()
    }

    @Test
    fun searchPreservesTheFiveTabsAndNotesScroll() {
        frame(AppLayout.BottomBar, shell = true, extraPlaces = true, also = listOf(LumenArea.Library, LumenArea.Search))
        waitForTag("home-trash")
        val trash = compose.onNodeWithTag("home-trash")
        trash.performScrollTo()
        val before = trash.fetchSemanticsNode().boundsInRoot.top
        compose.onNodeWithTag("topSearch").performClick()
        waitForTag("searchBack")
        none("placeBack")
        for (tab in LumenShell.phoneTabs(true)) compose.onNodeWithTag("tab-${tab.name}").assertIsDisplayed()
        compose.onNodeWithTag("tab-Notes").assertIsSelected()
        compose.onNodeWithTag("searchBack").performClick()
        waitForTag("home-trash")
        compose.waitForIdle()
        org.junit.Assert.assertEquals(before, trash.fetchSemanticsNode().boundsInRoot.top, 1f)
        compose.onNodeWithTag("frameMore").performClick()
        compose.onNodeWithTag("quickOpen").assertIsDisplayed()
        compose.onNodeWithTag("frameSettings").assertIsDisplayed()
    }

    @Test
    fun tabletUtilitiesKeepWorkingRailDestinations() {
        frame(AppLayout.Sidebar, shell = true, extraPlaces = true, also = listOf(LumenArea.Settings, LumenArea.Sync))
        compose.waitUntil(5_000) {
            listOf("sidebarSettings", "railSettings").any { compose.onAllNodesWithTag(it).fetchSemanticsNodes().isNotEmpty() }
        }
        val drawer = compose.onAllNodesWithTag("sidebarSettings").fetchSemanticsNodes().isNotEmpty()
        compose.onNodeWithTag(if (drawer) "sidebarSettings" else "railSettings").performClick()
        waitForTag("lumenSettingsList")
        compose.onNodeWithTag("railSync").performClick()
        waitForTag("syncBack")
        compose.onNodeWithTag("rail-Notes").performScrollTo().performClick()
        waitForTag(if (drawer) "sidebarSettings" else "railSettings")
        compose.waitForIdle()
        none("syncBack")
        none("lumenSettingsList")
    }

    @Test
    fun theTabletPencilCreatesInsideTheSelectedFolder() {
        val library = fixture.repository.library
        val folder = library.createFolder("", "Seminar")
        frame(AppLayout.Sidebar, shell = true, also = listOf(LumenArea.Library))
        waitForTag("newButton")
        if (compose.onAllNodesWithTag("openDrawer").fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("openDrawer").performClick()
        }
        waitForTag("folder-Seminar")
        compose.onNode(hasText("Seminar") and hasAnyAncestor(hasTestTag("folder-Seminar"))).performScrollTo().performClick()
        waitForTag("emptyState")
        compose.waitForIdle()
        compose.onAllNodesWithTag("newButton").assertCountEquals(1)
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Note").performClick()
        waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement("Reading list")
        compose.onNodeWithTag("nameConfirm").performClick()
        waitForTag("markdownEditor")
        none("wsStrip")
        assertTrue(library.listFolder(folder.path, SortOrder.Default).any { it.path == "Seminar/Reading list.md" })
    }

    @Test
    fun theTabletDrawerOrRailOpensToday() {
        frame(AppLayout.Sidebar, shell = true)
        // An expanded window has the drawer, a medium one the rail with Today in it.
        compose.waitUntil(5_000) {
            compose.onAllNodesWithTag("sidebar-today").fetchSemanticsNodes().isNotEmpty() ||
                compose.onAllNodesWithTag("rail-Today").fetchSemanticsNodes().isNotEmpty()
        }
        val drawer = compose.onAllNodesWithTag("sidebar-today").fetchSemanticsNodes().isNotEmpty()
        compose.onNodeWithTag(if (drawer) "sidebar-today" else "rail-Today").performClick()
        compose.onNodeWithTag(if (drawer) "sidebar-today" else "rail-Today").assertIsSelected()
        none("rail-Study")
    }

    @Test
    fun withTheFlagOffThePhoneFrameIsTheOneBefore() {
        frame(AppLayout.BottomBar, shell = false)
        waitForTag("notesHome")
        none("tab-Today")
        // The five tabs of the frame before the Lumen shell.
        compose.onNode(hasText("Study") and hasAnyAncestor(hasTestTag("bottomBar")), useUnmergedTree = true).assertIsDisplayed()
    }

    @Test
    fun tagsHideUnderTheShellUntilExtraPlacesAreOn() {
        frame(AppLayout.BottomBar, shell = true)
        waitForTag("notesHome")
        waitForTag("home-allNotes")
        none("home-tags")
    }

    @Test
    fun extraPlacesBringTagsBack() {
        frame(AppLayout.BottomBar, shell = true, extraPlaces = true)
        waitForTag("notesHome")
        waitForTag("home-tags")
    }

    @Test
    fun withTheShellOffTagsStay() {
        frame(AppLayout.BottomBar, shell = false)
        waitForTag("notesHome")
        waitForTag("home-tags")
    }
}
