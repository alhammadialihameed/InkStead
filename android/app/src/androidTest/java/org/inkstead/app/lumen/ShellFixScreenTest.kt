// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.lumen.shell.LocalLumenShell
import org.inkstead.app.markdown.InfoTab
import org.inkstead.app.markdown.InfoTabs
import org.inkstead.app.markdown.InspectorVersions
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LibraryScreen
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.SettingsScreen
import org.inkstead.app.ui.sync.SyncSettingsScreen
import org.inkstead.app.ui.sync.SyncStatusCard
import org.junit.Rule
import org.junit.Test

class ShellFixScreenTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun light() = capture(ReadingShot.Light)
    @Test fun dark() = capture(ReadingShot.Dark)
    @Test fun arabic() = capture(ReadingShot.Arabic)

    @Test fun lumenInspectorOffersVersions() {
        compose.setContent { ReadingShot.Light.Theme { InfoTabs(InfoTab.Info, {}, lumen = true) } }
        // Graph moved to a header button (same tag) to make room for Versions: no Graph tab in the row.
        compose.onNode(hasTestTag("infoTab-Graph") and hasAnyAncestor(hasTestTag("infoTabs"))).assertDoesNotExist()
        compose.onNodeWithTag("infoTab-Graph").assertExists()
        compose.onNodeWithTag("infoTab-Versions").assertExists()
    }

    private fun capture(shot: ReadingShot) {
        val repo = InkRepository.inMemory()
        val note = repo.library.createNote("", "Physics")
        repo.library.enableSync("https://sync.example.org", "Tablet", "android")
        compose.runOnIdle { repo.refreshSync() }
        val settings = AppSettings.inMemory().apply {
            updateReadyCard(true)
        }
        val page = mutableStateOf(0)
        val tab = mutableStateOf(InfoTab.Info)
        val snackbar = SnackbarHostState()
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides repo, LocalLumenShell provides true) {
                shot.Theme {
                    Box(Modifier.fillMaxSize().background(LocalInkColors.current.surfaceGrouped).systemBarsPadding()) {
                        when (page.value) {
                            0 -> Column(Modifier.fillMaxSize()) {
                                LibraryScreen(repo, settings, "", snackbar, {}, {}, Modifier.weight(1f))
                                SyncStatusCard(repo, {}, {})
                            }
                            1 -> SettingsScreen(settings, CoreBridge.Version("1", true), {})
                            2 -> SyncSettingsScreen(repo, "1", {}, {})
                            else -> Column {
                                InfoTabs(tab.value, { tab.value = it }, lumen = true)
                                if (tab.value == InfoTab.Versions) InspectorVersions(repo, note.path, false, {}, Modifier.weight(1f))
                            }
                        }
                    }
                }
            }
        }
        fun save(name: String) {
            compose.waitForIdle()
            // Let the window compositor present the new frame before taking a device screenshot.
            android.os.SystemClock.sleep(450)
            shot.save("shell-fixes", name)
        }
        compose.waitUntil(10_000) { compose.onAllNodes(androidx.compose.ui.test.hasTestTag("readyImport")).fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("readyAddDevice").assertExists()
        compose.onNodeWithTag("syncStatus").assertExists()
        save("ready")
        compose.runOnIdle { page.value = 1 }
        compose.onNodeWithTag("settingsGroup-Pen").assertExists()
        save("settings")
        compose.runOnIdle { page.value = 2 }
        compose.onNodeWithTag("syncDiagnostics").performScrollTo().performClick()
        compose.onNodeWithTag("lumenDiagnostics").assertIsDisplayed()
        compose.onNodeWithTag("diagTest").assertExists()
        if (shot == ReadingShot.Arabic) compose.onNodeWithText("ago", substring = true).assertDoesNotExist()
        save("diagnostics")
        compose.onNodeWithTag("syncBack").performClick()
        compose.onNodeWithTag("lumenDiagnostics").assertDoesNotExist()
        compose.runOnIdle { page.value = 3 }
        compose.onNodeWithTag("infoTab-Versions").performClick()
        compose.runOnIdle { check(tab.value == InfoTab.Versions) }
        save("versions")
        compose.onNodeWithTag("infoTab-Graph").performClick()
        compose.runOnIdle { check(tab.value == InfoTab.Graph) }
    }
}
