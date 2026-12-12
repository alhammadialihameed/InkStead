// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import android.content.pm.ActivityInfo
import androidx.activity.ComponentActivity
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.*
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.capture.LocalActivityPhotoCapture
import org.inkstead.app.capture.rememberActivityPhotoCapture
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.lumen.shell.*
import org.inkstead.app.lumen.today.TodayPlace
import org.inkstead.app.study.StudyScreen
import org.inkstead.app.ui.*
import org.junit.After
import org.junit.Rule
import org.junit.Test

class LibraryDashboardTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val fixture = FlowLibrary("dashboard")
    private val repo = fixture.repository
    private val settings = AppSettings.inMemory().apply {
        updateReadyCard(false)
        for (area in listOf(LumenArea.Shell, LumenArea.Library, LumenArea.Today, LumenArea.Study, LumenArea.ExtraPlaces)) {
            lumen.set(area, true)
        }
    }

    @After fun cleanUp() = fixture.delete()

    @Test fun populatedLibrary() = show(today = false, populated = true)
    @Test fun emptyLibrary() = show(today = false, populated = false)
    @Test fun populatedToday() = show(today = true, populated = true)
    @Test fun emptyToday() = show(today = true, populated = false)

    private fun show(today: Boolean, populated: Boolean) {
        val args = InstrumentationRegistry.getArguments()
        val portrait = args.getString("dashboardPortrait") == "true"
        if (portrait) {
            compose.runOnUiThread { compose.activity.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT }
            compose.waitUntil(15_000) { TestWindow.heightDp > TestWindow.widthDp }
        }
        if (populated) fixture.populateShelf()
        var mode by mutableStateOf(ReadingShot.Light)
        val phone = TestWindow.compact
        val area = if (today) "today" else "library"
        val state = if (populated) "filled" else "empty"
        val orientation = if (portrait) "portrait" else if (phone) "phone" else "landscape"
        fun save(shot: ReadingShot, part: String) {
            compose.waitForIdle()
            compose.onRoot().captureToImage()
            shot.save("parity-$area", "$orientation-$state-$part")
        }
        compose.setContent {
            key(mode) {
                CompositionLocalProvider(
                    LocalAppSettings provides settings,
                    LocalInkRepository provides repo,
                    LocalActivityPhotoCapture provides rememberActivityPhotoCapture(),
                ) {
                    mode.Theme {
                        if (today) Dashboard(phone)
                        else AppFrame(if (phone) AppLayout.BottomBar else AppLayout.Sidebar) {
                            CoreBridge.Version("9.9.9", isNative = true)
                        }
                    }
                }
            }
        }
        for (shot in ReadingShot.entries) {
            compose.runOnIdle { mode = shot }
            if (!today && phone) {
                compose.waitForTag("home-allNotes", 20_000)
                compose.onNodeWithTag("home-allNotes").performScrollTo().performClick()
            }
            if (!populated) {
                compose.waitForTag(if (today) "todayLumenEmpty" else "emptyLibraryTitle", 20_000)
                save(shot, "top")
            } else if (today) {
                listOf("todayLumenContinue", "todayStudyStart", "todayNow", "todayRecording").forEach {
                    compose.waitForTag(it, 20_000)
                }
                save(shot, "top")
                compose.onNodeWithTag("todayExcerpt", useUnmergedTree = true).assertExists()
                compose.onNodeWithTag("todayRecording").performScrollTo()
                save(shot, "agenda")
                compose.onNodeWithTag("todayType").performScrollTo().performClick()
                compose.waitForTag("dailyLine")
                compose.onNodeWithTag("todayStudyStart").performScrollTo().performClick()
                compose.waitForTag("studyStart", 20_000)
            } else {
                compose.waitForTag("recentStrip", 20_000)
                compose.waitForTag("folderShelf", 20_000)
                compose.waitUntil(20_000) { compose.onAllNodesWithTag("notebookCover", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
                save(shot, "top")
                compose.onNodeWithTag("libraryGrid").performScrollToNode(hasTestTag("shownHeader"))
                compose.onNodeWithTag("shownHeader").performScrollTo()
                compose.onNodeWithTag("libraryGrid").performScrollToNode(hasTestTag("item-Thesis outline"))
                save(shot, "grid")
                compose.onNodeWithTag("libraryGrid").performScrollToNode(hasTestTag("folderShelf"))
                compose.onNodeWithTag("folderShelf").performScrollToNode(hasTestTag("shelfFolder-Physics 201"))
                compose.onNodeWithTag("shelfFolder-Physics 201").performClick()
                compose.waitUntil(20_000) { compose.onAllNodesWithTag("folderShelf").fetchSemanticsNodes().isEmpty() }
                compose.waitForTag("item-Lecture 14")
            }
        }
    }

    @Composable
    private fun Dashboard(phone: Boolean) {
        val snackbar = remember { SnackbarHostState() }
        var studying by remember { mutableStateOf(false) }
        val screen: @Composable () -> Unit = {
            if (studying) StudyScreen(repo, snackbar, {}, { _, _ -> })
            else TodayPlace(repo, onOpenPath = { _, _ -> }, onOpenStudy = { studying = true })
        }
        val place = LumenShell.TODAY
        CompositionLocalProvider(LocalLumenShell provides true) {
            if (phone) {
                LumenPhoneFrame(place, Place.Home, true, { placeTitle(it) }, { true }, { screen() }, {}, { screen() },
                    { screen() }, snackbar, false, {}, {}, {}, settings, repo)
            } else {
                LumenTabletFrame(
                    nav = LumenNav.of(currentWidthClass()), place = place, root = Place.AllNotes, extraPlaces = true,
                    title = placeTitle(place), ownsTitle = true,
                    sidebar = { Sidebar(repo, place, {}, {}, header = { RailHeader(repo, "", null, {}, showNew = false) }) },
                    placeContent = { screen() }, overlays = {}, snackbar = snackbar, backEnabled = false,
                    onPlace = {}, onQuickOpen = {}, onOpenSettings = {},
                    newButton = { RailNewButton("", {}, compact = true) }, actions = {},
                )
            }
        }
    }
}
