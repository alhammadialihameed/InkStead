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
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Checkbox (`design/elements/checkbox.json`) on Android: the settings row and the task row, in every theme and window. */
@RunWith(AndroidJUnit4::class)
class InkCheckboxTest {
    @get:Rule
    val compose = createComposeRule()

    private val isCheckbox = SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Checkbox)

    @Test
    fun aSettingsChoiceIsOneCheckboxWithItsLabel() {
        compose.showGallery("checkbox")
        compose.onNodeWithTag("checkbox-row-off").assert(isCheckbox).assertIsOff().assertTextEquals("Dots").performClick().assertIsOn()
        compose.onNodeWithTag("checkbox-row-disabled-on").assertIsNotEnabled().assertIsOn()
    }

    @Test
    fun aTaskBoxMarksItDoneAndItsTextOpensIt() {
        compose.showGallery("checkbox")
        // TalkBack: "Not checked, Hand in the lab report, Friday, Chemistry, checkbox".
        val box = compose.onNode(hasContentDescription("Hand in the lab report, Friday, Chemistry"))
        box.assert(isCheckbox).assertIsOff()
        box.performClick().assertIsOn()
        compose.onNodeWithText("Hand in the lab report").performClick()
        compose.onNodeWithTag("checkbox-opened").assertTextEquals("Opened 1 times")
        // Done stays in place, still a task.
        box.assertIsOn()
    }

    @Test
    fun everyThemeAndWindowHasTheRowsAtTouchSize() {
        compose.inEveryThemeAndWindow("checkbox") { theme, window ->
            for (tag in listOf("checkbox-row-on", "checkbox-row-off", "checkbox-row-disabled-on")) {
                compose.onNodeWithTag(tag).assert(isCheckbox, { "$tag in $theme, $window" }).assertHeightIsAtLeast(48.dp)
            }
        }
    }
}
