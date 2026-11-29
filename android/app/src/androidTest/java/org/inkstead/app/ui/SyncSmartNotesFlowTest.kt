// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.StubSync
import org.junit.After
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Phase 4, flows 7 (Sync) and 14 (Smart notes), their prototypes' main paths on the phone, the tablet and the
 * foldable. Flow 7 on the stub sync, as AppFrameTest walks it beside the sidebar: a server → Turn on sync → the
 * recovery code → the status → Add device → the QR code and the six words. Flow 14 as Apple's Flow14E2E: Settings ›
 * Audio and AI → AI features on → Ask about your notes is offered; the emulator has no model on the device and the
 * tests no server or key, so it stops at the engine.
 */
@RunWith(AndroidJUnit4::class)
class SyncSmartNotesFlowTest {
    @get:Rule
    val compose = createComposeRule()

    private var library: FlowLibrary? = null

    @After
    fun tearDown() {
        StubSync.pairingDelayMs = StubSync.PAIRING_DELAY_MS
        library?.delete()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** Settings: from the sidebar beside the library, from Today's bar on a phone. */
    private fun openSettings(group: String) {
        compose.waitUntil(10_000) { exists("library") || exists("notesHome") || exists("bottomBar") }
        if (exists("bottomBar")) {
            compose.onNode(hasText(text(R.string.today)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
            compose.waitForTag("todaySettings")
            compose.onNodeWithTag("todaySettings").performClick()
        } else {
            compose.openSidebar()
            compose.onNodeWithTag("sidebarSettings").performClick()
        }
        compose.waitForTag("settingsGroup-$group")
        compose.onNodeWithTag("settingsGroup-$group").performScrollTo().performClick()
    }

    @Test
    fun flow7TurnOnSyncThenAddADevice() {
        // The stub library and its sync, as AppFrameTest: no server is reached.
        compose.setContent { InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } } }
        openSettings("Sync")
        // Settings › Sync opens the sync screen itself, or lists it as a row that does.
        compose.waitOrSay("syncServer or settingsSync") { exists("syncServer") || exists("settingsSync") }
        if (!exists("syncServer")) compose.onNodeWithTag("settingsSync").performScrollTo().performClick()
        compose.waitForTag("syncServer")
        compose.onNodeWithTag("syncServer").performTextInput("sync.example.org")
        compose.onNodeWithTag("syncTurnOn").performScrollTo().performClick()

        // The recovery code first, then the status with a way to turn it off.
        compose.waitForTag("recoveryCode")
        compose.onNodeWithTag("recoverySaved").performScrollTo().performClick()
        compose.waitForTag("syncTurnOff")

        // Add device: the QR code, and six words instead. The stub's device waits, so the code stays.
        StubSync.pairingDelayMs = 10 * 60_000L
        compose.onNodeWithTag("syncAddDeviceRow").performScrollTo().performClick()
        compose.waitForTag("pairingQr")
        compose.onNodeWithTag("pairToggle").performClick()
        compose.waitForTag("pairWords")
    }

    @Test
    fun flow14AiFeaturesOfferAskAboutYourNotes() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val lib = FlowLibrary("smart-notes-flow").also { library = it }
        compose.startApp(lib)
        openSettings("Audio")
        compose.waitForTag("aiFeaturesSwitch")
        compose.onNodeWithTag("aiFeaturesSwitch").performScrollTo().assertIsOff().performClick()
        compose.onNodeWithTag("aiFeaturesSwitch").assertIsOn()
        // Ask about your notes is offered; choosing an engine, the next step, needs a model, a server or a key.
        compose.waitForText(text(R.string.ai_feature_ask))
    }
}
