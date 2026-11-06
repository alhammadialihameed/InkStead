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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/*
 * Property values as chips (flow 3): a status on its tone, tags on the accent container, other
 * values on the raised surface with an outline, and a task count as a bar. The note's chip line,
 * Note info, and the table and kanban views of a base share them.
 */

/** Background and text color of a status chip. */
@Composable
fun statusColors(value: String): Pair<Color, Color> {
    val ink = LocalInkColors.current
    return when (BaseLook.statusTone(value)) {
        StatusTone.Success -> ink.successContainer to ink.success
        StatusTone.Accent -> ink.accentContainer to ink.onAccentContainer
        StatusTone.Warning -> ink.warningContainer to ink.warning
        StatusTone.Neutral -> ink.surfaceSunken to ink.onSurfaceMuted
    }
}

/** The dot of a kanban column of statuses. */
@Composable
fun statusDot(value: String): Color {
    val ink = LocalInkColors.current
    return when (BaseLook.statusTone(value)) {
        StatusTone.Success -> ink.success
        StatusTone.Accent -> ink.accent
        StatusTone.Warning -> ink.warning
        StatusTone.Neutral -> ink.outlineStrong
    }
}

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
