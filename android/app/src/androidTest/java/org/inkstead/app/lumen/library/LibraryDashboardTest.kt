// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import android.app.UiAutomation
import android.provider.Settings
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
import org.inkstead.app.encryption.EncryptionBridge
import org.inkstead.app.knowledge.knowledge
import org.inkstead.app.library.SortOrder
import org.inkstead.app.lumen.today.workload
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.ReadingShot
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

    private var rotated = false
    private var autoRotate = false

    @After fun cleanUp() {
        try {
            if (rotated) {
                val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
                check(automation.setRotation(UiAutomation.ROTATION_FREEZE_0))
                compose.waitUntil(15_000) { TestWindow.widthDp > TestWindow.heightDp }
            }
        } finally {
            if (rotated && autoRotate) InstrumentationRegistry.getInstrumentation().uiAutomation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            fixture.delete()
        }
    }

    @Test fun populatedLibrary() = show(today = false, populated = true)
    @Test fun emptyLibrary() = show(today = false, populated = false)
    @Test fun populatedToday() = show(today = true, populated = true)
    @Test fun emptyToday() = show(today = true, populated = false)

    @Test fun protectedSourcesDoNotReachEitherDashboard() {
        val lib = repo.library
        lib.attachIndex(fixture.dir.resolve("index").apply { mkdirs() }.absolutePath)
        val folder = lib.createFolder("", "Private lab")
        val note = lib.createNote(folder.path, "Hidden revision")
        lib.openNote(note.path).apply { setText("#flashcards/Lab\n\nQuestion::Answer\n"); save() }
        val daily = repo.knowledge.dailyNote(java.time.LocalDate.now().toString())
        lib.openNote(daily.path).apply { setText("Private daily excerpt"); save() }
        val vault = checkNotNull(EncryptionBridge.support?.service(lib))
        vault.setUp(java.util.UUID.randomUUID().toString(), recoveryCode = false)
        vault.encrypt(folder.path)
        val sealed = vault.encrypt(daily.path)
        lib.markOpened(sealed.path)
        vault.lock()
        val access = lib.shelfAccess()
        val shelves = access.shelves(SortOrder.Default) { lib.listFolder(it, SortOrder.Default) }
        assertTrue(shelves.roots.none { it.path == folder.path })
        assertTrue(shelves.listing.items.none { it.path == sealed.path || it.parent == folder.path })
        assertTrue(lib.recent(8).none(access::visible))
        assertEquals(0, lib.workload(System.currentTimeMillis()).waiting)
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides repo) {
                ReadingShot.Light.Theme { TodayPlace(repo, onOpenPath = { _, _ -> }) }
            }
        }
        compose.waitForTag("openDaily", 20_000)
        compose.onNodeWithTag("todayExcerpt", useUnmergedTree = true).assertDoesNotExist()
        compose.onNodeWithTag("todayType").assertDoesNotExist()
        compose.onNodeWithTag("todayLumenHero").assertDoesNotExist()
        compose.onNodeWithText("Private daily excerpt", useUnmergedTree = true).assertDoesNotExist()
    }

    private fun show(today: Boolean, populated: Boolean) {
        val args = InstrumentationRegistry.getArguments()
        val portrait = args.getString("dashboardPortrait") == "true"
        if (portrait && TestWindow.widthDp > TestWindow.heightDp) {
            // Android 16 ignores activity orientation requests on large displays.
            val instrumentation = InstrumentationRegistry.getInstrumentation()
            autoRotate = Settings.System.getInt(instrumentation.targetContext.contentResolver,
                Settings.System.ACCELEROMETER_ROTATION, 0) != 0
            val automation = instrumentation.uiAutomation
            rotated = automation.setRotation(UiAutomation.ROTATION_FREEZE_90)
            check(rotated)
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
        val window = compose.activity.window
        compose.setContent {
            key(mode) {
                CompositionLocalProvider(
                    LocalAppSettings provides settings,
                    LocalInkRepository provides repo,
                    org.inkstead.app.looks.LocalLooks provides org.inkstead.app.looks.rememberLooks(repo, rememberCoroutineScope()),
                    LocalActivityPhotoCapture provides rememberActivityPhotoCapture(),
                ) {
                    mode.Theme {
                        org.inkstead.app.ui.SystemBarIcons(window)
                        AppFrame(if (phone) AppLayout.BottomBar else AppLayout.Sidebar) {
                            CoreBridge.Version("9.9.9", isNative = true)
                        }
                    }
                }
            }
        }
        for (shot in ReadingShot.entries) {
            compose.runOnIdle { mode = shot }
            if (today) {
                val destination = when {
                    phone -> "tab-Today"
                    TestWindow.widthDp < 840 -> "rail-Today"
                    else -> "sidebar-today"
                }
                compose.waitForTag(destination, 20_000)
                compose.onNodeWithTag(destination).performClick()
            } else if (phone) {
                compose.waitForTag("home-allNotes", 20_000)
                compose.onNodeWithTag("home-allNotes").performScrollTo().performClick()
            }
            if (populated) {
                compose.waitUntil(20_000) {
                    compose.onAllNodesWithTag("studyDueBadge", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
                }
            }
            if (!populated) {
                compose.waitForTag(if (today) "todayLumenEmpty" else "emptyLibraryTitle", 20_000)
                compose.onNodeWithTag("studyDueBadge", useUnmergedTree = true).assertDoesNotExist()
                save(shot, "top")
            } else if (today) {
                listOf("todayLumenContinue", "todayStudy", "todayNow", "todayRecording").forEach {
                    compose.waitForTag(it, 20_000)
                }
                save(shot, "top")
                compose.onNodeWithTag("todayExcerpt", useUnmergedTree = true).assertExists()
                compose.onNodeWithTag("todayRecording").performScrollTo()
                save(shot, "agenda")
                compose.onNodeWithTag("todayType").performScrollTo().performClick()
                compose.waitForTag("dailyLine")
                if (compose.onAllNodesWithTag("todayStudyStart").fetchSemanticsNodes().isNotEmpty()) {
                    compose.onNodeWithTag("todayStudyStart").performScrollTo().performClick()
                    compose.waitForTag("studyStart", 20_000)
                }
            } else {
                compose.waitForTag("recentStrip", 20_000)
                if (phone) compose.onNodeWithTag("folderShelf").assertDoesNotExist()
                else compose.waitForTag("folderShelf", 20_000)
                compose.waitForTag("libraryGrid", 20_000)
                save(shot, "top")
                compose.onNodeWithTag("libraryGrid").performScrollToNode(hasTestTag("shownHeader"))
                compose.onNodeWithTag("shownHeader").performScrollTo()
                compose.onNodeWithTag("libraryGrid").performScrollToNode(hasTestTag("item-Thesis outline") or hasTestTag("item-Thesis outline.md"))
                save(shot, "grid")
                if (phone) continue
                compose.onNodeWithTag("libraryGrid").performScrollToNode(hasTestTag("folderShelf"))
                compose.onNodeWithTag("folderShelf").performScrollToNode(hasTestTag("shelfFolder-Physics 201"))
                compose.onNodeWithTag("shelfFolder-Physics 201").performClick()
                compose.waitUntil(20_000) { compose.onAllNodesWithTag("folderShelf").fetchSemanticsNodes().isEmpty() }
                compose.waitForTag("item-Lecture 14")
            }
        }
    }

    @Test fun tabletTopBarHostsSelectAndMoreWithRecentActions() {
        org.junit.Assume.assumeTrue(TestWindow.widthDp >= 600)
        fixture.populateShelf()
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides repo) {
                ReadingShot.Light.Theme { AppFrame(AppLayout.Sidebar) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        compose.waitForTag("recentStrip", 20_000)
        compose.onNodeWithTag("recentShowAll").assertDoesNotExist()
        compose.onNodeWithTag("clearRecent").assertDoesNotExist()
        compose.onNodeWithTag("selectButton").assertExists()
        compose.onNodeWithTag("libraryMore").performClick()
        compose.waitForTag("importButton", 5_000)
        compose.waitForTag("recentShowAll", 5_000)
        compose.waitForTag("clearRecent", 5_000)
    }

    @Test fun startFromTodayOpensStudy() {
        fixture.populateShelf()
        var studying by mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides repo) {
                ReadingShot.Light.Theme {
                    if (studying) StudyScreen(repo, remember { SnackbarHostState() }, {}, { _, _ -> })
                    else TodayPlace(repo, onOpenPath = { _, _ -> }, onOpenStudy = { studying = true })
                }
            }
        }
        compose.waitForTag("todayStudyStart", 20_000)
        compose.onNodeWithTag("todayStudyStart").performScrollTo().performClick()
        compose.waitForTag("studyStart", 20_000)
    }
}
