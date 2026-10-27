// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.knowledge.KbChip
import org.inkstead.app.knowledge.KbIconButton
import org.inkstead.app.knowledge.Recurrence
import org.inkstead.app.knowledge.TaskFields
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalTime
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.format.TextStyle
import java.time.temporal.WeekFields
import java.util.Locale

/**
 * The date and reminder picker (flow 9): due date on a month grid with quick choices, a
 * reminder time in 15-minute steps, repeat and priority. [onDone] gets the new fields.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TaskFieldsSheet(
    taskText: String,
    initial: TaskFields,
    defaultReminderTime: String,
    onDismiss: () -> Unit,
    onDone: (TaskFields) -> Unit,
) {
    val ink = LocalInkColors.current
    val locale = LocalConfiguration.current.locales[0] ?: Locale.getDefault()
    val firstDay = WeekFields.of(locale).firstDayOfWeek
    val today = LocalDate.now()
    var due by remember { mutableStateOf(initial.due?.let { runCatching { LocalDate.parse(it) }.getOrNull() }) }
    val startReminder = TaskDates.splitReminder(initial.reminder, defaultReminderTime)
    var remind by remember { mutableStateOf(startReminder != null) }
    var time by remember { mutableStateOf(startReminder?.second ?: TaskDates.parseTime(defaultReminderTime) ?: LocalTime.of(9, 0)) }
    var repeat by remember { mutableStateOf(initial.recurrence) }
    var priority by remember { mutableStateOf(initial.priority) }
    var month by remember { mutableStateOf(YearMonth.from(due ?: today)) }

    fun result(): TaskFields {
        val reminderDate = due ?: startReminder?.first ?: today
        return initial.copy(
            due = due?.toString(),
            reminder = if (remind) TaskDates.reminder(reminderDate, time) else null,
            recurrence = repeat,
            priority = priority,
        )
    }

    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = ink.surfaceRaised) {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Spacing.s4)
                .navigationBarsPadding()
                .testTag("taskPicker"),
        ) {
            Text(
                taskText.ifBlank { stringResource(R.string.kb_task) },
                style = MaterialTheme.typography.titleMedium.copy(fontFamily = ReadingFont),
                color = ink.onSurface,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            // Quick choices.
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                KbChip(stringResource(R.string.kb_today), selected = due == today, tag = "pickToday") { due = today; month = YearMonth.from(today) }
                KbChip(stringResource(R.string.kb_tomorrow), selected = due == today.plusDays(1), tag = "pickTomorrow") {
                    due = today.plusDays(1); month = YearMonth.from(due!!)
                }
                val nextWeek = TaskDates.nextWeek(today, firstDay)
                KbChip(stringResource(R.string.kb_next_week), selected = due == nextWeek, tag = "pickNextWeek") { due = nextWeek; month = YearMonth.from(nextWeek) }
                KbChip(stringResource(R.string.kb_no_date), selected = due == null, tag = "pickNoDate") { due = null }
            }
            // The month.
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    month.atDay(1).format(DateTimeFormatter.ofPattern("LLLL yyyy", locale)),
                    style = MaterialTheme.typography.titleSmall,
                    color = ink.onSurface,
                    modifier = Modifier.weight(1f),
                )
                KbIconButton(R.drawable.ic_chevron_left, stringResource(R.string.kb_previous_month)) { month = month.minusMonths(1) }
                KbIconButton(R.drawable.ic_chevron_right, stringResource(R.string.kb_next_month)) { month = month.plusMonths(1) }
            }
            MonthGrid(month, firstDay, locale, selected = due, today = today, marked = emptySet(), onPick = { due = if (due == it) null else it })
            HorizontalDivider(color = ink.outline)
            // Reminder.
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Text(stringResource(R.string.kb_remind_me), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
                Switch(checked = remind, onCheckedChange = { remind = it }, modifier = Modifier.testTag("remindSwitch"))
            }
            if (remind) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    StepButton("−", stringResource(R.string.kb_earlier)) { time = TaskDates.step(time, -15) }
                    Text(
                        time.format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(locale)),
                        style = MaterialTheme.typography.titleLarge,
                        color = ink.onSurface,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.widthIn(min = 96.dp).testTag("reminderTime"),
                    )
                    StepButton("+", stringResource(R.string.kb_later_time)) { time = TaskDates.step(time, 15) }
                    Text(stringResource(R.string.kb_steps_15), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                }
            }
            HorizontalDivider(color = ink.outline)
            Text(stringResource(R.string.kb_repeat), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                listOf(
                    null to R.string.kb_none,
                    Recurrence.DAILY to R.string.kb_daily,
                    Recurrence.WEEKLY to R.string.kb_weekly,
                    Recurrence.MONTHLY to R.string.kb_monthly,
                    Recurrence.YEARLY to R.string.kb_yearly,
                ).forEach { (value, label) ->
                    KbChip(stringResource(label), selected = repeat == value, icon = if (value != null) R.drawable.ic_kb_repeat else null) { repeat = value }
                }
                val custom = repeat
                if (custom != null && custom !in listOf(Recurrence.DAILY, Recurrence.WEEKLY, Recurrence.MONTHLY, Recurrence.YEARLY)) {
                    KbChip(custom, selected = true) {}
                }
            }
            Text(stringResource(R.string.kb_priority), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                priorityLabels().forEachIndexed { i, label ->
                    KbChip(stringResource(label), selected = priority == i, icon = if (i > 0) R.drawable.ic_kb_flag else null, tag = "priority$i") { priority = i }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.fillMaxWidth().padding(bottom = Spacing.s4)) {
                TextButton(onClick = { onDone(TaskFields(priority = 0)) }, modifier = Modifier.testTag("pickerClear")) { Text(stringResource(R.string.kb_clear)) }
                Box(Modifier.weight(1f))
                TextButton(onClick = { onDone(result()) }, modifier = Modifier.testTag("pickerDone")) { Text(stringResource(R.string.done)) }
            }
        }
    }
}

/** Labels for priority 0 (none) to 5 (lowest). */
fun priorityLabels(): List<Int> = listOf(
    R.string.kb_none, R.string.kb_priority_highest, R.string.kb_priority_high, R.string.kb_priority_medium, R.string.kb_priority_low, R.string.kb_priority_lowest,
)

@Composable
private fun StepButton(symbol: String, label: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .heightIn(min = 44.dp)
            .widthIn(min = 44.dp)
            .border(1.dp, ink.outline, CircleShape)
            .clickable(role = Role.Button, onClickLabel = label, onClick = onClick)
            .semantics { contentDescription = label },
    ) {
        Text(symbol, style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
    }
}

/**
 * A month as a grid of days, weeks starting on [firstDay]. [marked] days get a dot (daily notes
 * that exist); [selected] is filled; today is outlined.
 */
@Composable
fun MonthGrid(
    month: YearMonth,
    firstDay: DayOfWeek,
    locale: Locale,
    selected: LocalDate?,
    today: LocalDate,
    marked: Set<LocalDate>,
    onPick: (LocalDate) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val days = (0 until 7).map { firstDay.plus(it.toLong()) }
    val long = DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(locale)
    Column(modifier.fillMaxWidth().testTag("monthGrid")) {
        Row(Modifier.fillMaxWidth()) {
            days.forEach { d ->
                Text(
                    d.getDisplayName(TextStyle.NARROW, locale),
                    style = MaterialTheme.typography.labelSmall,
                    color = ink.onSurfaceMuted,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.weight(1f),
                )
            }
        }
        TaskDates.monthGrid(month, firstDay).forEach { week ->
            Row(Modifier.fillMaxWidth()) {
                week.forEach { date ->
                    Box(contentAlignment = Alignment.Center, modifier = Modifier.weight(1f).aspectRatio(1.2f)) {
                        if (date != null) {
                            val isSelected = date == selected
                            Box(
                                contentAlignment = Alignment.Center,
                                modifier = Modifier
                                    .widthIn(min = 40.dp)
                                    .heightIn(min = 40.dp)
                                    .background(if (isSelected) ink.accent else ink.surfaceRaised, CircleShape)
                                    .then(if (date == today && !isSelected) Modifier.border(1.dp, ink.accent, CircleShape) else Modifier)
                                    .clickable(role = Role.Button) { onPick(date) }
                                    .semantics { contentDescription = date.format(long) },
                            ) {
                                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                    Text(
                                        date.dayOfMonth.toString(),
                                        style = MaterialTheme.typography.bodyMedium,
                                        color = if (isSelected) ink.onAccent else ink.onSurface,
                                    )
                                    if (date in marked) {
                                        Box(Modifier.widthIn(min = 4.dp, max = 4.dp).heightIn(min = 4.dp, max = 4.dp).background(if (isSelected) ink.onAccent else ink.accent, CircleShape))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
