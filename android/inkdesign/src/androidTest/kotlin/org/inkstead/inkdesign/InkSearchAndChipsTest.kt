// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Search field, Tag and filter chip, Filter menu chip (group 1) on Android, in every theme and window. */
@RunWith(AndroidJUnit4::class)
class InkSearchAndChipsTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun aSearchFieldSaysWhatItSearchesAndClears() {
        compose.showGallery("search-field")
        compose.onNode(hasSetTextAction() and hasAnyAncestor(hasTestTag("search-field"))).assertExists()
        compose.onNode(hasText("Search notes and handwriting") and hasAnyAncestor(hasTestTag("search-field"))).assertExists()
        // With text: "oxidation, edit box. Clear, button."
        compose.onNode(hasContentDescription("Clear") and hasAnyAncestor(hasTestTag("search-field-text"))).assertExists()
        compose.onNode(hasContentDescription("Clear") and hasAnyAncestor(hasTestTag("search-field"))).assertDoesNotExist()
        // A disabled field takes no text: its edit box says it is disabled.
        compose.onNode(hasText("Search templates") and hasAnyAncestor(hasTestTag("search-field-disabled")), useUnmergedTree = true).assertExists()
        compose.onNode(hasSetTextAction() and hasAnyAncestor(hasTestTag("search-field-disabled"))).assertDoesNotExist()
    }

    @Test
    fun aFilterChipTurnsOnAndOff() {
        compose.showGallery("tag-chip")
        // "Selected, homework, filter": Material's FilterChip is a checkbox for TalkBack.
        val on = compose.onNodeWithTag("chip-filter-on")
        on.assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Checkbox)).assertIsSelected()
        on.performClick().assertIsNotSelected()
        compose.onNodeWithTag("chip-filter-disabled").assertIsNotEnabled()
    }

    @Test
    fun aTagsClearIsItsOwnButton() {
        compose.showGallery("tag-chip")
        compose.onNode(hasContentDescription("Remove biology")).assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Button)).performClick()
        compose.onNodeWithTag("chip-tag-remove").assertDoesNotExist()
    }

    @Test
    fun aFilterMenuChipNamesWhatItShowsAndClears() {
        compose.showGallery("filter-menu-chip")
        val chip = compose.onNode(hasContentDescription("Folder") and hasAnyAncestor(hasTestTag("filter-menu-chip")))
        chip.assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.DropdownList)).assertIsNotSelected()
        chip.performClick()
        compose.onNodeWithText("Biology").performClick()
        compose.onNode(hasContentDescription("Folder: Biology")).assertIsSelected()
        compose.onNode(hasContentDescription("Clear filter")).performClick()
        compose.onNode(hasContentDescription("Folder") and hasAnyAncestor(hasTestTag("filter-menu-chip"))).assertIsNotSelected()
    }

    @Test
    fun aLongValueIsCutInTheMiddle() {
        assertEquals("Biology", middleEllipsis("Biology", 24))
        val cut = middleEllipsis("A folder with a very long name for the middle", 24)
        assertEquals(24, cut.length)
        assertEquals(true, cut.startsWith("A folder wit") && cut.endsWith("the middle") && "…" in cut)
    }

    @Test
    fun everyThemeAndWindowHasTheChips() {
        compose.inEveryThemeAndWindow("tag-chip") { theme, window ->
            compose.onNodeWithTag("chip-filter-on").assert(
                SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Checkbox),
                { "$theme, $window" },
            )
        }
    }
}
