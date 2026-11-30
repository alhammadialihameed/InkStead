// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Phase 4, flows 8 (Settings) and 11 (Onboarding), their prototypes' main paths on the phone, the tablet and the
 * foldable. Flow 8 as Apple's testFlow8SettingsAppLockPreviewAndLockScreen walks it as far as the emulator allows
 * (turning the lock on needs a screen lock the emulator doesn't have): Settings › Privacy has App lock, and Preview
 * lock screen shows the lock screen until Back. Flow 11: the first run from Welcome to the library.
 */
@RunWith(AndroidJUnit4::class)
class SettingsFirstRunFlowTest {
    @get:Rule
    val compose = createComposeRule()

    private var library: FlowLibrary? = null

    @After
    fun tearDown() {
        library?.delete()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** Settings: from the sidebar beside the library, from Today's bar on a phone. */
    private fun openSettings() {
        if (exists("bottomBar")) {
            compose.onNode(hasText(text(R.string.today)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
            compose.waitForTag("todaySettings")
            compose.onNodeWithTag("todaySettings").performClick()
        } else {
            compose.openSidebar()
            compose.onNodeWithTag("sidebarSettings").performClick()
        }
        compose.waitForTag("settingsGroup-Privacy")
    }

    /** Settings › Privacy → App lock is there → Preview lock screen → the lock screen → Back to Privacy. */
    @Test
    fun flow8PrivacyHasAppLockAndPreviewsTheLockScreen() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val lib = FlowLibrary("settings-flow").also { library = it }
        compose.startApp(lib)
        compose.waitUntil(10_000) { exists("library") || exists("notesHome") || exists("bottomBar") }
        openSettings()
        compose.onNodeWithTag("settingsGroup-Privacy").performScrollTo().performClick()
        // App lock leads the Privacy page.
        compose.waitForTag("appLockToggle")
        compose.onNodeWithTag("settingsLockPreview").performScrollTo().performClick()
        compose.waitForTag("lockPreview")
        compose.onNodeWithTag("lockPreviewBack").performClick()
        compose.waitForNoTag("lockPreview")
        compose.onNodeWithTag("settingsLockPreview").assertExists()
    }

    /** Welcome → Start → On this device → Continue → Right hand → Continue → sync: Not now → the library. */
    @Test
    fun flow11FirstRunFromWelcomeToTheLibrary() {
        val settings = AppSettings.inMemory()
        var ended: FirstRunEnd? = null
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme { FirstRun(folderOffered = false) { ended = it } }
            }
        }
        compose.waitForTag("onboarding")
        compose.onNodeWithTag("onboardingPromises").assertExists()
        compose.onNodeWithTag("onboardingStart").performClick()

        // Where the notes live: this device is the recommended answer.
        compose.waitForTag("onboarding-device")
        compose.onNodeWithTag("onboardingBack").assertExists()
        compose.onNodeWithTag("onboarding-device").performClick()
        compose.onNodeWithTag("onboardingNext").performClick()

        // Which hand writes: Continue waits for a choice.
        compose.waitForTag("hand-Right")
        compose.onNodeWithTag("handContinue").assertIsNotEnabled()
        compose.onNodeWithTag("hand-Right").performClick()
        compose.onNodeWithTag("handContinue").assertIsEnabled().performClick()
        assertEquals(WritingHand.Right, settings.writingHand)

        // A new library is asked about sync; Not now goes to the library.
        compose.waitForTag("onboardingSync")
        compose.onNodeWithTag("onboardingSkip").assertTextContains(text(R.string.onb_not_now)).performClick()
        compose.waitUntil(5_000) { ended != null }
        assertEquals(FirstRunEnd.Library, ended)
    }
}
