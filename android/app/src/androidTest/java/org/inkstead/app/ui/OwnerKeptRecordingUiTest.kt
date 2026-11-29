// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.Manifest
import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.speech.VoiceNotesScreen
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Flow 5's owner-kept rows, each used once: Search voice notes, the quick switcher's Search everywhere and commands,
 * Titles only in the search filters, Detect per passage in Settings, and a recording's Export with transcript (native
 * core). Keep going after four hours and Free up space on low storage can't be brought about on an emulator in a test;
 * their rules are in OwnerKeptVoiceTest.
 */
@RunWith(AndroidJUnit4::class)
class OwnerKeptRecordingUiTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private var library: FlowLibrary? = null

    @After
    fun tearDown() {
        library?.delete()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun appOnStub() = compose.setContent { InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } } }

    @Test
    fun searchVoiceNotes() {
        compose.setContent { InksteadTheme { VoiceNotesScreen(InkRepository.inMemory()) {} } }
        compose.waitForTag("voiceSearch")
        compose.onNodeWithTag("voiceSearch").performClick()
        compose.waitForTag("voiceSearchField")
        compose.onNodeWithTag("voiceSearchField").performTextInput("paper")
        compose.onNodeWithTag("voiceSearch").performClick()
        compose.waitForNoTag("voiceSearchField")
    }

    @Test
    fun theSwitcherSearchesEverywhereAndRunsCommands() {
        var everywhere: String? = null
        var ran = false
        compose.setContent {
            InksteadTheme {
                QuickSwitcher(
                    InkRepository.inMemory(),
                    onDismiss = {},
                    onOpen = {},
                    onCreate = {},
                    onSearchEverywhere = { everywhere = it },
                    commands = listOf(SwitcherCommand("Dark theme", R.drawable.ic_palette) { ran = true }),
                )
            }
        }
        compose.waitForTag("quickSwitcherField")
        compose.onNodeWithTag("quickSwitcherField").performTextInput("dark")
        compose.waitForText("Dark theme")
        compose.onNode(hasText("Dark theme") and hasAnyAncestor(hasTestTag("quickSwitcher"))).performClick()
        compose.waitUntil(5_000) { ran }
        compose.onNodeWithTag("quickSwitcherField").performTextInput(" lab")
        val search = text(R.string.switcher_search_everywhere).substringBefore("%").trim()
        compose.waitForText(search)
        compose.onNode(hasText(search, substring = true)).performClick()
        compose.waitUntil(5_000) { everywhere?.contains("lab") == true }
    }

    @Test
    fun titlesOnlyInTheSearchFilters() {
        appOnStub()
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
        if (exists("topSearch")) {
            compose.onNodeWithTag("topSearch").performClick()
        } else if (exists("bottomBar")) {
            compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
            compose.waitForTag("homeSearch")
            compose.onNodeWithTag("homeSearch").performClick()
        } else {
            compose.openSidebar()
            compose.onNodeWithTag("sidebarSearch").performClick()
        }
        compose.waitForTag("searchField")
        compose.onNodeWithTag("searchField").performTextInput("pendulum")
        // A phone's filters are a sheet behind one button; beside the sidebar each is a chip with a menu.
        if (exists("searchFiltersButton")) {
            compose.onNodeWithTag("searchFiltersButton").performClick()
            compose.waitForTag("filter-titles-1")
            compose.onNodeWithTag("filter-titles-1").performClick()
        } else {
            compose.waitForTag("filter-titles")
            compose.onNodeWithTag("filter-titles").performClick()
            compose.waitForText(text(R.string.search_match_titles))
            compose.onNode(hasText(text(R.string.search_match_titles))).performClick()
        }
        compose.waitOrSay("in:title in the query") {
            compose.onAllNodesWithTag("searchField").fetchSemanticsNodes().any {
                it.config.getOrNull(SemanticsProperties.EditableText)?.text?.contains("in:title") == true
            }
        }
    }

    @Test
    fun speechSaysDetectPerPassage() {
        appOnStub()
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
        if (exists("bottomBar")) {
            compose.onNode(hasText(text(R.string.today)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
            compose.waitForTag("todaySettings")
            compose.onNodeWithTag("todaySettings").performClick()
        } else {
            compose.openSidebar()
            compose.onNodeWithTag("sidebarSettings").performClick()
        }
        compose.waitForTag("settingsGroup-Audio")
        compose.onNodeWithTag("settingsGroup-Audio").performScrollTo().performClick()
        compose.waitForText(text(R.string.speech_language_per_passage))
    }

    @Test
    fun aRecordingExportsWithItsTranscript() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val app = instrumentation.targetContext.packageName
        instrumentation.uiAutomation.grantRuntimePermission(app, Manifest.permission.RECORD_AUDIO)
        if (android.os.Build.VERSION.SDK_INT >= 33) instrumentation.uiAutomation.grantRuntimePermission(app, Manifest.permission.POST_NOTIFICATIONS)
        val lib = FlowLibrary("recording-okr").also { library = it }
        compose.startApp(lib)
        if (exists("bottomBar")) compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        compose.openAllNotes()
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Notebook").performClick()
        compose.waitOrSay("nameField or inkSurface") { exists("nameField") || exists("inkSurface") }
        if (exists("nameField")) compose.onNodeWithTag("nameConfirm").performClick()
        compose.waitForTag("inkSurface", 20_000)
        if (exists("record")) {
            compose.onNodeWithTag("record").performClick()
        } else {
            compose.onNodeWithTag("more").performClick()
            compose.waitForTag("recordFromMore")
            compose.onNodeWithTag("recordFromMore").performClick()
        }
        compose.waitOrSay("recording or noticeStart") { exists("recordingBar") || exists("recordingCapsule") || exists("noticeStart") }
        if (exists("noticeStart")) compose.onNodeWithTag("noticeStart").performClick()
        compose.waitOrSay("recording") { exists("recordingBar") || exists("recordingCapsule") }
        Thread.sleep(1_500)
        if (!exists("recStop")) compose.onNodeWithTag("recordingCapsule").performClick()
        compose.waitForTag("recStop")
        compose.onNodeWithTag("recStop").performClick()
        compose.waitForTag("audioButton", 20_000)
        compose.onNodeWithTag("audioButton").performClick()
        compose.waitForTag("recordingsPanel")
        compose.onAllNodes(hasTagStarting("recordingMenu-"))[0].performClick()
        compose.waitOrSay("Export with transcript") { compose.onAllNodes(hasTagStarting("recordingExportTranscript-")).fetchSemanticsNodes().isNotEmpty() }
        assertTrue(compose.onAllNodes(hasTagStarting("recordingExportTranscript-")).fetchSemanticsNodes().isNotEmpty())
    }
}
