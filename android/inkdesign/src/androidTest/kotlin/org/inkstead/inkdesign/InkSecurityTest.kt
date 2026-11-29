// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Group 9, devices, sharing and security, on Android. */
@RunWith(AndroidJUnit4::class)
class InkSecurityTest {
    @get:Rule
    val compose = createComposeRule()

    private fun pane(title: String) = SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, title)

    @Test
    fun theLockUnlocksOrSaysItFailed() {
        compose.showGallery("app-lock")
        compose.onNode(isHeading() and hasText("Inkstead is locked.")).assertExists()
        compose.onNodeWithText("Unlock").assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithText("That didn't match. Try again, or use your PIN.").assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.LiveRegion))
        compose.onNodeWithText("Use PIN").performClick()
        compose.onNodeWithTag("lock-log").assertTextEquals("Log pin")
    }

    @Test
    fun authorsAreNamedAndHidden() {
        compose.showGallery("author-colors")
        compose.onNode(hasContentDescription("Sam, author")).assertExists()
        compose.onNodeWithTag("run-sam").assertContentDescriptionEquals("The period grows with the length of the string. Written by Sam.").performClick()
        compose.onNodeWithText("Written by Sam, 10:42").assertExists()
        compose.onNodeWithText("Hide").performClick()
        compose.onNodeWithTag("authors-log").assertTextEquals("Hidden true")
    }

    @Test
    fun theShutterTurnsOffWithNoPage() {
        compose.showGallery("camera")
        compose.onNodeWithTag("flash").assertIsOff().assertWidthIsAtLeast(48.dp).performClick().assertIsOn()
        compose.onNode(hasContentDescription("Take page")).assertIsEnabled().performClick()
        compose.onNode(hasContentDescription("4 pages, open review")).assertExists()
        compose.onNodeWithText("Lose page").performClick()
        compose.onNode(hasContentDescription("Take page")).assertIsNotEnabled()
        compose.onNodeWithText("No page found. Turn on the flash or move closer.").assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.LiveRegion))
    }

    @Test
    fun aCornerMovesByItsActions() {
        compose.showGallery("crop")
        val corner = compose.onNode(hasContentDescription("Top left corner")).assertHeightIsAtLeast(48.dp)
        val actions = corner.fetchSemanticsNode().config[SemanticsActions.CustomActions]
        compose.runOnIdle { actions.first { it.label == "Move down" }.action() }
        compose.onNodeWithTag("crop-log").assertTextEquals("Top left 12")
        compose.onNode(hasText("Square") and SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected)).performClick()
    }

    @Test
    fun aDeviceReadsItsStateAndOpens() {
        compose.showGallery("devices")
        compose.onNodeWithTag("device-phone").assertContentDescriptionEquals("iPhone, Synced 2 minutes ago, Syncing").assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("devices-log").assertTextEquals("Opened phone")
        compose.onNodeWithTag("device-this").assertContentDescriptionEquals("Sam's tablet, This device, Synced just now, Synced")
        compose.onNodeWithTag("device-off").assertIsNotEnabled()
    }

    @Test
    fun theStepCountIsThePaneTitle() {
        compose.showGallery("onboarding")
        compose.onNode(pane("Step 2 of 3")).assertExists()
        compose.onNode(isHeading() and hasText("Which hand do you write with?")).assertExists()
        compose.onNodeWithText("Continue").performClick()
        compose.onNode(pane("Step 3 of 3")).assertExists()
        compose.onNode(hasContentDescription("Back")).performClick()
        compose.onNode(pane("Step 2 of 3")).assertExists()
    }

    @Test
    fun pairingReadsItsCodeWordsAndDigits() {
        compose.showGallery("pairing")
        compose.onNodeWithTag("pairing-code").assertExists()
        compose.onNode(hasContentDescription("Pairing code")).assertExists()
        compose.onNode(hasContentDescription("Word 1, harbor")).assertExists()
        compose.onNodeWithTag("digits").assertContentDescriptionEquals("4 8 2, 9 1 3")
        compose.onNodeWithText("Read the code").performClick()
        compose.onNodeWithTag("pairing-camera").assertContentDescriptionEquals("Code read.")
    }

    @Test
    fun aWrongRecoveryWordShowsItsError() {
        compose.showGallery("recovery")
        compose.onNode(hasContentDescription("12, summit")).assertExists()
        compose.onNodeWithText("Copy").performClick()
        compose.onNodeWithText("Copied").assertExists()
        compose.onNode(hasText("Word 9") and SemanticsMatcher.keyIsDefined(SemanticsActions.SetText)).performTextInput("orchard")
        compose.onNode(SemanticsMatcher.expectValue(SemanticsProperties.Error, "Not word 9. Check your copy.")).assertExists()
    }

    @Test
    fun aRoleIsChangedAndARequestLetIn() {
        compose.showGallery("sharing")
        compose.onNode(hasContentDescription("Can edit, dropdown menu")).assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithText("Can view").performClick()
        compose.onNodeWithTag("sharing-log").assertTextEquals("Log none, role 1")
        compose.onNodeWithText("Let in").performClick()
        compose.onNodeWithTag("sharing-log").assertTextEquals("Log let in, role 1")
    }

    @Test
    fun everyThemeAndWindowShowsTheDeviceRowsAtTouchSize() {
        compose.inEveryThemeAndWindow("devices") { _, _ ->
            compose.onNodeWithTag("device-phone").assertHeightIsAtLeast(48.dp)
        }
    }

    @Test
    fun everyThemeAndWindowShowsTheSharingRoleAtTouchSize() {
        compose.inEveryThemeAndWindow("sharing") { _, _ ->
            compose.onNode(hasContentDescription("Can edit, dropdown menu")).assertHeightIsAtLeast(48.dp)
        }
    }
}
