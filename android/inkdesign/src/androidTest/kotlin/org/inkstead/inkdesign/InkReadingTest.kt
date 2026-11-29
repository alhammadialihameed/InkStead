// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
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

/** Group 6, reading and writing, on Android. */
@RunWith(AndroidJUnit4::class)
class InkReadingTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun aTaskLineTicksAndCodeCopies() {
        compose.showGallery("editor-blocks")
        compose.onNodeWithTag("task-line").assertIsOff().assertHeightIsAtLeast(48.dp).performClick().assertIsOn()
        compose.onNodeWithText("Copy").performClick()
        compose.onNodeWithTag("code-copied").assertTextEquals("Copied 1")
    }

    @Test
    fun theFormatBarIsAPaneWithToggles() {
        compose.showGallery("format-bar")
        compose.onNode(SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, "Format")).assertExists()
        compose.onNode(hasContentDescription("Bold")).assertIsOff().performClick().assertIsOn()
    }

    @Test
    fun aSuggestionIsPickedAndABacklinkLinks() {
        compose.showGallery("link-suggestions")
        compose.onNode(hasText("Physics lab") and hasText("School/Physics")).assertIsSelected().performClick()
        compose.onNodeWithTag("links-picked").assertTextEquals("Picked lab")
        compose.onNodeWithText("Link").performClick()
        compose.onNodeWithTag("links-picked").assertTextEquals("Picked link")
        compose.onNode(hasText("Created") and hasText("12 November 2026")).assertExists()
    }

    @Test
    fun theReadingPiecesSortOpenAndLookUp() {
        compose.showGallery("reading")
        compose.onNode(isHeading() and hasText("Due")).performClick().assertIsSelected()
        compose.onNode(hasText("Lab report") and hasText("Friday") and SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected)).performClick()
        compose.onNodeWithTag("reading-opened").assertTextEquals("Opened row")
        compose.onNode(SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, "Selection actions")).assertExists()
        compose.onNode(hasContentDescription("Yellow")).assertHeightIsAtLeast(48.dp)
        compose.onNode(isHeading() and hasText("pendulum")).assertExists()
        compose.onNodeWithText("Search the web").performClick()
        compose.onNodeWithTag("reading-opened").assertTextEquals("Opened web")
    }
}
