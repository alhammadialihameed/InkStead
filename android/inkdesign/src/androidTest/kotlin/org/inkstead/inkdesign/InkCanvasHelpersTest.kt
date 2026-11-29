// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Group 5C: the things drawn on the canvas, and how TalkBack reaches them. */
@RunWith(AndroidJUnit4::class)
class InkCanvasHelpersTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun theCanvasThingsAreReachedByTheScreenReader() {
        compose.showGallery("canvas")
        compose.onNode(hasContentDescription("Lasso selection, 3 strokes")).assertIsSelected()
        compose.onNode(hasContentDescription("Tape 1, covered")).performClick()
        compose.onNodeWithTag("canvas-activated").assertTextEquals("Activated 1")
    }

    @Test
    fun everyThemeAndWindowDrawsThem() {
        compose.inEveryThemeAndWindow("canvas") { _, _ ->
            compose.onNode(hasContentDescription("Lasso selection, 3 strokes")).assertExists()
        }
    }
}
