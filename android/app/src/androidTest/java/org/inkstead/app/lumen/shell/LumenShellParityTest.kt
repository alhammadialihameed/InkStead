// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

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
            LumenArea.entries.forEach { lumen.set(it, true) }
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
        fun visibleEntry() = entries.firstOrNull { tag ->
            compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
        }
        compose.waitUntil(10_000) { visibleEntry() != null }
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
        compose.onNodeWithTag(checkNotNull(visibleEntry())).performScrollTo().performClick()
        compose.waitForTag("noteTitle")
        compose.onNodeWithTag("wsStrip").assertDoesNotExist()
        checkpoint(shot, "document")
        compose.onNodeWithTag("noteMore").performClick()
        compose.onNodeWithTag("wsLibrary").assertIsDisplayed()
        compose.onNodeWithTag("wsNewTab").assertIsDisplayed()
        compose.onNodeWithTag("wsLibrary").performClick()
        compose.waitForTag("lumenLargeTitle")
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
            CompositionLocalProvider(LocalLumenShell provides true) {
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
