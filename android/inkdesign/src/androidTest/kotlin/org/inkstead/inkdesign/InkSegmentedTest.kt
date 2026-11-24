// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Segmented control and Tabs (`segmented-control.json`, `tabs.json`) on Android, in every theme and window. */
@RunWith(AndroidJUnit4::class)
class InkSegmentedTest {
    @get:Rule
    val compose = createComposeRule()

    private fun inside(tag: String, text: String) = compose.onNode(hasText(text) and hasAnyAncestor(hasTestTag(tag)), useUnmergedTree = false)

    @Test
    fun oneSegmentIsChosenAndReadAsARadioButtonOfItsRow() {
        compose.showGallery("segmented-control")
        val pages = inside("segmented-text", "Pages")
        // TalkBack: "Selected, Pages, radio button, 1 of 3".
        pages.assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.RadioButton)).assertIsSelected()
        assertEquals(0, pages.fetchSemanticsNode().config[SemanticsProperties.CollectionItemInfo].columnIndex)
        inside("segmented-text", "Outline").performClick().assertIsSelected()
        pages.assertIsNotSelected()
        inside("segmented-disabled", "Detailed").assertIsNotEnabled()
    }

    @Test
    fun aTabIsChosenAndReadAsATabOfItsRow() {
        compose.showGallery("tabs")
        val decks = inside("tabs", "Decks")
        decks.assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab)).assertIsSelected()
        assertEquals(0, decks.fetchSemanticsNode().config[SemanticsProperties.CollectionItemInfo].columnIndex)
        inside("tabs", "Statistics").performClick().assertIsSelected()
        inside("tabs-disabled", "Source").assertIsNotEnabled()
    }

    @Test
    fun everyThemeAndWindowKeepsTheSegmentsAndTabsAtTouchSize() {
        compose.inEveryThemeAndWindow("segmented-control") { _, _ ->
            for (label in listOf("Pages", "Outline", "Bookmarks")) inside("segmented-text", label).assertHeightIsAtLeast(48.dp)
        }
    }

    @Test
    fun everyThemeAndWindowKeepsTheTabsAtTouchSize() {
        compose.inEveryThemeAndWindow("tabs") { _, _ ->
            for (label in listOf("Decks", "Statistics")) inside("tabs", label).assertHeightIsAtLeast(48.dp)
        }
    }
}
