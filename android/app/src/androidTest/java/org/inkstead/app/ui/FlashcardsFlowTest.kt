// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.junit.After
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Phase 4, flow 6 (Flashcards), the prototype's main path (`f6_new_card`, `f6_study`, `f6_study_done`): Study → + New
 * flashcard → a question and its answer → the card is added → Start → Show answer → Good → the summary → Done, and
 * nothing waits any more. On the native core, in an empty library of its own, so the new card is the only one.
 */
@RunWith(AndroidJUnit4::class)
class FlashcardsFlowTest {
    @get:Rule
    val compose = createComposeRule()

    private lateinit var library: FlowLibrary

    @Before
    fun setUp() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        library = FlowLibrary("cards-flow")
    }

    @After
    fun tearDown() {
        if (::library.isInitialized) library.delete()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun aNewCardIsStudiedAndTheDayIsDone() {
        compose.startApp(library)
        compose.openPlace("Study", text(R.string.study))
        compose.waitForTag("studyScreen")

        // + in the title bar opens New flashcard on its question.
        compose.onNodeWithTag("studyNewCard").performClick()
        compose.waitForTag("newCardFront")
        compose.onNodeWithTag("newCardFront").performTextInput("What sets a pendulum's period?")
        compose.onNodeWithTag("newCardBack").performTextInput("Its length")
        // Simple adds and stays for the next card, then Done; Advanced saves and closes. The last choice is kept.
        if (exists("newCardAdd")) {
            compose.onNodeWithTag("newCardAdd").performClick()
            compose.waitUntil(10_000) { exists("newCardCount") }
            compose.onNodeWithTag("newCardDone").performClick()
        } else {
            compose.onNodeWithTag("newCardSave").performClick()
        }
        compose.waitForNoTag("newCardFront")

        // The card waits; Start studies it.
        compose.waitForTag("studyStart")
        compose.onNodeWithTag("studyStart").performClick()
        compose.waitForTag("studySession")
        compose.waitForText("What sets a pendulum's period?")
        // Good; a new card comes back for its learning steps until it is learned, then the summary follows.
        repeat(4) {
            if (exists("studySummary")) return@repeat
            compose.waitForTag("studyFlip")
            compose.onNodeWithTag("studyFlip").performClick()
            compose.waitForText("Its length")
            compose.waitForTag("studyRate3")
            compose.onNodeWithTag("studyRate3").performClick()
            compose.waitUntil(10_000) { exists("studySummary") || exists("studyFlip") }
        }

        // The last card: the summary, then Done back to Study, where nothing waits.
        compose.waitForTag("studySummary")
        compose.onNodeWithTag("studyDone").performClick()
        compose.waitForNoTag("studySession")
        compose.waitForTag("studyToday")
        compose.waitForNoTag("studyStart")
        compose.onNodeWithTag("studyToday").assertTextContains(text(R.string.study_all_done))
    }
}
