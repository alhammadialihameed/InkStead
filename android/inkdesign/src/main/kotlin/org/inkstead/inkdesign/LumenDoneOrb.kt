// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors

/**
 * The check in its rings at the trailing end of a wide hero (board Tablet-Sync, `sy2-orb`): everything is in step.
 * Decoration: the words beside it say the same. Left out where the theme has no glow (high contrast, Increase contrast)
 * and on e-ink, as the board does.
 */
@Composable
fun LumenDoneOrb(check: Painter, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    if (LumenSettingsTileLook.isPlain(ink, LocalEink.current)) return
    Box(contentAlignment = Alignment.Center, modifier = modifier.size(150.dp).clearAndSetSemantics {}) {
        Canvas(Modifier.matchParentSize()) {
            val radius = size.minDimension / 2f
            val center = Offset(size.width / 2f, size.height / 2f)
            val ring = ink.accent.copy(alpha = 0.22f)
            drawCircle(Brush.radialGradient(listOf(ring, Color.Transparent), center, radius), radius, center)
            drawCircle(ring, radius - 1.dp.toPx(), center, style = Stroke(1.dp.toPx()))
            val dash = 4.dp.toPx()
            drawCircle(
                ink.accent.copy(alpha = 0.30f),
                radius * 0.6f,
                center,
                style = Stroke(1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(dash, dash))),
            )
        }
        Box(contentAlignment = Alignment.Center, modifier = Modifier.size(64.dp).background(ink.successContainer, CircleShape)) {
            Icon(check, contentDescription = null, tint = ink.success, modifier = Modifier.size(34.dp))
        }
    }
}
