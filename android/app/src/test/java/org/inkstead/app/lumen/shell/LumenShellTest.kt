// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

import org.inkstead.app.knowledge.KnowledgeRoutes
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppLayout
import org.inkstead.app.ui.Place
import org.inkstead.app.ui.WidthClass
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The Lumen shell's rules: the navigation of each width, the places it lists, and where Back goes. */
class LumenShellTest {
    @Test fun searchKeepsEachOriginSelectedOnlyWhenItIsNotATab() {
        val five = LumenShell.phoneTabs(true)
        for (origin in five) {
            val page = LumenShell.phoneSelection(origin, Place.Search, five)
            assertEquals(LumenTab.Search, page)
            assertEquals(origin, LumenShell.barSelection(origin, page, five))
        }
        assertEquals(LumenTab.Search, LumenShell.barSelection(LumenTab.Notes, LumenTab.Search, LumenShell.phoneTabs(false)))
    }

    private val folder = Place.Folder("Physics/Lectures")

    @Test
    fun eachWidthHasItsNavigation() {
        assertEquals(LumenNav.Bar, LumenNav.of(WidthClass.Compact))
        assertEquals(LumenNav.Rail, LumenNav.of(WidthClass.Medium))
        assertEquals(LumenNav.Drawer, LumenNav.of(WidthClass.Expanded))
        // A medium window gets the rail, so its library starts at All notes, not the phone's Notes home.
        assertEquals(AppLayout.BottomBar, LumenShell.appLayout(WidthClass.Compact))
        assertEquals(AppLayout.Sidebar, LumenShell.appLayout(WidthClass.Medium))
        assertEquals(AppLayout.Sidebar, LumenShell.appLayout(WidthClass.Expanded))
    }

    @Test
    fun thePhoneShowsTodayNotesAndSearchWithoutTheExtraPlaces() {
        assertEquals(listOf(LumenTab.Today, LumenTab.Notes, LumenTab.Search), LumenShell.phoneTabs(extraPlaces = false))
        assertEquals(listOf(LumenTab.Today, LumenTab.Notes, LumenTab.Search), LumenShell.railTabs(extraPlaces = false))
        for (tabs in listOf(LumenShell.phoneTabs(false), LumenShell.railTabs(false))) {
            assertFalse(tabs.any { it.extra })
        }
    }

    @Test
    fun theExtraPlacesBringBackTheirTabs() {
        val phone = LumenShell.phoneTabs(extraPlaces = true)
        assertEquals(listOf(LumenTab.Today, LumenTab.Notes, LumenTab.Study, LumenTab.Tasks, LumenTab.Voice), phone)
        // Material's bar has five places at most.
        assertTrue(phone.size <= 5)
        assertEquals(LumenTab.entries, LumenShell.railTabs(extraPlaces = true))
    }

    @Test
    fun theStartTabIsTheLastOneShownWhileItIsThere() {
        val mvp = LumenShell.phoneTabs(false)
        assertEquals(LumenTab.Today, LumenShell.startTab("Today", mvp))
        // A hidden or unknown tab opens Notes.
        assertEquals(LumenTab.Notes, LumenShell.startTab("Study", mvp))
        assertEquals(LumenTab.Notes, LumenShell.startTab(null, mvp))
        assertEquals(LumenTab.Study, LumenShell.startTab("Study", LumenShell.phoneTabs(true)))
    }

    @Test
    fun everyLibraryPlaceBelongsToNotes() {
        val tabs = LumenShell.railTabs(false)
        for (place in listOf(Place.Home, Place.AllNotes, folder, Place.Tag("lab"), Place.Recent, Place.Pinned, Place.Tags, Place.Trash)) {
            assertEquals(place.toString(), LumenTab.Notes, LumenShell.tabOf(place, tabs))
        }
        assertEquals(LumenTab.Today, LumenShell.tabOf(LumenShell.TODAY, tabs))
        assertEquals(LumenTab.Search, LumenShell.tabOf(Place.Search, tabs))
        // A hidden place opened by a link selects no tab; it shows over Notes.
        assertNull(LumenShell.tabOf(Place.Tasks, tabs))
        assertNull(LumenShell.tabOf(Place.Knowledge(KnowledgeRoutes.TODAY + "x"), tabs))
        assertEquals(LumenTab.Tasks, LumenShell.tabOf(Place.Tasks, LumenShell.railTabs(true)))
    }

    @Test
    fun eachTabOpensItsPlace() {
        for (tab in LumenTab.entries) {
            val place = LumenShell.placeOf(tab, Place.AllNotes)
            assertEquals(tab.name, tab, LumenShell.tabOf(place, LumenTab.entries))
        }
        assertEquals(Place.Home, LumenShell.placeOf(LumenTab.Notes, Place.Home))
    }

    @Test
    fun foldersSwitchWithoutFadingThroughPlaces() {
        assertEquals(LumenShell.switchKey(Place.AllNotes), LumenShell.switchKey(folder))
        assertFalse(LumenShell.switchKey(Place.AllNotes) == LumenShell.switchKey(LumenShell.TODAY))
    }

    @Test
    fun backWalksUpTheFoldersAsWithoutTheShell() {
        // Tablet: the parent folder, then All notes, then the system's back.
        assertEquals(LumenShell.Back.Up(Place.Folder("Physics")), LumenShell.back(folder, Place.AllNotes, tab = null))
        assertEquals(LumenShell.Back.Up(Place.AllNotes), LumenShell.back(Place.Folder("Physics"), Place.AllNotes, tab = null))
        assertEquals(LumenShell.Back.Up(Place.AllNotes), LumenShell.back(LumenShell.TODAY, Place.AllNotes, tab = null))
        assertEquals(LumenShell.Back.System, LumenShell.back(Place.AllNotes, Place.AllNotes, tab = null))
        // Phone: a top-level folder goes back to the Notes home (`f1_a_pb_folder_phone`).
        assertEquals(LumenShell.Back.Up(Place.Folder("Physics")), LumenShell.back(folder, Place.Home, LumenTab.Notes))
        assertEquals(LumenShell.Back.Up(Place.Home), LumenShell.back(Place.Folder("Physics"), Place.Home, LumenTab.Notes))
        assertEquals(LumenShell.Back.Up(Place.Home), LumenShell.back(Place.AllNotes, Place.Home, LumenTab.Notes))
        assertEquals(LumenShell.Back.System, LumenShell.back(Place.Home, Place.Home, LumenTab.Notes))
    }

    @Test
    fun backOnAnotherPhoneTab() {
        // Search was a place of Notes: Back returns there.
        assertEquals(LumenShell.Back.ToNotes, LumenShell.back(Place.Home, Place.Home, LumenTab.Search))
        assertEquals(LumenShell.Back.ToNotes, LumenShell.back(folder, Place.Home, LumenTab.Search))
        // Today and the extra tabs are top-level: Back leaves the app, never walks Notes' folders out of sight.
        for (tab in listOf(LumenTab.Today, LumenTab.Study, LumenTab.Tasks, LumenTab.Voice)) {
            assertEquals(tab.name, LumenShell.Back.System, LumenShell.back(folder, Place.Home, tab))
        }
    }

    @Test
    fun upIsTheFrameRuleWithoutTheShell() {
        // InksteadApp's upFrom: the parent, the root from a top-level folder on the phone, else All notes.
        assertEquals(Place.Folder("a"), LumenShell.up(Place.Folder("a/b"), Place.AllNotes))
        assertEquals(Place.AllNotes, LumenShell.up(Place.Folder("a"), Place.AllNotes))
        assertEquals(Place.Home, LumenShell.up(Place.Folder("a"), Place.Home))
        assertEquals(Place.Home, LumenShell.up(Place.Recent, Place.Home))
        assertEquals(Place.AllNotes, LumenShell.up(Place.Tag("x"), Place.AllNotes))
    }

    @Test
    fun tagsShowWithTheExtraPlacesInTheLumenSidebar() {
        assertTrue(LumenShell.showsTags(lumen = false, extraPlaces = false))
        assertFalse(LumenShell.showsTags(lumen = true, extraPlaces = false))
        assertTrue(LumenShell.showsTags(lumen = true, extraPlaces = true))
    }

    @Test
    fun theBarLeavesOutTheTitleOfAPlaceThatDrawsItsOwn() {
        val none: (LumenArea) -> Boolean = { false }
        val all: (LumenArea) -> Boolean = { true }
        // The Notes home always draws "Notes" large.
        assertTrue(LumenShell.ownsTitle(Place.Home, none))
        for (place in listOf(Place.AllNotes, Place.Folder("a"), LumenShell.TODAY, Place.Search, Place.Study, Place.VoiceNotes, Place.Trash)) {
            assertFalse(place.toString(), LumenShell.ownsTitle(place, none))
            assertTrue(place.toString(), LumenShell.ownsTitle(place, all))
        }
        // Only its own area takes the title out of the bar.
        assertTrue(LumenShell.ownsTitle(LumenShell.TODAY) { it == LumenArea.Today })
        assertFalse(LumenShell.ownsTitle(Place.AllNotes) { it == LumenArea.Today })
        // Places with no large title of their own keep it in the bar.
        for (place in listOf(Place.Recent, Place.Pinned, Place.Tags, Place.Tag("x"), Place.Tasks)) {
            assertFalse(place.toString(), LumenShell.ownsTitle(place, all))
        }
    }

    @Test
    fun trashHidesNewFabOnTabletAndShellBarActionsOnPhone() {
        assertFalse(LumenShell.showsNewButton(Place.Trash))
        assertTrue(LumenShell.showsNewButton(Place.AllNotes))
        assertTrue(LumenShell.showsNewButton(Place.Folder("a")))
        assertFalse(LumenShell.showsPhoneBarActions(Place.Trash, extrasOn = true))
        assertTrue(LumenShell.showsPhoneBarActions(Place.Trash, extrasOn = false))
        assertTrue(LumenShell.showsPhoneBarActions(Place.AllNotes, extrasOn = true))
    }

    @Test
    fun bottomNavCapsLabelFontScaleAndLumenUsesAndroidShareIcon() {
        assertEquals(1.0f, LumenShellSize.navBarFontScale(1.0f), 0.001f)
        assertEquals(1.2f, LumenShellSize.navBarFontScale(1.2f), 0.001f)
        assertEquals(1.3f, LumenShellSize.navBarFontScale(2.0f), 0.001f)
        assertTrue(java.io.File("src/main/res/drawable/ic_lumen_share.xml").exists())
        assertTrue(java.io.File("src/main/java/org/inkstead/app/lumen/markdown/LumenMarkdownChrome.kt").readText().contains("R.drawable.ic_lumen_share"))
        assertTrue(java.io.File("src/main/java/org/inkstead/app/lumen/whiteboard/BoardFrames.kt").readText().contains("R.drawable.ic_lumen_share"))
    }
}
