// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Group 10, outside the app, on Android. */
@RunWith(AndroidJUnit4::class)
class InkSystemTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun theTileReadsItsNameAndApp() {
        compose.showGallery("quick-note-tile")
        compose.onNodeWithTag("tile").assertContentDescriptionEquals("Quick note, Inkstead").assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("tile-log").assertTextEquals("Taps 1")
    }

    @Test
    fun theLiveUpdateReadsAsOneAndActs() {
        compose.showGallery("live-update")
        compose.onNode(hasContentDescription("Inkstead, Focus, Biology, 18:42 left, Block 2 of 4, progress 2 of 4")).assertExists()
        compose.onNodeWithText("Leave focus").assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("live-log").assertTextEquals("Log leave")
    }

    @Test
    fun theWidgetButtonsAreButtons() {
        compose.showGallery("widget")
        compose.onNode(hasContentDescription("Write")).assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithTag("widget-log").assertTextEquals("Log write")
        compose.onNode(hasContentDescription("Photo")).performClick()
        compose.onNodeWithTag("widget-log").assertTextEquals("Log photo")
        compose.onNodeWithText("Yesterday, overdue").assertExists()
    }

    @Test
    fun systemColorsComeFromTheTokensInLightAndDark() {
        val light = InkSystemColors.widget(dark = false)
        val dark = InkSystemColors.widget(dark = true)
        assertNotEquals(light.fill, dark.fill)
        assertNotEquals(Color.Unspecified, light.button)
        assertEquals(InkSystemColors.liveUpdate(false).accent.toArgb(), InkSystemColors.liveUpdate(false).accentArgb)
    }

    @Test
    fun everyThemeAndWindowShowsTheWidgetButtonsAtTouchSize() {
        compose.inEveryThemeAndWindow("widget") { _, _ ->
            compose.onNode(hasContentDescription("Type")).assertHeightIsAtLeast(48.dp)
        }
    }
}
