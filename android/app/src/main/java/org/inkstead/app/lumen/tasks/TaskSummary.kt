// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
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
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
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
        val fits = maxWidth >= width * 5 + 40.dp
        Row(
            (if (fits) Modifier.fillMaxWidth() else Modifier.horizontalScroll(rememberScrollState()))
                .height(IntrinsicSize.Min).selectableGroup(),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            TaskSummary.entries.forEach { tile ->
                val cell = if (fits) Modifier.weight(1f) else Modifier.widthIn(min = width)
                SmartTile(tile, counts.getValue(tile), active == tile,
                    cell.fillMaxHeight(), compact = true) { select(tile) }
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
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(if (compact) 28.dp else 32.dp).background(fill, CircleShape), contentAlignment = Alignment.Center) {
                val glyph = if (tile == TaskSummary.Done) Modifier.size(18.dp).border(1.5.dp, tint, CircleShape)
                    .padding(2.dp) else Modifier.size(20.dp)
                Icon(painterResource(tile.icon), null, glyph, tint = tint)
            }
            Text(number.format(count), Modifier.weight(1f), color = color, textAlign = TextAlign.End,
                fontSize = if (compact) 22.sp else 28.sp, lineHeight = if (compact) 28.sp else 32.sp, fontWeight = FontWeight.SemiBold)
        }
        Text(stringResource(tile.label), color = if (selected) color else ink.onSurfaceMuted,
            fontSize = if (compact) 13.sp else 15.sp, lineHeight = if (compact) 18.sp else 20.sp, fontWeight = FontWeight.Medium)
    }
}

internal fun visibleTask(id: String?, shown: List<TaskItem>?): TaskItem? =
    if (id == null) null else shown?.singleOrNull { it.id == id }

internal fun taskCounts(tasks: List<TaskItem>, today: LocalDate) =
    TaskSummary.entries.associateWith { tile -> tasks.count { tile.includes(it, today) } }
