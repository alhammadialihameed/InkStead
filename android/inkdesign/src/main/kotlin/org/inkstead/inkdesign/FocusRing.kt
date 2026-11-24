// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** The focus ring of every element (README "Focus"): 2 dp wide, 2 dp outside the element. */
internal val FocusRingWidth = 2.dp
internal val FocusRingGap = 2.dp

/**
 * Draws the focus ring around the element while [interactions] say it has focus. Compose gives an element
 * focus from a keyboard, a D-pad or a screen reader's focus, never from a touch, so a tap shows no ring.
 */
internal fun Modifier.inkFocusRing(interactions: InteractionSource, color: Color, corner: Dp): Modifier = composed {
    val focused by interactions.collectIsFocusedAsState()
    drawWithContent {
        drawContent()
        if (focused) {
            val gap = FocusRingGap.toPx()
            val width = FocusRingWidth.toPx()
            val inset = gap + width / 2
            drawRoundRect(
                color = color,
                topLeft = Offset(-inset, -inset),
                size = Size(size.width + 2 * inset, size.height + 2 * inset),
                cornerRadius = CornerRadius(corner.toPx() + inset),
                style = Stroke(width),
            )
        }
    }
}
