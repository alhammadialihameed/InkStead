// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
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

/** Date quick picks, Calendar, Composer and Font picker (group 1) on Android. */
@RunWith(AndroidJUnit4::class)
class InkPickersTest {
    @get:Rule
    val compose = createComposeRule()

    private val radio = SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.RadioButton)

    @Test
    fun aQuickPickIsChosenLikeARadioButton() {
        compose.showGallery("date-quick-picks")
        // "Selected, Tomorrow, radio button, 2 of 5".
        val tomorrow = compose.onNode(hasText("Tomorrow") and hasAnyAncestor(hasTestTag("date-picks")))
        tomorrow.assert(radio).assertIsSelected().assertHeightIsAtLeast(48.dp)
        compose.onNode(hasText("Today") and hasAnyAncestor(hasTestTag("date-picks"))).performClick().assertIsSelected()
        tomorrow.assertIsNotSelected()
        compose.onNode(hasText("Remind me") and hasText("9:00")).assertIsEnabled().performClick()
        compose.onNodeWithTag("date-opened").assertTextEquals("Opened 1 times")
        compose.onNode(hasText("Repeat") and hasText("Never")).assertIsNotEnabled()
    }

    @Test
    fun aDayIsReadInFullAndChosen() {
        compose.showGallery("calendar")
        val day = compose.onNode(hasContentDescription("November 20, 2026, has a note"))
        day.assertIsNotSelected().assertHeightIsAtLeast(44.dp).performClick().assertIsSelected()
    }

    @Test
    fun theMicrophoneBecomesSendWhenThereIsText() {
        compose.showGallery("composer")
        compose.onNode(hasContentDescription("Hold to talk")).assertExists()
        compose.onNode(hasSetTextAction() and hasTestTag("composer-chat")).performTextInput("What is oxidation?")
        compose.onNode(hasContentDescription("Hold to talk")).assertDoesNotExist()
        compose.onNode(hasContentDescription("Send")).assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("composer-sent").assertTextEquals("Sent 1")
        // The quick-add bar has no microphone; Add waits for text.
        compose.onNode(hasContentDescription("Add")).assertIsNotEnabled()
    }

    @Test
    fun theFontMenuChecksTheCurrentFont() {
        compose.showGallery("font-picker")
        compose.onNodeWithTag("font-button").performClick()
        compose.onNode(hasText("Sans")).assertIsSelected()
        compose.onNode(hasText("Serif")).assertIsNotSelected().performClick()
        compose.onNodeWithTag("font-button").assertTextEquals("Font: Serif")
        compose.onNodeWithTag("font-button").performClick()
        compose.onNodeWithText("More fonts…").assertExists()
    }

    @Test
    fun everyThemeAndWindowKeepsTheDaysAtTouchSize() {
        compose.inEveryThemeAndWindow("calendar") { _, _ ->
            compose.onNode(hasContentDescription("November 24, 2026")).assertHeightIsAtLeast(44.dp)
        }
    }
}
