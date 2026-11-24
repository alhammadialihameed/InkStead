// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasTestTag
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

/** Sheet, List menu, Card and Section header (group 2) on Android. */
@RunWith(AndroidJUnit4::class)
class InkContainersTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun aSheetHasCancelAndDoneInWordsAndDoneWaitsForAName() {
        compose.showGallery("sheet")
        compose.onNodeWithTag("sheet-open").performClick()
        compose.onNode(SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, "New folder")).assertExists()
        compose.onNodeWithText("Done").assertIsNotEnabled()
        compose.onNode(hasSetTextAction() and hasAnyAncestor(hasTestTag("sheet-name"))).performTextInput("Biology")
        compose.onNodeWithText("Done").assertIsEnabled().performClick()
        compose.onNodeWithTag("sheet-result").assertTextEquals("Result: done Biology")
    }

    @Test
    fun aListMenuTicksTheChoiceAndPutsDeleteLast() {
        compose.showGallery("list-menu")
        compose.onNodeWithTag("list-menu-open").performClick()
        compose.onNode(hasText("Date edited")).assertIsSelected()
        compose.onNode(hasText("Share")).assertIsNotEnabled()
        compose.onNode(hasText("Name")).performClick()
        compose.onNodeWithTag("list-menu-open").performClick()
        compose.onNode(hasText("Move to trash")).assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("list-menu-result").assertTextEquals("Sort: Name, picked: trash")
    }

    @Test
    fun aCardIsReadAsOneAndAQuickActionIsAButton() {
        compose.showGallery("card")
        compose.onNode(hasText("Synced") and hasText("4 devices, last change 2 minutes ago")).assertExists()
        compose.onNodeWithTag("card-sync").performClick()
        compose.onNode(hasText("Import PDF") and hasText("From Files or another app")).assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("card-pressed").assertTextEquals("Pressed 2")
        compose.onNode(hasText("Pages") and hasText("42")).assertExists()
    }

    @Test
    fun aFoldableHeaderSaysItsStateAndKeepsItsCount() {
        compose.showGallery("section-header")
        val header = compose.onNode(isHeading() and hasText("Overdue"))
        header.assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "Expanded")).assertHeightIsAtLeast(48.dp)
        header.performClick()
        header.assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "Collapsed"))
        compose.onNode(isHeading() and hasText("2 tasks")).assertExists()
        compose.onNodeWithTag("section-rows").assertDoesNotExist()
        compose.onNode(isHeading() and hasText("Today")).assertExists()
    }
}
