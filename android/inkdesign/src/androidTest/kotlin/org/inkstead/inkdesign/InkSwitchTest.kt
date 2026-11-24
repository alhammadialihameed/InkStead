// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Switch (`design/elements/switch.json`) on Android: its states, TalkBack and the row, in every theme and window. */
@RunWith(AndroidJUnit4::class)
class InkSwitchTest {
    @get:Rule
    val compose = createComposeRule()

    private val isSwitch = SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Switch)

    @Test
    fun theRowIsOneSwitchWithItsTitleAndHint() {
        compose.showGallery("switch")
        val row = compose.onNodeWithTag("switch-row-off")
        row.assert(isSwitch).assertIsOff().assertIsEnabled().assertHeightIsAtLeast(48.dp)
        // TalkBack: "Off, Show streak, On the Study screen, switch".
        val text = row.fetchSemanticsNode().config[SemanticsProperties.Text].joinToString(", ") { it.text }
        assertEquals("Show streak, On the Study screen", text)
        row.performClick().assertIsOn()
        row.performClick().assertIsOff()
    }

    @Test
    fun aDisabledSwitchSaysSoAndDoesNotFlip() {
        compose.showGallery("switch")
        compose.onNodeWithTag("switch-row-disabled-off").assertIsNotEnabled().assertIsOff().performClick().assertIsOff()
        compose.onNodeWithTag("switch-row-disabled-on").assertIsNotEnabled().assertIsOn()
    }

    @Test
    fun everyThemeAndWindowShowsTheSameSwitches() {
        compose.inEveryThemeAndWindow("switch") { theme, window ->
            for (tag in listOf("switch-row-off", "switch-row-on", "switch-row-disabled-off", "switch-row-disabled-on")) {
                compose.onNodeWithTag(tag).assert(isSwitch, { "$tag in $theme, $window" }).assertHeightIsAtLeast(48.dp)
            }
            compose.onNodeWithTag("switch-row-on").assertIsOn()
            compose.onNodeWithTag("switch-row-disabled-off").assertIsNotEnabled()
        }
    }
}
