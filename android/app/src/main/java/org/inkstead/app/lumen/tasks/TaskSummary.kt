// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.tasks.TaskGroups
import java.time.LocalDate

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
internal fun TaskTiles(tasks: List<TaskItem>, today: LocalDate, active: TaskSummary?, select: (TaskSummary) -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(InkTokens.Radius.m)
    Row(
        Modifier.horizontalScroll(rememberScrollState()).selectableGroup().padding(top = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        TaskSummary.entries.forEach { tile ->
            val selected = active == tile
            val color = if (selected) ink.onAccentContainer else ink.onSurface
            Column(
                Modifier.widthIn(min = 104.dp).clip(shape)
                    .background(if (selected) ink.accentContainer else ink.surfaceRaised)
                    .then(if (selected) Modifier.border(1.dp, ink.accent, shape) else Modifier)
                    .selectable(selected, role = Role.RadioButton) { select(tile) }
                    .testTag("taskTile${tile.name}").padding(12.dp),
            ) {
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(painterResource(tile.icon), null, tint = color)
                    Text(tasks.count { tile.includes(it, today) }.toString(), color = color, style = MaterialTheme.typography.titleLarge)
                }
                Text(stringResource(tile.label), color = color, style = MaterialTheme.typography.labelLarge)
            }
        }
    }
}

internal fun visibleTask(id: String?, shown: List<TaskItem>?): TaskItem? =
    if (id == null) null else shown?.singleOrNull { it.id == id }
