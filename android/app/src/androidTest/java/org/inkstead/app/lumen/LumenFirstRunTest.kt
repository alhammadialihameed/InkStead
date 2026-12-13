// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import org.inkstead.app.lumen.share.reviewShot
import androidx.compose.ui.test.assertIsSelected
import org.inkstead.app.lumen.share.ReviewTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.library.SyncMethod
import org.inkstead.app.library.SyncPick
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FirstRun
import org.inkstead.app.ui.FirstRunEnd
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.WritingHand
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The first run behind LumenFlags.firstRun: on, the Lumen welcome (the mark and its aura) leads through the same
 * steps to the same endings; off, the screen is the one it was.
 */
@RunWith(AndroidJUnit4::class)
class LumenFirstRunTest {
    companion object {
        @JvmField @org.junit.ClassRule val orientation = org.inkstead.app.lumen.share.ExchangeOrientation()
    }

    @get:Rule
    val compose = createComposeRule()

    private fun show(settings: AppSettings, onSync: ((SyncPick) -> Unit)? = null, onFinish: (FirstRunEnd) -> Unit) {
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                ReviewTheme { FirstRun(folderOffered = false, onSync = onSync, onFinish = onFinish) }
            }
        }
    }

    private fun lumenOn() = AppSettings.inMemory().also { it.lumen.set(LumenArea.FirstRun, true) }

    @Test
    fun flagOnShowsTheLumenWelcomeAndEndsInTheLibrary() {
        val settings = lumenOn()
        var ended: FirstRunEnd? = null
        show(settings) { ended = it }
        compose.onNodeWithTag("lumenFirstRunMark").assertIsDisplayed()
        // One heading that reads as the one sentence: "Your notes, by pen," and "in plain files." on two lines.
        compose.onNodeWithText("Your notes, by pen,\nin plain files.").assertIsDisplayed()
        compose.onNodeWithText("Every notebook is a file you can open without us").assertIsDisplayed()
        // The welcome has no step bar, as before it said "Step 1" with nothing to go back to.
        assertTrue(compose.onAllNodesWithTag("onboardingBack").fetchSemanticsNodes().isEmpty())

        compose.onNodeWithTag("onboardingStart").performScrollTo().performClick()
        compose.onNodeWithTag("onboardingStep").assertContentDescriptionEquals("Step 1 of 3")
        // The aura belongs to the welcome only.
        assertTrue(compose.onAllNodesWithTag("lumenFirstRunAura").fetchSemanticsNodes().isEmpty())
        compose.onNodeWithTag("onboarding-device").assertIsDisplayed()
        compose.onNodeWithTag("onboardingNext").performScrollTo().performClick()

        compose.onNodeWithTag("onboardingStep").assertContentDescriptionEquals("Step 2 of 3")
        compose.onNodeWithTag("practiceStrip").assertIsDisplayed()
        compose.onNodeWithTag("hand-Left").performClick()
        assertEquals(WritingHand.Left, settings.writingHand)
        compose.onNodeWithTag("handContinue").performScrollTo().performClick()

        compose.onNodeWithTag("onboardingStep").assertContentDescriptionEquals("Step 3 of 3")
        compose.onNodeWithTag("onboardingSkip").assertTextContains("Not now")
        compose.onNodeWithTag("onboardingSkip").performClick()
        compose.waitForIdle()
        assertEquals(FirstRunEnd.Library, ended)
    }

    @Test
    fun flagOnPicksSyncAndPairLikeBefore() {
        var picked: SyncPick? = null
        show(lumenOn(), onSync = { picked = it }) { }
        compose.onNodeWithTag("onboardingStart").performScrollTo().performClick()
        compose.onNodeWithTag("onboardingNext").performScrollTo().performClick()
        compose.onNodeWithTag("onboardingSkip").performClick()
        compose.onNodeWithText("Same Wi-Fi only").performClick()
        compose.onNodeWithTag("onboardingSync").performScrollTo().performClick()
        compose.waitForIdle()
        assertEquals(SyncPick(SyncMethod.Wifi), picked)
    }

    @Test
    fun flagOnAnotherDeviceEndsInPairing() {
        val settings = lumenOn()
        var ended: FirstRunEnd? = null
        show(settings) { ended = it }
        compose.onNodeWithTag("onboardingStart").performScrollTo().performClick()
        compose.onNodeWithTag("onboarding-pair").performClick()
        compose.onNodeWithTag("onboardingNext").performScrollTo().performClick()
        // No sync step for a library from another device: two steps.
        compose.onNodeWithTag("onboardingStep").assertContentDescriptionEquals("Step 2 of 2")
        compose.onNodeWithTag("onboardingSkip").performClick()
        compose.waitForIdle()
        assertEquals(FirstRunEnd.Pair, ended)
        assertNull(settings.writingHand)
    }

    @Test
    fun flagOffKeepsTheFirstRunAsItWas() {
        show(AppSettings.inMemory()) { }
        assertTrue(compose.onAllNodesWithTag("lumenFirstRunMark").fetchSemanticsNodes().isEmpty())
        assertTrue(compose.onAllNodesWithTag("lumenFirstRunAura").fetchSemanticsNodes().isEmpty())
        compose.onNodeWithTag("onboardingStep").assertTextContains("Step 1 of 3")
        compose.onNodeWithText("Your notes, by pen, in plain files.").assertIsDisplayed()
    }

    @Test fun chooseLanguageBeforeStartingOrPairing() {
        show(lumenOn()) {}
        val chooser = compose.onNodeWithTag("onboardingLanguage").fetchSemanticsNode()
        val start = compose.onNodeWithTag("onboardingStart").fetchSemanticsNode()
        assertTrue(chooser.positionInRoot.y < start.positionInRoot.y)
        compose.onNodeWithTag("welcomePrivacy").assertExists()
        compose.reviewShot("FirstRun")
        compose.onNodeWithTag("welcomePair").performScrollTo().performClick()
        compose.onNodeWithTag("onboarding-pair").assertIsSelected()
    }
}
