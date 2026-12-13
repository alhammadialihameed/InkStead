// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors

/**
 * Real audio waveform bars for a voice message bubble (board `.vc-wave`: 3 dp wide rounded bars,
 * 2 dp gap). Bars up to [progress] take the accent; later bars stay muted. Mirrors in RTL.
 */
@Composable
fun LumenWaveform(
    levels: List<Float>,
    progress: Float,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    val active = if (eink) ink.onSurface else ink.accent
    val rest = if (eink) ink.outlineStrong else ink.onSurfaceMuted.copy(alpha = 0.7f)
    Canvas(modifier.height(28.dp)) {
        if (levels.isEmpty() || size.width <= 0f) return@Canvas
        val barWidth = 3.dp.toPx()
        val step = 5.dp.toPx()
        val count = ((size.width + 2.dp.toPx()) / step).toInt().coerceIn(1, levels.size)
        val total = count * step - 2.dp.toPx()
        val startX = ((size.width - total) / 2f).coerceAtLeast(0f)
        val rtl = layoutDirection == LayoutDirection.Rtl
        val minHalf = 2.dp.toPx()
        val maxHalf = (center.y - 2.dp.toPx()).coerceAtLeast(minHalf)
        val played = progress.coerceIn(0f, 1f)
        for (i in 0 until count) {
            val sample = if (count == levels.size) {
                levels[i]
            } else {
                val from = i * levels.size / count
                val to = ((i + 1) * levels.size / count).coerceAtLeast(from + 1).coerceAtMost(levels.size)
                var peak = 0f
                for (j in from until to) peak = maxOf(peak, levels[j])
                peak
            }
            val x = startX + i * step + barWidth / 2f
            val at = if (rtl) size.width - x else x
            val half = (minHalf + (maxHalf - minHalf) * sample.coerceIn(0f, 1f)).coerceAtMost(maxHalf)
            val fraction = (i + 0.5f) / count.toFloat()
            val color = if (played > 0f && fraction <= played) active else rest
            drawLine(color, Offset(at, center.y - half), Offset(at, center.y + half), barWidth, StrokeCap.Round)
        }
    }
}
