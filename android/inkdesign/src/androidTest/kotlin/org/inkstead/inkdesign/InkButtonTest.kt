// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.DeviceConfigurationOverride
import androidx.compose.ui.test.FontScale
import androidx.compose.ui.test.ForcedSize
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.then
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Button (`design/elements/button.json`) on Android: the variants, TalkBack, the row, in every theme and window. */
@RunWith(AndroidJUnit4::class)
class InkButtonTest {
    @get:Rule
    val compose = createComposeRule()

    private val isButton = SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Button)

    private val tags = listOf(
        "button-primary", "button-secondary", "button-quiet", "button-danger", "button-quiet-danger", "button-quiet-danger-disabled",
        "button-primary-disabled", "button-secondary-disabled",
        "button-icon-more", "button-icon-close", "button-icon-disabled",
    )

    @Test
    fun aButtonIsReadAsItsVerbAndActs() {
        compose.showGallery("button")
        // TalkBack: "Import PDF, button".
        compose.onNodeWithTag("button-primary").assert(isButton).assertIsEnabled().assertTextEquals("Import PDF")
        compose.onNodeWithTag("button-primary").performClick()
        compose.onNodeWithTag("button-pressed").assertTextEquals("Pressed 1 times")
        // A disabled one says so ("Import PDF, button, disabled") and does nothing.
        compose.onNodeWithTag("button-primary-disabled").assertIsNotEnabled().performClick()
        compose.onNodeWithTag("button-pressed").assertTextEquals("Pressed 1 times")
    }

    @Test
    fun aQuietDangerButtonIsReadAsAButton() {
        compose.showGallery("button")
        // "Remove, button"; disabled says so.
        compose.onNodeWithTag("button-quiet-danger").assert(isButton).assertIsEnabled().assertTextEquals("Remove")
        compose.onNodeWithTag("button-quiet-danger-disabled").assertIsNotEnabled()
    }

    @Test
    fun anIconButtonIsReadByItsLabel() {
        compose.showGallery("button")
        val more = compose.onNodeWithTag("button-icon-more")
        more.assert(isButton).assertWidthIsAtLeast(48.dp).assertHeightIsAtLeast(48.dp)
        assertEquals(listOf("More"), more.fetchSemanticsNode().config[SemanticsProperties.ContentDescription])
        compose.onNodeWithTag("button-icon-disabled").assertIsNotEnabled()
    }

    @Test
    fun thePrimaryActionIsAtTheTrailingEnd() {
        compose.showGallery("button", window = Window.TABLET)
        val secondary = compose.onNodeWithTag("button-secondary").getBoundsInRoot()
        val primary = compose.onNodeWithTag("button-primary").getBoundsInRoot()
        assertTrue("side by side, primary last", primary.left > secondary.right)
        assertEquals("on one line", primary.top, secondary.top)
    }

    @Test
    fun atTheLargestTextTheButtonsStackPrimaryOnTop() {
        compose.setContent {
            DeviceConfigurationOverride(
                DeviceConfigurationOverride.ForcedSize(Window.FOLDABLE_OUTER.size) then
                    DeviceConfigurationOverride.FontScale(2f),
            ) { InkGallery(org.inkstead.app.design.InkTokens.Theme.LIGHT, only = "button") }
        }
        val secondary = compose.onNodeWithTag("button-secondary").getBoundsInRoot()
        val primary = compose.onNodeWithTag("button-primary").getBoundsInRoot()
        assertTrue("stacked, primary on top", primary.bottom <= secondary.top)
        assertEquals("each the full width", primary.right - primary.left, secondary.right - secondary.left)
        // The label never truncates: the whole verb is there.
        compose.onNodeWithTag("button-primary").assertTextEquals("Import PDF")
    }

    @Test
    fun everyThemeAndWindowHasEveryButtonAtTouchSize() {
        compose.inEveryThemeAndWindow("button") { theme, window ->
            for (tag in tags) {
                compose.onNodeWithTag(tag).assert(isButton, { "$tag in $theme, $window" }).assertHeightIsAtLeast(48.dp)
            }
        }
    }
}
