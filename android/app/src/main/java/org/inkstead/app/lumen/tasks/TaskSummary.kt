// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.time.LocalDate
import org.inkstead.app.R
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.tasks.TaskGroups
import org.inkstead.inkdesign.LumenSettingsTileLook
import org.inkstead.inkdesign.lumen.tasks.TaskTileHue
import org.inkstead.inkdesign.lumenCard

internal enum class TaskSummary(val label: Int, val icon: Int, val hue: TaskTileHue) {
    Today(R.string.kb_today, R.drawable.ic_today, TaskTileHue.Today),
    Upcoming(R.string.lumen_tasks_upcoming, R.drawable.ic_sym_calendar, TaskTileHue.Upcoming),
    Flagged(R.string.lumen_tasks_flagged, R.drawable.ic_kb_flag, TaskTileHue.Flagged),
    All(R.string.lumen_tasks_all, R.drawable.ic_kb_inbox, TaskTileHue.All),
    Done(R.string.kb_done_tasks, R.drawable.ic_check, TaskTileHue.Done);

    fun includes(task: TaskItem, today: LocalDate): Boolean {
        if (task.done || this == Done) return task.done && this == Done
        return when (this) {
            Today -> TaskGroups.dateOf(task)?.let { it <= today } == true
            Upcoming -> TaskGroups.dateOf(task)?.let { it > today } == true
            Flagged -> task.priority > 0
            All -> true
            Done -> false
        }
    }
}

@Composable
internal fun TaskTiles(tasks: List<TaskItem>, today: LocalDate, active: TaskSummary?, phone: Boolean, select: (TaskSummary) -> Unit) {
    val counts = remember(tasks, today) { taskCounts(tasks, today) }
    if (phone) {
        Column(
            Modifier.fillMaxWidth().padding(top = 8.dp).testTag("taskTileGrid"),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            for (pair in TaskSummary.entries.chunked(2)) {
                Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    for (tile in pair) {
                        SmartTile(tile, counts.getValue(tile), active == tile,
                            Modifier.weight(1f).fillMaxHeight()) { select(tile) }
                    }
                    if (pair.size == 1) Spacer(Modifier.weight(1f))
                }
            }
        }
        return
    }
    BoxWithConstraints(Modifier.fillMaxWidth().padding(vertical = 14.dp)) {
        val width = maxOf(90.dp, 86.dp * LocalDensity.current.fontScale)
        val gap = 10.dp
        // Decide by the width this list really has (inspector, split screen, text size): as many tiles
        // per row as fit, wrapping the rest to the next row, so no tile slides out of view.
        val perRow = ((maxWidth + gap) / (width + gap)).toInt().coerceIn(2, TaskSummary.entries.size)
        Column(Modifier.fillMaxWidth().selectableGroup().testTag("taskTileRow"), verticalArrangement = Arrangement.spacedBy(gap)) {
            for (chunk in TaskSummary.entries.chunked(perRow)) {
                Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(gap)) {
                    chunk.forEach { tile ->
                        SmartTile(tile, counts.getValue(tile), active == tile,
                            Modifier.weight(1f).fillMaxHeight(), compact = true) { select(tile) }
                    }
                    repeat(perRow - chunk.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

@Composable
private fun SmartTile(tile: TaskSummary, count: Int, selected: Boolean, modifier: Modifier,
    compact: Boolean = false, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val monochrome = selected && LocalEink.current
    val shape = RoundedCornerShape(org.inkstead.inkdesign.LumenSurfaces.cardRadius)
    val color = if (monochrome) ink.surface else ink.onSurface
    val plain = LumenSettingsTileLook.isPlain(ink, LocalEink.current)
    val fill = if (plain) ink.accent else tile.hue.fill
    val tint = if (plain) ink.onAccent else org.inkstead.app.design.InkTokens.light.onAccent
    val number = java.text.NumberFormat.getIntegerInstance(LocalConfiguration.current.locales[0])
    Column(
        modifier.lumenCard().then(if (monochrome) Modifier.background(ink.onSurface) else Modifier)
            .then(if (selected && !monochrome) Modifier.border(2.dp, ink.accent, shape) else Modifier)
            .then(if (compact) Modifier.selectable(selected, role = Role.RadioButton, onClick = onClick)
                else Modifier.clickable(role = Role.Button, onClick = onClick))
            .testTag("taskTile${tile.name}").padding(horizontal = if (compact) 12.dp else 16.dp, vertical = if (compact) 10.dp else 14.dp),
        verticalArrangement = Arrangement.spacedBy(if (compact) 6.dp else 10.dp),
    ) {
        IconAndCount(Modifier.fillMaxWidth()) {
            Box(Modifier.size(if (compact) 28.dp else 32.dp).background(fill, CircleShape).testTag("taskTileIcon${tile.name}"),
                contentAlignment = Alignment.Center) {
                val glyph = if (tile == TaskSummary.Done) Modifier.size(18.dp).border(1.5.dp, tint, CircleShape)
                    .padding(2.dp) else Modifier.size(20.dp)
                Icon(painterResource(tile.icon), null, glyph, tint = tint)
            }
            Text(number.format(count), Modifier.testTag("taskTileCount${tile.name}"), color = color, maxLines = 1, softWrap = false,
                fontSize = if (compact) 22.sp else 28.sp, lineHeight = if (compact) 28.sp else 32.sp, fontWeight = FontWeight.SemiBold)
        }
        Text(stringResource(tile.label), color = if (selected) color else ink.onSurfaceMuted,
            fontSize = if (compact) 13.sp else 15.sp, lineHeight = if (compact) 18.sp else 20.sp, fontWeight = FontWeight.Medium)
    }
}

/**
 * The icon at the start and the count at the end of one line; when both do not fit (a narrow tile,
 * large text), the count moves under the icon instead of drawing over it.
 */
@Composable
private fun IconAndCount(modifier: Modifier, content: @Composable () -> Unit) {
    Layout(content, modifier, IconAndCountPolicy)
}

/**
 * Side by side when both fit the width, else the count under the icon. The tiles' rows ask for their height
 * through intrinsics (`IntrinsicSize.Min`), so those follow the same rule: without them every tile was measured
 * stacked and grew by a line.
 */
private object IconAndCountPolicy : MeasurePolicy {
    private fun IntrinsicMeasureScope.fits(measurables: List<IntrinsicMeasurable>, width: Int): Boolean {
        if (width == Constraints.Infinity) return true
        val gap = 6.dp.roundToPx()
        return measurables[0].maxIntrinsicWidth(Constraints.Infinity) + gap + measurables[1].maxIntrinsicWidth(Constraints.Infinity) <= width
    }

    override fun MeasureScope.measure(measurables: List<Measurable>, constraints: Constraints): MeasureResult {
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val icon = measurables[0].measure(loose)
        val count = measurables[1].measure(loose.copy(maxWidth = Constraints.Infinity))
        val gap = 6.dp.roundToPx()
        val width = constraints.maxWidth.takeIf { it != Constraints.Infinity } ?: (icon.width + gap + count.width)
        return if (icon.width + gap + count.width <= width) {
            val height = maxOf(icon.height, count.height)
            layout(width, height) {
                icon.placeRelative(0, (height - icon.height) / 2)
                count.placeRelative(width - count.width, (height - count.height) / 2)
            }
        } else {
            layout(width, icon.height + count.height) {
                icon.placeRelative(0, 0)
                count.placeRelative(0, icon.height)
            }
        }
    }

    override fun IntrinsicMeasureScope.minIntrinsicHeight(measurables: List<IntrinsicMeasurable>, width: Int): Int {
        val icon = measurables[0].minIntrinsicHeight(Constraints.Infinity)
        val count = measurables[1].minIntrinsicHeight(Constraints.Infinity)
        return if (fits(measurables, width)) maxOf(icon, count) else icon + count
    }

    override fun IntrinsicMeasureScope.maxIntrinsicHeight(measurables: List<IntrinsicMeasurable>, width: Int): Int =
        minIntrinsicHeight(measurables, width)

    override fun IntrinsicMeasureScope.minIntrinsicWidth(measurables: List<IntrinsicMeasurable>, height: Int): Int =
        maxOf(measurables[0].minIntrinsicWidth(height), measurables[1].minIntrinsicWidth(height))

    override fun IntrinsicMeasureScope.maxIntrinsicWidth(measurables: List<IntrinsicMeasurable>, height: Int): Int =
        measurables[0].maxIntrinsicWidth(height) + 6.dp.roundToPx() + measurables[1].maxIntrinsicWidth(height)
}

internal fun visibleTask(id: String?, shown: List<TaskItem>?): TaskItem? =
    if (id == null) null else shown?.singleOrNull { it.id == id }

internal fun taskCounts(tasks: List<TaskItem>, today: LocalDate) =
    TaskSummary.entries.associateWith { tile -> tasks.count { tile.includes(it, today) } }
