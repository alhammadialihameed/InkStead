// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalDensity
import org.inkstead.app.design.LocalEink
import org.inkstead.inkdesign.lumenCard
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.time.LocalDate
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.tasks.TaskGroups

internal enum class TaskSummary(val label: Int, val icon: Int) {
    Today(R.string.kb_today, R.drawable.ic_today),
    Upcoming(R.string.lumen_tasks_upcoming, R.drawable.ic_kb_calendar),
    Flagged(R.string.lumen_tasks_flagged, R.drawable.ic_kb_flag),
    All(R.string.lumen_tasks_all, R.drawable.ic_kb_inbox),
    Done(R.string.kb_done_tasks, R.drawable.ic_check);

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
    if (phone) {
        Column(
            Modifier.fillMaxWidth().selectableGroup().padding(top = 12.dp).testTag("taskTileGrid"),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            for (pair in TaskSummary.entries.chunked(2)) {
                Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    for (tile in pair) {
                        SmartTile(tile, tasks.count { tile.includes(it, today) }, active == tile,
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
                SmartTile(tile, tasks.count { tile.includes(it, today) }, active == tile,
                    cell.fillMaxHeight(), compact = true) { select(tile) }
            }
        }
    }
}

@Composable
private fun SmartTile(tile: TaskSummary, count: Int, selected: Boolean, modifier: Modifier,
    compact: Boolean = false, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(org.inkstead.inkdesign.LumenSurfaces.cardRadius)
    val monochrome = selected && LocalEink.current
    val color = if (monochrome) ink.surface else ink.onSurface
    val (fill, tint) = when (tile) {
        TaskSummary.Today -> ink.accent to ink.onAccent
        TaskSummary.Upcoming -> ink.warningContainer to ink.warning
        TaskSummary.Flagged -> ink.danger to ink.onDanger
        TaskSummary.All -> ink.onSurfaceMuted to ink.surfaceRaised
        TaskSummary.Done -> ink.surfaceSunken to ink.onSurfaceMuted
    }
    Column(
        modifier.lumenCard().then(if (monochrome) Modifier.background(ink.onSurface) else Modifier)
            .then(if (selected) Modifier.border(2.dp, ink.accent, shape) else Modifier)
            .selectable(selected, role = Role.RadioButton, onClick = onClick)
            .testTag("taskTile${tile.name}").padding(horizontal = if (compact) 12.dp else 16.dp, vertical = if (compact) 10.dp else 14.dp),
        verticalArrangement = Arrangement.spacedBy(if (compact) 6.dp else 10.dp),
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(if (compact) 28.dp else 32.dp).background(fill, CircleShape), contentAlignment = Alignment.Center) {
                Icon(painterResource(tile.icon), null, Modifier.size(20.dp), tint = tint)
            }
            Text(count.toString(), Modifier.weight(1f), color = color, textAlign = TextAlign.End,
                fontSize = if (compact) 22.sp else 28.sp, lineHeight = if (compact) 26.sp else 32.sp, fontWeight = FontWeight.SemiBold)
        }
        Text(stringResource(tile.label), color = if (selected) color else ink.onSurfaceMuted,
            fontSize = if (compact) 13.sp else 15.sp, lineHeight = 20.sp, fontWeight = FontWeight.Medium)
    }
}

internal fun visibleTask(id: String?, shown: List<TaskItem>?): TaskItem? =
    if (id == null) null else shown?.singleOrNull { it.id == id }
