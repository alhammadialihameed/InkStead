// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Group 8, recording and assistant, on Android. */
@RunWith(AndroidJUnit4::class)
class InkAssistTest {
    @get:Rule
    val compose = createComposeRule()

    private fun pane(title: String) = SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, title)

    @Test
    fun theCapsuleOpensTheCardAndPausesMarking() {
        compose.showGallery("recording")
        compose.onNodeWithTag("capsule").assertContentDescriptionEquals("Recording, 12:48").assertHeightIsAtLeast(48.dp).performClick()
        compose.onNode(hasText("Mark moment")).assertIsEnabled().performClick()
        compose.onNodeWithTag("recording-log").assertTextEquals("Log none, marks 3")
        compose.onNodeWithText("Pause").performClick()
        compose.onNode(hasText("Mark moment")).assertIsNotEnabled()
        compose.onNodeWithTag("capsule").assertContentDescriptionEquals("Paused, 12:48").assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.LiveRegion))
        compose.onNodeWithText("Stop").performClick()
        compose.onNodeWithTag("recording-log").assertTextEquals("Log stopped, marks 3")
    }

    @Test
    fun thePlayerPlaysSkipsAndSeeks() {
        compose.showGallery("audio-player")
        compose.onAllNodes(hasContentDescription("Play")).onFirst().assertHeightIsAtLeast(48.dp).performClick()
        compose.onNode(hasContentDescription("Pause")).assertExists()
        compose.onAllNodes(hasContentDescription("Forward 15 seconds")).onFirst().assertWidthIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("audio-log").assertTextEquals("Position 35")
        compose.onAllNodes(hasContentDescription("Position, 14:02 of 48:00")).onFirst().performSemanticsAction(SemanticsActions.SetProgress) { it(0.5f) }
        compose.onNodeWithTag("audio-log").assertTextEquals("Position 50")
        compose.onNode(hasContentDescription("Fetching recording, 40 percent")).assertExists()
    }

    @Test
    fun aPassagePlaysAndHasItsActions() {
        compose.showGallery("transcript")
        compose.onNodeWithTag("passage-1").assertIsSelected().assertContentDescriptionEquals("Sam, 4:10, The period does not depend on the mass., playing")
        compose.onNodeWithTag("passage-0").assertIsNotSelected().performClick().assertIsSelected()
        compose.onNodeWithTag("passage-1").assert(SemanticsMatcher.keyIsDefined(SemanticsActions.CustomActions))
    }

    @Test
    fun anAnswerOpensItsSourcesAndActs() {
        compose.showGallery("messages")
        compose.onNode(hasContentDescription("You: What does the period depend on?")).assertExists()
        compose.onNode(hasContentDescription("Source 2, Lab 4, page 3")).assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("messages-log").assertTextEquals("Log source 2")
        compose.onAllNodesWithText("Insert").onFirst().performClick()
        compose.onNodeWithTag("messages-log").assertTextEquals("Log insert")
        compose.onNode(hasContentDescription("Play voice note")).performClick()
        compose.onNodeWithTag("messages-log").assertTextEquals("Log play")
    }

    @Test
    fun anAlternativeSwapsTheWord() {
        compose.showGallery("recognition")
        compose.onNode(hasText("length") and SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected)).assertIsNotSelected().assertHeightIsAtLeast(48.dp).performClick().assertIsSelected()
        compose.onNodeWithText("The period depends on the length of the string.").assertExists()
        compose.onAllNodesWithText("Insert into note").onFirst().assertIsEnabled().performClick()
        compose.onNodeWithTag("recognition-log").assertTextEquals("Log insert")
        compose.onAllNodesWithText("Insert into note")[1].assertIsNotEnabled()
    }

    @Test
    fun theAskCardSendsOnlyWithAQuestion() {
        compose.showGallery("ask-card")
        compose.onNode(pane("Ask about this")).assertExists()
        compose.onNode(hasContentDescription("Send")).assertIsNotEnabled()
        compose.onNode(hasContentDescription("Ask about the selection")).performTextInput("Why divide?")
        compose.onNode(hasContentDescription("Send")).assertIsEnabled().performClick()
        compose.onNode(pane("Why divide?")).assertExists()
        compose.onNodeWithText("Put on page").performClick()
        compose.onNodeWithTag("ask-log").assertTextEquals("Log put")
    }

    @Test
    fun aViewTabOpensAndAnActionItemTicks() {
        compose.showGallery("note-views")
        compose.onNode(pane("Views")).assertExists()
        compose.onNode(hasText("Key points") and SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected)).assertIsSelected()
        compose.onNodeWithText("Update").performClick()
        compose.onNodeWithTag("views-log").assertTextEquals("Log update")
        compose.onNode(hasText("Action items") and SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected)).performClick().assertIsSelected()
        val checkbox = compose.onNode(hasContentDescription("Bring the stopwatch"))
        checkbox.assertIsDisplayed().assertIsOff()
        val bounds = checkbox.fetchSemanticsNode().boundsInRoot
        assertTrue("expected non-empty visible checkbox bounds, got $bounds", bounds.width > 0f && bounds.height > 0f)
        checkbox.performClick().assertIsOn()
    }

    @Test
    fun everyThemeAndWindowShowsThePlayerAtTouchSize() {
        compose.inEveryThemeAndWindow("audio-player") { _, _ ->
            compose.onAllNodes(hasContentDescription("Back 15 seconds")).onFirst().assertHeightIsAtLeast(48.dp)
            compose.onAllNodes(hasContentDescription("Play")).onFirst().assertHeightIsAtLeast(48.dp)
        }
    }

    @Test
    fun everyThemeAndWindowShowsTheRecognitionChipsAtTouchSize() {
        compose.inEveryThemeAndWindow("recognition") { _, _ ->
            compose.onNode(hasText("lengths") and SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected)).assertHeightIsAtLeast(48.dp)
        }
    }
}
