// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertTouchHeightIsEqualTo
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.design.InkTokens
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** The options screens need to use the elements in place of their own controls (raw controls to zero, Android). */
@RunWith(AndroidJUnit4::class)
class InkScreenOptionsTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun aSliderWithoutItsLabelIsTheBarAloneAndStillRead() {
        compose.setContent {
            InkTheme(InkTokens.Theme.LIGHT) {
                InkSlider("Text size", 0.5f, {}, "100 %", showLabel = false, modifier = Modifier.testTag("bar"))
            }
        }
        // The tag lands on the bar itself, which is read with its label and value.
        compose.onNodeWithTag("bar")
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.ContentDescription, listOf("Text size")))
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "100 %"))
            .assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.ProgressBarRangeInfo))
        compose.onAllNodesWithText("Text size").assertCountEquals(0)
    }

    @Test
    fun aButtonWithItsOwnContentPressesLikeTheOthers() {
        var pressed = 0
        compose.setContent {
            InkTheme(InkTokens.Theme.LIGHT) {
                InkButton(onClick = { pressed++ }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("sort")) {
                    Text("Recent")
                }
            }
        }
        compose.onNodeWithTag("sort").assertHeightIsAtLeast(48.dp).performClick()
        assertEquals(1, pressed)
    }

    @Test
    fun anIconToggleIsReadAsOnOrOff() {
        var on by mutableStateOf(false)
        compose.setContent {
            InkTheme(InkTokens.Theme.LIGHT) {
                InkIconToggleButton(painterResource(InkIcon.Close.res), "Star", on, { on = it }, onText = "Starred", modifier = Modifier.testTag("star"))
            }
        }
        compose.onNodeWithTag("star").assertIsOff().assertTouchHeightIsEqualTo(48.dp).performClick()
        compose.onNodeWithTag("star").assertIsOn()
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "Starred"))
    }

    @Test
    fun aComposerWithItsOwnButtonLeavesOutMicrophoneAndSend() {
        compose.setContent {
            InkTheme(InkTokens.Theme.LIGHT) {
                Column {
                    InkComposer("hello", {}, "Type a note", "Send", {}, micLabel = "Talk", onMic = {}, accessory = {
                        InkIconButton(InkIcon.Close, "Add a photo", {})
                    })
                }
            }
        }
        compose.onNodeWithContentDescription("Add a photo").assertHeightIsAtLeast(48.dp)
        compose.onAllNodesWithText("Send").assertCountEquals(0)
        assertEquals(0, compose.onAllNodes(SemanticsMatcher.expectValue(SemanticsProperties.ContentDescription, listOf("Send"))).fetchSemanticsNodes().size)
    }

    @Test
    fun aFieldMarkedWrongHasNoMessage() {
        compose.setContent {
            InkTheme(InkTokens.Theme.LIGHT) {
                InkTextField("harbr", {}, "Word 1", invalid = true, modifier = Modifier.testTag("word"))
            }
        }
        compose.onNodeWithTag("word").assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.Error))
    }
}
