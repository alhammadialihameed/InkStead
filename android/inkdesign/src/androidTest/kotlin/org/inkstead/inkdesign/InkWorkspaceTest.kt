// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Sidebar, Edit bar, Document tabs, Split view, Floating window and Quick switcher (group 2) on Android. */
@RunWith(AndroidJUnit4::class)
class InkWorkspaceTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun aSidebarPlaceIsChosen() {
        compose.showGallery("sidebar", window = Window.TABLET)
        val physics = compose.onNode(hasText("Physics") and hasAnyAncestor(hasTestTag("sidebar")) and SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected))
        physics.assertIsSelected().assertHeightIsAtLeast(48.dp)
        compose.onNode(hasText("Chemistry") and SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected)).performClick().assertIsSelected()
    }

    @Test
    fun theEditBarsItemsAreButtonsAndColorSaysItsState() {
        compose.showGallery("edit-bar")
        compose.onNode(hasText("Cut") and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Button)).assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("edit-bar-cut").assertTextEquals("Cut 1")
        val color = compose.onNode(hasText("Color") and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Button))
        color.assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "Collapsed")).performClick()
        color.assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "Expanded"))
        compose.onNode(hasText("Convert to text") and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Button)).assertIsNotEnabled()
    }

    @Test
    fun theOpenTabIsSelectedAndHasItsClose() {
        compose.showGallery("document-tabs", window = Window.TABLET)
        val lecture = compose.onNode(hasText("Lecture 4.pdf") and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab))
        lecture.assertIsSelected().assertHeightIsAtLeast(48.dp)
        lecture.assert(SemanticsMatcher.keyIsDefined(SemanticsActions.CustomActions))
        compose.onNode(hasContentDescription("Close Lecture 4.pdf")).performClick()
        compose.onNodeWithText("Lecture 4.pdf").assertDoesNotExist()
        compose.onNode(hasContentDescription("New tab")).performClick()
        compose.onNode(hasText("Untitled") and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab)).assertIsSelected()
    }

    @Test
    fun theDividerIsASeekControlThatSettlesOnAStop() {
        compose.showGallery("split-view", window = Window.TABLET)
        val divider = compose.onNode(hasContentDescription("Divider"))
        divider.assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "50 percent"))
        divider.performSemanticsAction(SemanticsActions.SetProgress) { it(0.7f) }
        divider.assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "67 percent"))
    }

    @Test
    fun aFloatingWindowIsAPaneThatCloses() {
        compose.showGallery("floating-window", window = Window.TABLET)
        compose.onNode(SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, "Lecture 4.pdf")).assertExists()
        compose.onNode(hasContentDescription("Dock beside")).assertHeightIsAtLeast(48.dp)
        compose.onNode(hasContentDescription("Close window")).performClick()
        compose.onNode(SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, "Lecture 4.pdf")).assertDoesNotExist()
    }

    @Test
    fun theQuickSwitcherFindsAndOpens() {
        compose.showGallery("quick-switcher")
        compose.onNodeWithTag("switcher-open").performClick()
        compose.onNodeWithText("2 results").assertExists()
        compose.onNodeWithText("Physics exam").performClick()
        compose.onNodeWithTag("switcher-opened").assertTextEquals("Opened Physics exam")
    }
}
