// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign.lumen.tasks

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkIcon
import org.inkstead.inkdesign.TagChipTokens
import org.inkstead.inkdesign.needsSelectedEdge

/** The Tasks boards use the secondary container for Add and selection, tertiary for reminders. */
class TaskColors(val tonal: Color, val onTonal: Color, val notice: Color, val onNotice: Color) {
    companion object {
        private val light = TaskColors(Color(0xFFE2E5F5), Color(0xFF1A2140), Color(0xFFEAE2FF), Color(0xFF2A1470))
        private val dark = TaskColors(Color(0xFF2D3146), Color(0xFFDDE1F5), Color(0xFF3B2C7A), Color(0xFFE9E2FF))
        private val paper = TaskColors(Color(0xFFECE4D3), Color(0xFF2B2418), light.notice, light.onNotice)

        @Composable
        fun current(): TaskColors = when (val ink = LocalInkColors.current) {
            InkTokens.light -> light
            InkTokens.dark -> dark
            InkTokens.paper -> paper
            else -> TaskColors(ink.accentContainer, ink.onAccentContainer, ink.aiContainer, ink.onSurface)
        }
    }
}

enum class TaskTileHue(val fill: Color) {
    Today(Color(0xFF1F5EFF)), Upcoming(Color(0xFFE0A920)), Flagged(Color(0xFFE5484D)),
    All(Color(0xFF5B6478)), Done(Color(0xFF8E8E93)),
}

@Composable
fun TaskAddButton(label: String, enabled: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskColors.current()
    FilledTonalButton(
        onClick = onClick, enabled = enabled, modifier = modifier,
        contentPadding = PaddingValues(horizontal = 24.dp, vertical = 8.dp),
        colors = ButtonDefaults.filledTonalButtonColors(containerColor = colors.tonal, contentColor = colors.onTonal),
    ) {
        Text(label, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
fun TaskFilterChip(label: String, icon: Painter, selected: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val colors = TaskColors.current()
    val eink = LocalEink.current
    val needsEdge = needsSelectedEdge(ink, eink, org.inkstead.inkdesign.LocalLumenSelection.current)
    FilterChip(
        selected = selected, onClick = onClick, modifier = modifier, shape = RoundedCornerShape(8.dp),
        label = { Text(label, fontWeight = FontWeight.SemiBold) },
        leadingIcon = {
            Icon(if (selected) painterResource(InkIcon.Check.res) else icon, null, Modifier.size(18.dp))
        },
        colors = FilterChipDefaults.filterChipColors(
            containerColor = Color.Transparent, labelColor = ink.onSurfaceMuted, iconColor = ink.onSurfaceMuted,
            selectedContainerColor = if (eink) ink.onSurface else colors.tonal,
            selectedLabelColor = if (eink) ink.surface else colors.onTonal,
            selectedLeadingIconColor = if (eink) ink.surface else colors.onTonal,
        ),
        border = if (selected && !needsEdge) null else FilterChipDefaults.filterChipBorder(
            enabled = true, selected = selected,
            borderColor = if (needsEdge) TagChipTokens.edge(ink) else lerp(ink.surfaceGrouped, ink.outlineStrong, 0.38f),
            selectedBorderColor = TagChipTokens.selectedEdge(ink), selectedBorderWidth = 1.5.dp,
        ),
    )
}
