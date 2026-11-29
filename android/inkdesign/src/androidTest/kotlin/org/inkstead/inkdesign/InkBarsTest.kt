// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Toolbar and Tab bar (group 2) on Android: the bar's buttons, and the sections in a bar or a rail by window. */
@RunWith(AndroidJUnit4::class)
class InkBarsTest {
    @get:Rule
    val compose = createComposeRule()

    private fun section(name: String) = compose.onNode(hasText(name) and hasAnyAncestor(hasTestTag("tab-bar")) and
        SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected))

    @Test
    fun theToolbarsButtonsAreReadByName() {
        compose.showGallery("toolbar")
        compose.onNode(hasContentDescription("Navigate up") and hasClickAction()).assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("toolbar-backs").assertTextEquals("Back 1")
        // "Draw with finger, off, toggle".
        compose.onNode(hasContentDescription("Draw with finger") and hasClickAction()).assertIsOff().performClick().assertIsOn()
        // The button itself, not its tooltip anchor (which carries the name too and answers a long press).
        compose.onNode(hasContentDescription("Redo") and SemanticsMatcher.keyIsDefined(SemanticsProperties.Disabled)).assertIsNotEnabled()
    }

    @Test
    fun aPhoneHasTheSectionsInABarAtTheBottom() {
        compose.showGallery("tab-bar", window = Window.PHONE)
        val notes = section("Notes")
        notes.assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab)).assertIsSelected().assertHeightIsAtLeast(48.dp)
        val today = section("Today").getBoundsInRoot()
        val study = section("Study").getBoundsInRoot()
        assertTrue("side by side", study.left > today.right && today.top == study.top)
        section("Study").performClick().assertIsSelected()
        compose.onNodeWithTag("tab-bar-content").assertTextEquals("Study")
    }

    @Test
    fun aTabletHasTheSectionsInARail() {
        compose.showGallery("tab-bar", window = Window.TABLET)
        val today = section("Today").getBoundsInRoot()
        val notes = section("Notes").getBoundsInRoot()
        assertTrue("one above the other", notes.top > today.bottom)
    }

    @Test
    fun everyThemeAndWindowShowsTheFiveSections() {
        compose.inEveryThemeAndWindow("tab-bar") { theme, window ->
            for (name in listOf("Today", "Notes", "Study", "Tasks", "Voice")) {
                section(name).assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab), { "$name in $theme, $window" })
            }
        }
    }
}
