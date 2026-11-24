// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Group 5A, the tray and pen controls, on Android. */
@RunWith(AndroidJUnit4::class)
class InkPenToolsTest {
    @get:Rule
    val compose = createComposeRule()

    private val radio = SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.RadioButton)

    @Test
    fun aSwatchIsChosenAndIsTouchSize() {
        compose.showGallery("swatch")
        val blue = compose.onNode(hasContentDescription("Blue") and radio and hasAnyAncestor(hasTestTag("swatches-pen")))
        blue.assertIsSelected().assertWidthIsAtLeast(48.dp).assertHeightIsAtLeast(48.dp)
        compose.onNode(hasContentDescription("White") and radio).performClick().assertIsSelected()
        blue.assertIsNotSelected()
    }

    @Test
    fun aWidthIsChosen() {
        compose.showGallery("width-picker")
        compose.onNode(hasContentDescription("0.5 millimeters")).assertIsSelected()
        compose.onNode(hasContentDescription("1 millimeter")).performClick().assertIsSelected()
    }

    @Test
    fun theWidthSliderIsReadInMillimeters() {
        compose.showGallery("width-slider")
        val slider = compose.onNode(hasContentDescription("Width") and SemanticsMatcher.keyIsDefined(SemanticsProperties.ProgressBarRangeInfo))
        slider.assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "0.7 millimeters"))
        slider.performSemanticsAction(SemanticsActions.SetProgress) { it(2f) }
        slider.assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "2.0 millimeters"))
    }

    @Test
    fun theTraysToolsAreTogglesOneChosen() {
        compose.showGallery("tool-tray")
        compose.onNode(SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, "Tools")).assertExists()
        compose.onNode(hasContentDescription("Pen, blue")).assertIsOn().assertHeightIsAtLeast(48.dp)
        compose.onNode(hasContentDescription("Eraser")).performClick().assertIsOn()
    }

    @Test
    fun aSavedPenIsReadInFullAndChosen() {
        compose.showGallery("pen-box")
        compose.onNode(hasContentDescription("Blue, fountain pen, 0.7 millimeters, Ink") and radio).assertIsSelected()
        compose.onNode(hasContentDescription("Black, ballpoint pen, 0.5 millimeters, Ink") and radio).performClick().assertIsSelected()
    }

    @Test
    fun theColorPickerHasTheEyedropperAndOpacity() {
        compose.showGallery("color-picker")
        compose.onNode(hasText("Eyedropper")).performClick()
        compose.onNodeWithTag("color-dropper").assertTextEquals("Eyedropper 1")
        compose.onNode(hasContentDescription("Opacity") and SemanticsMatcher.keyIsDefined(SemanticsProperties.ProgressBarRangeInfo))
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "100 percent"))
    }

    @Test
    fun toolOptionsAreAPane() {
        compose.showGallery("tool-options-panel")
        compose.onNode(SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, "Eraser options")).assertExists()
        compose.onNode(hasText("Part of a stroke") and radio).performClick().assertIsSelected()
    }
}
