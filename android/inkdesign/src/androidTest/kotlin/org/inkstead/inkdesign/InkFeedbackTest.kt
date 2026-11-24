// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Group 3, Feedback and status, on Android. */
@RunWith(AndroidJUnit4::class)
class InkFeedbackTest {
    @get:Rule
    val compose = createComposeRule()

    private fun live(mode: LiveRegionMode) = SemanticsMatcher.expectValue(SemanticsProperties.LiveRegion, mode)

    @Test
    fun aDangerBannerIsAssertiveAndCloses() {
        compose.showGallery("banner")
        compose.onNodeWithTag("banner-danger").assert(live(LiveRegionMode.Assertive))
        compose.onNodeWithTag("banner-warning").assert(live(LiveRegionMode.Polite))
        compose.onNode(hasContentDescription("Close")).assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("banner-danger").assertDoesNotExist()
    }

    @Test
    fun aToastOffersUndo() {
        compose.showGallery("toast")
        compose.onNodeWithTag("toast-open").performClick()
        compose.onNodeWithText("Undo").performClick()
        compose.onNodeWithTag("toast-undone").assertTextEquals("Undone true")
    }

    @Test
    fun progressIsReadWithItsValueAndCancels() {
        compose.showGallery("progress")
        compose.onNode(hasText("Importing from Goodnotes") and SemanticsMatcher.keyIsDefined(SemanticsProperties.ProgressBarRangeInfo))
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "30 percent"))
        compose.onNodeWithText("Cancel").performClick()
        compose.onNodeWithTag("progress-cancelled").assertTextEquals("Cancelled true")
    }

    @Test
    fun theOtherFeedbackElementsSayWhatTheyAre() {
        compose.showGallery("empty-state")
        compose.onNode(isHeading() and hasText("No notebooks yet")).assertExists()
        compose.onNodeWithText("New notebook").assertHeightIsAtLeast(48.dp)
    }

    @Test
    fun aReminderCardIsAssertiveWithDoneAndLater() {
        compose.showGallery("reminder-card")
        compose.onNodeWithTag("reminder").assert(live(LiveRegionMode.Assertive))
        compose.onNodeWithText("Done").performClick()
        compose.onNodeWithTag("reminder-result").assertTextEquals("Result done")
    }

    @Test
    fun aStatTileIsReadAsOne() {
        compose.showGallery("stat-tile")
        compose.onNode(hasContentDescription("Streak, 12 days")).assertExists()
    }

    @Test
    fun stepsSayWhereTheyAre() {
        compose.showGallery("numbered-steps")
        compose.onNode(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "Step 2 of 3, current")).assertExists()
    }

    @Test
    fun theConsentSheetAsksAndNotNowCloses() {
        compose.showGallery("consent-sheet")
        compose.onNodeWithTag("consent-open").performClick()
        compose.onNode(SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, "Record while you write")).assertExists()
        compose.onNodeWithText("Not now").performClick()
        compose.onNodeWithTag("consent-answer").assertTextEquals("Answer not now")
    }

    @Test
    fun theContextBarIsPoliteAndActs() {
        compose.showGallery("context-bar")
        compose.onNodeWithTag("context-bar").assert(live(LiveRegionMode.Polite))
        compose.onNodeWithText("Recognize").performClick()
        compose.onNodeWithTag("context-recognized").assertTextEquals("Recognized true")
    }
}
