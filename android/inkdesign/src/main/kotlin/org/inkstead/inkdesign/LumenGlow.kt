// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors

/**
 * Glow (group 2, `design/elements/glow.json`): the one blue Lumen light behind one hero card of a place (the Today
 * hero, the FirstRun welcome); never behind reading or writing, never on a list. Two radial lights in the glow token
 * (tint at 36 % light, 40 % dark): a large one from the leading top corner, a small one at the trailing top; both
 * mirror in right-to-left. It breathes only while [live] (syncing, recording, AI working); with Reduce motion it holds
 * still. The glow token is transparent in high contrast, Increase contrast and e-ink, so there the card is plain.
 * Android ladder step: none, our own Box with the Lumen card and a Canvas behind the content.
 */
@Composable
fun LumenGlow(live: Boolean, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    val ink = LocalInkColors.current
    Box(modifier.lumenCard()) {
        if (LumenGlowLight.shows(ink)) {
            val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
            val breathe = rememberLumenBreathe(live)
            Canvas(Modifier.matchParentSize()) {
                // The lights breathe, not the canvas: a smaller canvas would show its straight edges inside the card.
                val level = breathe()
                for (light in LumenGlowLight.lights(rtl)) {
                    val center = Offset(size.width * light.x, size.height * light.y)
                    val radius = size.maxDimension * light.radius * LumenMotion.breatheScale(level)
                    drawCircle(
                        Brush.radialGradient(listOf(ink.glow.copy(alpha = ink.glow.alpha * light.strength * level), Color.Transparent), center, radius),
                        radius,
                        center,
                    )
                }
            }
        }
        Column(Modifier.padding(20.dp), content = content)
    }
}

/** Where the glow's lights sit, as fractions of the card, and when there is a glow at all. */
object LumenGlowLight {
    class Light(val x: Float, val y: Float, val radius: Float, val strength: Float)

    /** No light where the glow token is transparent: high contrast, Increase contrast and e-ink. */
    fun shows(colors: InkTokens.Colors): Boolean = colors.glow.alpha > 0f

    /** The large light at the leading top corner and the small one at the trailing top. */
    fun lights(rtl: Boolean): List<Light> {
        val lead = if (rtl) 1f else 0f
        val trail = if (rtl) 0.18f else 0.82f
        return listOf(Light(lead, 0f, 0.9f, 1f), Light(trail, 0.05f, 0.45f, 0.7f))
    }
}
