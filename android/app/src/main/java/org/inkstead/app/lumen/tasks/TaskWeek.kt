// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.dp
import java.text.NumberFormat
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.format.TextStyle
import java.time.temporal.TemporalAdjusters
import java.time.temporal.WeekFields
import java.util.Locale
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.tasks.TaskGroups
import org.inkstead.inkdesign.InkSectionHeader

internal sealed interface TaskShortcut : java.io.Serializable {
    data class Day(val date: LocalDate) : TaskShortcut
    data object Reminders : TaskShortcut

    fun includes(task: TaskItem): Boolean = !task.done && when (this) {
        is Day -> TaskGroups.dateOf(task) == date
        Reminders -> !task.reminder.isNullOrBlank()
    }
}

internal fun taskWeek(today: LocalDate, locale: Locale, tasks: List<TaskItem>): Map<LocalDate, Int> {
    val first = today.with(TemporalAdjusters.previousOrSame(WeekFields.of(locale).firstDayOfWeek))
    val counts = tasks.asSequence().filterNot { it.done }.mapNotNull(TaskGroups::dateOf)
        .groupingBy { it }.eachCount()
    return (0L..6L).associate { offset ->
        val day = first.plusDays(offset)
        day to (counts[day] ?: 0)
    }
}

@Composable
internal fun TaskWeek(today: LocalDate, tasks: List<TaskItem>, active: TaskShortcut?, select: (TaskShortcut) -> Unit) {
    val locale = LocalConfiguration.current.locales[0]
    val numbers = NumberFormat.getIntegerInstance(locale)
    val fullDate = DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(locale)
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(InkTokens.Radius.m)
    val week = taskWeek(today, locale, tasks)
    InkSectionHeader(stringResource(R.string.lumen_tasks_week))
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        // Keep the entire week visible, including when large text needs a second row.
        val minimum = maxOf(InkTokens.Size.hitTarget, 36.dp * LocalDensity.current.fontScale)
        val columns = if (maxWidth >= minimum * 7) 7 else (maxWidth / minimum).toInt().coerceIn(1, 4)
        Column(Modifier.testTag("taskWeek"), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            week.entries.chunked(columns).forEach { days ->
                Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
                    days.forEach { (date, count) ->
                        val day = TaskShortcut.Day(date)
                        val chosen = active == day
                        val color = if (chosen) ink.onAccent else ink.onSurface
                        val label = if (date == today) stringResource(R.string.kb_today) + ", " + date.format(fullDate)
                            else date.format(fullDate)
                        val description = stringResource(R.string.lumen_tasks_day, label, numbers.format(count))
                        Column(
                            Modifier.weight(1f).fillMaxHeight().clip(shape)
                                .background(if (chosen) ink.accent else ink.surfaceRaised)
                                .then(if (date == today) Modifier.border(2.dp, ink.accent, shape) else Modifier)
                                .clickable(role = Role.Button) { select(day) }
                                .testTag("taskDay$date")
                                .clearAndSetSemantics {
                                    contentDescription = description
                                    selected = chosen
                                }.padding(vertical = 8.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Text(date.dayOfWeek.getDisplayName(if (columns == 7) TextStyle.NARROW else TextStyle.SHORT, locale), color = color, style = MaterialTheme.typography.labelMedium)
                            Text(numbers.format(date.dayOfMonth), color = color, style = MaterialTheme.typography.titleMedium)
                            Text(numbers.format(count), color = if (chosen) color else ink.accent, style = MaterialTheme.typography.labelLarge)
                        }
                    }
                }
            }
        }
    }
}
