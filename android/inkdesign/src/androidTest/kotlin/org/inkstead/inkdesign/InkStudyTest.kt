// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Group 7, study and tasks, on Android. */
@RunWith(AndroidJUnit4::class)
class InkStudyTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun aFlashcardTurnsAndACardTypeIsChosen() {
        compose.showGallery("flashcards")
        compose.onNodeWithTag("session-segments").assertContentDescriptionEquals("Card 4 of 7")
        compose.onNodeWithTag("flashcard").assertContentDescriptionEquals("Card 4 of 7. Question: What does a pendulum's period depend on?").performClick()
        compose.onNodeWithTag("flashcard").assertContentDescriptionEquals("Card 4 of 7. Answer: What does a pendulum's period depend on?")
        compose.onNode(hasText("Cloze") and SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected)).assertIsNotSelected().performClick().assertIsSelected()
        compose.onNodeWithTag("card-mark").assertContentDescriptionEquals("Flashcard, Physics, due tomorrow").assertHeightIsAtLeast(48.dp).assertWidthIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("card-mark-opened").assertTextEquals("Marks 1")
    }

    @Test
    fun aGradeIsGivenAndAWrongAnswerIsSaid() {
        compose.showGallery("review")
        compose.onNode(hasContentDescription("Good, again in 1 day")).assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("review-graded").assertTextEquals("Graded Good")
        compose.onNodeWithTag("quiz-B").assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("quiz-result").assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.LiveRegion))
        compose.onNode(hasContentDescription("Score, 8 of 10")).assertExists()
    }

    @Test
    fun aDeckIsStudiedAndTheStatisticsRead() {
        compose.showGallery("decks")
        compose.onNodeWithTag("deck-tile").assertContentDescriptionEquals("Physics, 48 cards, 12 new, 5 learning, 17 due").performClick()
        compose.onNodeWithTag("deck-studied").assertTextEquals("Studying Physics")
        compose.onNodeWithText("12 days in a row").assertExists()
        compose.onNode(hasContentDescription("Day 4, 28 right, 5 again")).assertExists()
    }

    @Test
    fun theTimerOpensAndAPresetIsChosen() {
        compose.showGallery("study-timer")
        compose.onNodeWithTag("study-timer").assertContentDescriptionEquals("Study timer, 18 minutes left, block 2 of 4").performClick()
        compose.onNodeWithTag("timer-opened").assertTextEquals("Opened 1")
        compose.onNodeWithTag("preset-1").assertHeightIsAtLeast(48.dp).assertIsNotSelected().performClick().assertIsSelected()
        compose.onNode(hasContentDescription("Study timer, break, 4 minutes left")).assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.LiveRegion))
    }

    @Test
    fun aTaskRowReadsItsDueDayAndPriority() {
        compose.showGallery("study-tasks")
        compose.onNode(hasContentDescription("Hand in the lab report, Overdue, yesterday, Friday 21 November, priority A")).assertIsOff().performClick().assertIsOn()
        compose.onNodeWithText("Clear").performClick()
        compose.onNodeWithTag("pad-cleared").assertTextEquals("Cleared 1")
        compose.onNode(hasContentDescription("Scratch area, not saved")).assertExists()
    }

    @Test
    fun everyThemeAndWindowShowsTheQuizAtTouchSize() {
        compose.inEveryThemeAndWindow("review") { _, _ ->
            for (k in listOf("quiz-A", "quiz-B")) compose.onNodeWithTag(k).assertHeightIsAtLeast(48.dp)
        }
    }

    @Test
    fun everyThemeAndWindowShowsTheTimerPresetsAtTouchSize() {
        compose.inEveryThemeAndWindow("study-timer") { _, _ ->
            compose.onNodeWithTag("preset-0").assertHeightIsAtLeast(48.dp)
        }
    }
}
