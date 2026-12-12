// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.ComposeTestRule

/** A displayed semantics node can precede its first frame. Wait for ink on the label itself. */
internal fun ComposeTestRule.waitForDrawnText(label: SemanticsNodeInteraction) {
    label.assertIsDisplayed()
    waitUntil(10_000) {
        val pixels = label.captureToImage().toPixelMap()
        val background = pixels[0, 0]
        (0 until pixels.height).any { y ->
            (0 until pixels.width).any { x -> pixels[x, y] != background }
        }
    }
}
