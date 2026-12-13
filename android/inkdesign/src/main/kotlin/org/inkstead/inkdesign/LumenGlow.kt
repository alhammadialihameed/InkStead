// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.drawscope.scale
import org.inkstead.app.design.LocalEink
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

/** The board sizes each ellipse relative to both edges of the card, including on wide screens. */
@Composable
fun Modifier.lumenHeroLight(live: Boolean = false): Modifier {
    val ink = LocalInkColors.current
    if (LocalEink.current || !LumenGlowLight.shows(ink)) return this
    val level = rememberLumenBreathe(live)
    return drawWithCache {
        fun center(x: Float, y: Float): Offset {
            val fraction = if (layoutDirection == LayoutDirection.Rtl) 1f - x else x
            return Offset(size.width * fraction, size.height * y)
        }
        val start = center(.28f, 1.05f)
        val end = center(.86f, .15f)
        val radius = (size.width * .46f).coerceAtLeast(1f)
        val small = (size.width * .26f).coerceAtLeast(1f)
        val middle = ink.glow.copy(alpha = if (ink.glow.alpha > .38f) .16f else .15f)
        val main = Brush.radialGradient(
            0f to ink.glow, .55f to middle, 1f to Color.Transparent,
            center = start, radius = radius,
        )
        val secondary = Brush.radialGradient(listOf(ink.glow, Color.Transparent), end, small)
        onDrawBehind {
            scale(1f, size.height * 1.15f / radius, start) { drawCircle(main, radius, start, alpha = level()) }
            scale(1f, size.height * .85f / small, end) { drawCircle(secondary, small, end, alpha = level() * .5f) }
        }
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
