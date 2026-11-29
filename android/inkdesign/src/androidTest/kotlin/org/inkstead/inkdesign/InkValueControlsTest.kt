// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.Modifier
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.getValue
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Slider, Stepper and Text field (group 1) on Android: TalkBack, limits and errors, in every theme and window. */
@RunWith(AndroidJUnit4::class)
class InkValueControlsTest {
    @get:Rule
    val compose = createComposeRule()

    private fun within(tag: String, label: String) = compose.onNode(hasContentDescription(label) and hasAnyAncestor(hasTestTag(tag)))

    @Test
    fun aSliderIsReadWithItsLabelAndValue() {
        // In the device's own window: a forced phone window taller than a landscape tablet is scaled down to fit,
        // and its 48 dp would then measure smaller in the device's dp (every window is checked further down).
        compose.setContent { InkGallery(org.inkstead.app.design.InkTokens.Theme.LIGHT, only = "slider") }
        // TalkBack: "Target retention, 90 percent, slider".
        val slider = within("slider-continuous", "Target retention")
        slider.assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "90 percent"))
        slider.assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.ProgressBarRangeInfo))
        // The touch target, not the drawn track, is what must reach 48 dp.
        val touch = slider.fetchSemanticsNode().touchBoundsInRoot
        with(compose.density) { assertTrue("touch height ${touch.height.toDp()}", touch.height.toDp() >= 47.5.dp) }
        within("slider-disabled", "Eye comfort").assertIsNotEnabled()
    }

    @Test
    fun aSliderReportsTheEndOnce() {
        compose.setContent { InkGallery(org.inkstead.app.design.InkTokens.Theme.LIGHT, only = "slider") }
        compose.onNodeWithTag("slider-saved").assertTextContains("Saved -")
        // TalkBack's adjust, like a tap on the track: the value and then its end.
        within("slider-continuous", "Target retention").performSemanticsAction(SemanticsActions.SetProgress) { it(0.8f) }
        compose.onNodeWithTag("slider-saved").assertTextContains("Saved 80")
        within("slider-continuous", "Target retention").assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "80 percent"))
    }

    @Test
    fun aSliderReportsTheEndOnceInEink() {
        compose.setContent { InkGallery(org.inkstead.app.design.InkTokens.Theme.EINK, only = "slider") }
        within("slider-continuous", "Target retention").performSemanticsAction(SemanticsActions.SetProgress) { it(0.75f) }
        compose.onNodeWithTag("slider-saved").assertTextContains("Saved 75")
        within("slider-continuous", "Target retention").assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "75 percent"))
    }

    @Test
    fun aStepperStopsAtItsLimitsAndCanBeAdjusted() {
        compose.showGallery("stepper")
        val more = within("stepper-max", "More")
        // Maximum reviews is at 200, its highest: More is disabled ("More, button, disabled").
        more.assertIsNotEnabled()
        within("stepper-max", "Fewer").performClick()
        compose.onNodeWithTag("stepper-max").assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "190"))
        // TalkBack's adjust.
        compose.onNodeWithTag("stepper").performSemanticsAction(SemanticsActions.SetProgress) { it(25f) }
        compose.onNodeWithTag("stepper").assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "25"))
        within("stepper", "Fewer").assertHeightIsAtLeast(48.dp)
    }

    @Test
    fun aTextFieldKeepsItsLabelAndSaysItsError() {
        compose.showGallery("text-field")
        val field = compose.onNode(hasSetTextAction() and hasAnyAncestor(hasTestTag("text-field")) or (hasSetTextAction() and hasTestTag("text-field")))
        field.assertTextContains("Server address")
        val bad = compose.onNodeWithTag("text-field-error")
        val error = bad.fetchSemanticsNode().config.getOrElse(SemanticsProperties.Error) { "" }
        assertEquals("Enter an address like sync.example.com, without spaces.", error)
        compose.onNodeWithTag("text-field-disabled").assertIsNotEnabled()
    }

    @Test
    fun aRenameFieldOpensWithItsNameSelected() {
        var value by mutableStateOf(TextFieldValue("Lab notes", TextRange(0, 9)))
        compose.setContent {
            InkTheme(org.inkstead.app.design.InkTokens.Theme.LIGHT) {
                InkTextField(value, { value = it }, "Name", modifier = Modifier.testTag("rename"))
            }
        }
        val node = compose.onNodeWithTag("rename")
        node.assertTextContains("Lab notes")
        val selection = node.fetchSemanticsNode().config[SemanticsProperties.TextSelectionRange]
        assertEquals(TextRange(0, 9), selection)
        node.performTextReplacement("Lab 4")
        assertEquals("Lab 4", value.text)
    }

    @Test
    fun aPasswordIsHiddenUntilShown() {
        compose.showGallery("text-field")
        val password = compose.onNodeWithTag("text-field-password")
        compose.onNode(hasSetTextAction() and hasAnyAncestor(hasTestTag("text-field-password"))).performTextInput("correct horse")
        val shown = compose.onNode(hasSetTextAction() and hasAnyAncestor(hasTestTag("text-field-password")))
            .fetchSemanticsNode().config[SemanticsProperties.EditableText].text
        assertTrue("hidden: $shown", !shown.contains("correct"))
        compose.onNode(androidx.compose.ui.test.hasText("Strong") and hasAnyAncestor(hasTestTag("text-field-password"))).assertExists()
        password.assertExists()
    }

    @Test
    fun everyThemeAndWindowKeepsTheValueControls() {
        compose.inEveryThemeAndWindow("stepper") { theme, window ->
            within("stepper", "More").assertHeightIsAtLeast(48.dp)
            compose.onNodeWithTag("stepper").assert(
                SemanticsMatcher.expectValue(SemanticsProperties.ContentDescription, listOf("New cards a day")),
                { "stepper in $theme, $window" },
            )
        }
    }
}
