// SPDX-License-Identifier: GPL-3.0-or-later
package org.inkstead.app.lumen.shell

import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.sp
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.LumenGlowLight
import org.inkstead.inkdesign.rememberLumenBreathe

/** The board sizes each ellipse relative to both edges of the card, including on wide screens. */
@Composable
internal fun Modifier.lumenHeroLight(live: Boolean = false): Modifier {
    val ink = LocalInkColors.current
    if (LocalEink.current || !LumenGlowLight.shows(ink)) return this
    val level = rememberLumenBreathe(live)
    return drawWithCache {
        fun center(x: Float, y: Float) = Offset(size.width * if (layoutDirection == LayoutDirection.Rtl) 1f - x else x, size.height * y)
        val start = center(.28f, 1.05f)
        val end = center(.86f, .15f)
        val radius = (size.width * .46f).coerceAtLeast(1f)
        val small = (size.width * .26f).coerceAtLeast(1f)
        val main = Brush.radialGradient(
            0f to ink.glow, .55f to ink.glow.copy(alpha = if (ink.glow.alpha > .38f) .16f else .15f), 1f to Color.Transparent,
            center = start, radius = radius,
        )
        val secondary = Brush.radialGradient(listOf(ink.glow, Color.Transparent), end, small)
        onDrawBehind {
            scale(1f, size.height * 1.15f / radius, start) { drawCircle(main, radius, start, alpha = level()) }
            scale(1f, size.height * .85f / small, end) { drawCircle(secondary, small, end, alpha = level() * .5f) }
        }
    }
}

@Composable
internal fun lumenOverline() = MaterialTheme.typography.labelMedium.let {
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    it.copy(fontWeight = FontWeight.SemiBold, fontSize = if (rtl) 13.sp else 12.sp,
        lineHeight = 16.sp, letterSpacing = if (rtl) 0.sp else .8.sp)
}
