// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.platform.LocalResources
import org.inkstead.app.R
import android.os.Bundle
import android.os.SystemClock
import androidx.activity.ComponentActivity
import androidx.compose.material3.Text
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToKey
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.click
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.looks.LooksBridge
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.ui.AppFrame
import org.inkstead.app.ui.AppLayout
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.OpenDoc
import org.inkstead.app.ui.TestWindow
import org.inkstead.app.ui.waitForTag
import org.inkstead.app.workspace.WorkspaceScreen
import org.inkstead.app.workspace.WorkspaceState
import org.junit.After
import org.junit.Rule
import org.junit.Test

class LumenShellParityTest : org.inkstead.app.lumen.knowledge.OrganiseOrientation() {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val fixture = FlowLibrary("shell-parity")

    @After fun cleanUp() = fixture.delete()

    @Test fun light() = library(ReadingShot.Light)
    @Test fun dark() = library(ReadingShot.Dark)
    @Test fun arabic() = library(ReadingShot.Arabic)

    /** Give the external capture tool time to photograph each settled screen only on review runs. */
    private fun checkpoint(shot: ReadingShot, name: String) {
        if (InstrumentationRegistry.getArguments().getString("lumenShots") == "true") {
            compose.waitForIdle()
            SystemClock.sleep(600)
            shot.save("shell", name)
        }
        val delay = InstrumentationRegistry.getArguments().getString("shellCaptureMs")?.toLongOrNull() ?: return
        compose.waitForIdle()
        SystemClock.sleep(600)
        InstrumentationRegistry.getInstrumentation().sendStatus(2, Bundle().apply { putString("shellScreen", name) })
        SystemClock.sleep(delay.coerceIn(0, 15_000))
    }

    private fun library(shot: ReadingShot) {
        val repo = fixture.repository
        val lib = repo.library
        // The native core records recent paths in the app-private index.
        lib.attachIndex(fixture.dir.resolve("index").apply { mkdirs() }.absolutePath)
        val looks = checkNotNull(LooksBridge.support?.service(lib))
        val folders = listOf("Physics 201" to "blue", "Thesis" to "purple", "Journal" to "green", "Studio sketches" to "orange", "Recipes" to "pink")
        folders.forEachIndexed { index, (name, color) ->
            val folder = lib.createFolder("", name)
            looks.setFolderColor(folder.path, color)
            repeat(index + 1) { lib.createNote(folder.path, "Week ${it + 1}") }
        }
        val note = lib.createNote("Physics 201", "Wave optics")
        lib.openNote(note.path).apply {
            setText("# Interference\n\nTwo coherent waves overlap on the screen.\n\n## Experiment\n\nMeasure the distance between adjacent bright fringes.")
            save()
        }
        looks.setPinned(note.path, true)
        listOf("Lecture notes", "Field notes", "Research plan").forEach {
            lib.markOpened(lib.createNotebookIn("", it).path)
        }
        lib.markOpened(note.path)
        val settings = AppSettings.inMemory().apply {
            check(LumenArea.entries.all(lumen::isOn))
            updateReadyCard(false)
        }
        val phone = TestWindow.compact
        val window = compose.activity.window
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides repo) {
                shot.Theme {
                    org.inkstead.app.ui.SystemBarIcons(window)
                    AppFrame(if (phone) AppLayout.BottomBar else AppLayout.Sidebar) { CoreBridge.Version("9.9.9", true) }
                }
            }
        }
        if (phone) {
            compose.waitForTag("homeFolder-Physics 201")
            compose.onNodeWithTag("topSearch").assertIsDisplayed()
            compose.onNodeWithTag("newButton").assertIsDisplayed()
            checkpoint(shot, "home")
            compose.onNodeWithTag("home-allNotes").performClick()
        }
        // Recent and the grid load separately. A short screen may initially compose only one.
        val entries = listOf("recent-${note.name}", "item-${note.name}")
        fun composedEntry() = entries.firstOrNull { tag ->
            compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
        }
        compose.waitUntil(10_000) { composedEntry() != null }
        compose.onNodeWithTag("topSearch").assertIsDisplayed()
        compose.onNodeWithTag("lumenLargeTitle").assertIsDisplayed()
        compose.onAllNodesWithTag("newButton").assertCountEquals(1)
        checkpoint(shot, "library")
        if (!phone && TestWindow.widthDp < 840) {
            compose.onNodeWithTag("openDrawer").performClick()
            compose.waitForTag("folder-Physics 201")
            checkpoint(shot, "drawer")
            compose.onNodeWithTag("closeDrawer").performClick()
            compose.waitForIdle()
        }
        // The nested Recent row can be composed below the fold. Scrolling
        // just that row moves horizontally and leaves the card clipped.
        val entry = checkNotNull(composedEntry())
        val container = if (compose.onAllNodesWithTag("libraryGrid").fetchSemanticsNodes().isNotEmpty()) "libraryGrid" else "libraryList"
        val library = compose.onNodeWithTag(container)
        library.performScrollToKey(if (entry.startsWith("recent-")) "recent" else note.path)
        val card = compose.onNodeWithTag(entry).performScrollTo().assertIsDisplayed()
        val bounds = card.fetchSemanticsNode().boundsInRoot
        val viewport = library.fetchSemanticsNode().boundsInRoot
        val newButton = compose.onNodeWithTag("newButton").fetchSemanticsNode().boundsInRoot
        check(!bounds.isEmpty && viewport.contains(bounds.center) && !newButton.contains(bounds.center)) {
            "Card $bounds must be tappable in $viewport outside New $newButton"
        }
        card.performTouchInput { click(center) }
        compose.waitForTag("noteTitle")
        compose.onNodeWithTag("wsStrip").assertDoesNotExist()
        checkpoint(shot, "document")
        if (compose.onAllNodesWithTag("lumenEditingFrame").fetchSemanticsNodes().isNotEmpty()) {
            // Lumen's tablet editor: the note's tab and New beside the sidebar or rail, no Library in More; the
            // system Back leads to the library.
            compose.onNodeWithTag("lumenDocTabs").assertIsDisplayed()
            compose.onNodeWithTag("lumenDocTabNew").assertIsDisplayed()
            compose.onAllNodesWithTag("lumenDocTab").assertCountEquals(1)
            InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
            compose.waitForTag(container)
            library.performScrollToKey("title")
            compose.waitForTag("lumenLargeTitle")
            return
        }
        compose.onNodeWithTag("noteMore").performClick()
        compose.onNodeWithTag("wsLibrary").assertIsDisplayed()
        compose.onNodeWithTag("wsNewTab").assertIsDisplayed()
        compose.onNodeWithTag("wsLibrary").performClick()
        compose.waitForTag(container)
        library.performScrollToKey("title")
        compose.waitForTag("lumenLargeTitle")
    }

    @Test fun placesLight() = places(ReadingShot.Light)
    @Test fun placesDark() = places(ReadingShot.Dark)
    @Test fun placesArabic() = places(ReadingShot.Arabic)
    @Test fun placesLarge() = places(ReadingShot.Light, doubleText = true)

    private fun places(shot: ReadingShot, doubleText: Boolean = false) {
        val repo = fixture.repository
        val lib = repo.library
        lib.attachIndex(fixture.dir.resolve("index").apply { mkdirs() }.absolutePath)
        val folder = lib.createFolder("", "Physics 201")
        val note = lib.createNote(folder.path, "Wave optics")
        lib.openNote(note.path).apply { setText("# Interference\n\nThin films and reflection"); save() }
        lib.markOpened(note.path)
        lib.trashItem(lib.createNote("", "Old syllabus").path)
        lib.trashItem(lib.createNotebookIn("", "Lecture 9").path)
        val settings = AppSettings.inMemory().apply {
            check(LumenArea.entries.all(lumen::isOn))
            updateReadyCard(false)
        }
        val phone = TestWindow.compact
        val window = compose.activity.window
        var trash = ""
        compose.setContent {
            val density = LocalDensity.current
            CompositionLocalProvider(
                LocalAppSettings provides settings, LocalInkRepository provides repo,
                LocalDensity provides if (doubleText) Density(density.density, 2f) else density,
            ) {
                shot.Theme {
                    trash = LocalResources.current.getString(R.string.trash)
                    org.inkstead.app.ui.SystemBarIcons(window)
                    AppFrame(if (phone) AppLayout.BottomBar else AppLayout.Sidebar) { CoreBridge.Version("9.9.9", true) }
                }
            }
        }
        fun capture(name: String) = checkpoint(shot, if (doubleText) "$name-large" else name)
        fun click(tag: String) {
            compose.waitForTag(tag)
            compose.onNodeWithTag(tag).performClick()
            compose.waitForIdle()
        }
        if (phone) {
            compose.waitForTag("homeFolder-Physics 201")
            capture("Notes")
            click("topSearch")
            compose.waitForTag("searchBack")
            compose.onNodeWithTag("tab-Notes").assertIsSelected()
            capture("Search")
            click("searchBack")
            compose.waitForTag("homeFolder-Physics 201")
            compose.onNodeWithTag("home-trash").performScrollTo().performClick()
        } else {
            compose.waitForTag(if (TestWindow.widthDp >= 840) "sidebarSettings" else "railSettings")
            click(if (TestWindow.widthDp >= 840) "sidebarSettings" else "railSettings")
            compose.waitForTag("lumenSettingsList")
            compose.onNodeWithTag("rail").assertIsDisplayed()
            capture("Settings")
            click("railSync")
            compose.waitForTag("syncBack")
            compose.onNodeWithTag("rail").assertIsDisplayed()
            capture("Sync")
            click("openDrawer")
            click("railLibrary")
            click("switchManage")
            compose.waitForTag("sendCopy")
            compose.onNodeWithTag("rail").assertIsDisplayed()
            capture("Share")
            click("openDrawer")
            compose.onNodeWithText(trash).performScrollTo().performClick()
        }
        compose.waitForTag("lumenTrash")
        compose.waitForIdle()
        compose.onNodeWithTag("barTitle").assertDoesNotExist()
        capture("Trash")
    }

    @Test fun theSecondTabRestoresTheStripAndClosingItReturnsToOneTitle() {
        lateinit var state: WorkspaceState
        compose.setContent {
            val scope = rememberCoroutineScope()
            state = androidx.compose.runtime.remember {
                WorkspaceState({ error("Non-persistent workspace") }, scope, persistent = false).apply {
                    open(OpenDoc.Note("First.md"))
                }
            }
            val settings = androidx.compose.runtime.remember { AppSettings.inMemory() }
            check(LumenArea.entries.all(settings.lumen::isOn))
            CompositionLocalProvider(LocalLumenShell provides true, LocalAppSettings provides settings) {
                ReadingShot.Light.Theme {
                    WorkspaceScreen(state, TestWindow.compact, resolve = { null }, onNewTab = {}) { doc, _, modifier ->
                        Text((doc as OpenDoc.Note).path, modifier)
                    }
                }
            }
        }
        compose.onNodeWithTag("wsPane").assertIsDisplayed()
        compose.onNodeWithTag("wsStrip").assertDoesNotExist()
        compose.runOnIdle { state.open(OpenDoc.Note("Second.md")) }
        compose.onNodeWithTag("wsStrip").assertIsDisplayed()
        compose.runOnIdle { state.close("Second.md") }
        compose.onNodeWithTag("wsStrip").assertDoesNotExist()
        compose.onNodeWithTag("wsPane").assertIsDisplayed()
    }
}
