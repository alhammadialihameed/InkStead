// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/*
 * Property values as chips (flow 3): a status on its tone, tags on the accent container, other
 * values on the raised surface with an outline, and a task count as a bar. The note's chip line,
 * Note info, and the table and kanban views of a base share them.
 */

/**
 * The status colors of Main.dc.html's TONE map (chip background and text) and its kanban dots,
 * with counterparts for the dark theme. They are flow 3's own; the shared tokens have no green.
 */
object StatusPalette {
    private class Tone(val bg: Long, val fg: Long, val dot: Long)

    private val light = mapOf(
        StatusTone.Planned to Tone(0xFFE9EEEE, 0xFF152022, 0xFF9AA9AB),
        StatusTone.Draft to Tone(0xFFFBEDD0, 0xFF5C3B00, 0xFFD99A1E),
        StatusTone.Review to Tone(0xFFDDE7F7, 0xFF173A73, 0xFF3F6FC4),
        StatusTone.Done to Tone(0xFFDCEFE0, 0xFF14462A, 0xFF2A9D4B),
    )
    private val dark = mapOf(
        StatusTone.Planned to Tone(0xFF263031, 0xFFE5EDED, 0xFF7B8E90),
        StatusTone.Draft to Tone(0xFF3A2908, 0xFFF3C86E, 0xFFE0A93A),
        StatusTone.Review to Tone(0xFF172A47, 0xFFADC6F2, 0xFF6F95DA),
        StatusTone.Done to Tone(0xFF143220, 0xFF9AD8AC, 0xFF4CBB6C),
    )

    private fun tone(value: String, isDark: Boolean): Tone? = (if (isDark) dark else light)[BaseLook.statusTone(value)]

    fun colors(value: String, isDark: Boolean): Pair<Color, Color>? = tone(value, isDark)?.let { Color(it.bg) to Color(it.fg) }

    fun dot(value: String, isDark: Boolean): Color? = tone(value, isDark)?.let { Color(it.dot) }
}

@Composable
private fun isDarkInk(): Boolean = LocalInkColors.current.surface.luminance() < 0.5f

/** Background and text color of a status chip. */
@Composable
fun statusColors(value: String): Pair<Color, Color> {
    val ink = LocalInkColors.current
    return StatusPalette.colors(value, isDarkInk()) ?: (ink.surfaceSunken to ink.onSurfaceMuted)
}

/** The dot of a kanban column of statuses. */
@Composable
fun statusDot(value: String): Color = StatusPalette.dot(value, isDarkInk()) ?: LocalInkColors.current.outlineStrong

/** Background and text color of a category chip: four tones, the same value always the same. */
@Composable
fun categoryColors(value: String): Pair<Color, Color> {
    val ink = LocalInkColors.current
    return when (BaseLook.categoryTone(value)) {
        0 -> ink.accentContainer to ink.onAccentContainer
        1 -> ink.successContainer to ink.success
        2 -> ink.warningContainer to ink.warning
        else -> ink.dangerContainer to ink.danger
    }
}

/** A small chip, 24 high with 7 corners, as the property chips of round 4. */
@Composable
fun ValueChip(text: String, background: Color, foreground: Color, modifier: Modifier = Modifier, outline: Color? = null) {
    val shape = RoundedCornerShape(7.dp)
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .heightIn(min = 24.dp)
            .background(background, shape)
            .then(if (outline != null) Modifier.border(1.dp, outline, shape) else Modifier)
            .padding(horizontal = 8.dp, vertical = 2.dp),
    ) {
        Text(
            text,
            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Medium),
            color = foreground,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
fun StatusChip(value: String, modifier: Modifier = Modifier) {
    val (bg, fg) = statusColors(value)
    ValueChip(value, bg, fg, modifier)
}

@Composable
fun TagChip(tag: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    ValueChip(isolate("#${tag.removePrefix("#")}"), ink.accentContainer, ink.onAccentContainer, modifier)
}

@Composable
fun PlainChip(text: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    ValueChip(isolate(text), ink.surfaceRaised, ink.onSurface, modifier, outline = ink.outline)
}

/** "2/4" as a bar and the count; a full bar in the success color. */
@Composable
fun ProgressCell(done: Int, total: Int, modifier: Modifier = Modifier, barWidth: androidx.compose.ui.unit.Dp = 72.dp) {
    val ink = LocalInkColors.current
    val full = done >= total
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = modifier) {
        Box(
            Modifier
                .width(barWidth)
                .height(4.dp)
                .background(ink.surfaceSunken, CircleShape),
        ) {
            Box(
                Modifier
                    .fillMaxHeight()
                    .fillMaxWidth(if (total > 0) done.toFloat() / total else 0f)
                    .background(if (full) ink.success else ink.accent, CircleShape),
            )
        }
        Text("$done/$total", style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
    }
}

/** A person's initial in a small circle, for kanban cards. */
@Composable
fun InitialBadge(name: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .size(20.dp)
            .background(ink.surfaceSunken, CircleShape),
    ) {
        Text(BaseLook.initial(name), style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface)
    }
}
