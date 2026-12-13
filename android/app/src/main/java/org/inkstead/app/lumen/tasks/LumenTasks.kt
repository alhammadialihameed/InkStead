// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.knowledge.isolate
import org.inkstead.app.lumen.library.LumenLargeTitle
import org.inkstead.app.lumen.library.lumenSegment
import org.inkstead.app.lumen.today.TodayLumenModel
import org.inkstead.app.tasks.TaskDates
import org.inkstead.app.tasks.TaskDisplay
import org.inkstead.app.tasks.TaskGroups
import org.inkstead.app.tasks.priorityColorOf
import org.inkstead.app.tasks.priorityName
import org.inkstead.app.tasks.repeatLabel
import org.inkstead.inkdesign.InkEmptyState
import org.inkstead.inkdesign.InkListMenu
import org.inkstead.inkdesign.InkMenuItem
import org.inkstead.inkdesign.LumenCard
import org.inkstead.inkdesign.TaskRowTokens
import org.inkstead.inkdesign.lumen.tasks.TaskAddButton
import org.inkstead.inkdesign.lumen.tasks.TaskColors

@Composable
internal fun LumenTasksHead(subtitle: String?, actions: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    val heading: @Composable () -> Unit = {
        if (subtitle != null) {
            // The board's eyebrow (`m-over`): upper case, 12/16 with 0.8 letter spacing; Arabic keeps its case.
            val locale = androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
            Text(subtitle.uppercase(locale), Modifier.testTag("tasksSubtitle"), color = ink.onSurfaceMuted,
                style = org.inkstead.app.lumen.shell.lumenOverline())
        }
        LumenLargeTitle(stringResource(R.string.tasks), null)
    }
    val buttons: @Composable () -> Unit = {
        FlowRow(
            Modifier.fillMaxWidth().heightIn(min = 64.dp), horizontalArrangement = Arrangement.End,
            itemVerticalAlignment = Alignment.CenterVertically,
        ) { actions() }
    }
    BoxWithConstraints(Modifier.fillMaxWidth().testTag("lumenTasks")) {
        if (maxWidth >= 460.dp * LocalDensity.current.fontScale) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) { heading() }
                Column(Modifier.weight(1f)) { buttons() }
            }
        } else {
            Column {
                buttons()
                heading()
            }
        }
    }
}

@Composable
internal fun LumenQuickAdd(destination: String, date: LocalDate, onAdd: (QuickTask, (Boolean) -> Unit) -> Unit) {
    var draft by rememberSaveable { mutableStateOf("") }
    val focus = LocalFocusManager.current
    val task = rememberTask(draft, date)
    var saving by remember { mutableStateOf(false) }
    val ready = task != null && !task.conflict && !saving
    fun submit() {
        if (saving || !ready || task == null) return
        saving = true
        onAdd(task) { saved ->
            saving = false
            if (saved) {
                draft = ""
                focus.clearFocus()
            }
        }
    }
    val ink = LocalInkColors.current
    val label = stringResource(R.string.lumen_tasks_quick)
    val shape = androidx.compose.foundation.shape.RoundedCornerShape(28.dp)
    Column(Modifier.padding(top = 10.dp)) {
        Row(
            Modifier.fillMaxWidth().background(ink.surfaceRaised, shape)
                .then(if (LocalEink.current) Modifier.border(1.dp, ink.outlineStrong, shape) else Modifier)
                .padding(start = 16.dp, end = 6.dp, top = 4.dp, bottom = 4.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(painterResource(R.drawable.ic_plus), null, Modifier.size(22.dp), tint = ink.accent)
            BasicTextField(
                value = draft, onValueChange = { draft = it }, singleLine = true, enabled = !saving,
                modifier = Modifier.weight(1f).heightIn(min = 48.dp).testTag("quickTaskText")
                    .semantics { contentDescription = label },
                textStyle = MaterialTheme.typography.bodyLarge.copy(color = ink.onSurface),
                cursorBrush = SolidColor(ink.accent),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { submit() }),
                decorationBox = { input ->
                    Box(contentAlignment = Alignment.CenterStart) {
                        if (draft.isEmpty()) Text(label, color = ink.onSurfaceMuted, style = MaterialTheme.typography.bodyMedium)
                        input()
                    }
                },
            )
            TaskAddButton(stringResource(R.string.lumen_tasks_add), ready, ::submit, Modifier.testTag("quickTaskAdd"))
        }
        if (draft.isNotBlank()) Box(Modifier.padding(start = 16.dp, top = 6.dp)) {
            TaskPreview(task, destination)
        }
    }
}

/** Leave the width of a phone to the filter chips. The selected order is read on the button too. */
@Composable
internal fun LumenTaskSort(byPriority: Boolean, onSort: () -> Unit) {
    var open by remember { mutableStateOf(false) }
    val current = stringResource(if (byPriority) R.string.kb_sorted_by_priority else R.string.kb_sorted_by_date)
    Box(Modifier.semantics(mergeDescendants = true) { stateDescription = current }) {
        org.inkstead.inkdesign.InkFilterChip(
            stringResource(if (byPriority) R.string.lumen_tasks_sort_priority else R.string.lumen_tasks_sort_date),
            false, { open = true }, modifier = Modifier.testTag("taskSort"), soft = true,
        )
        InkListMenu(
            expanded = open,
            onDismiss = { open = false },
            items = listOf(
                InkMenuItem.Tick(stringResource(R.string.kb_sort_by_date), !byPriority, "taskSortDate") {
                    open = false
                    if (byPriority) onSort()
                },
                InkMenuItem.Tick(stringResource(R.string.kb_sort_by_priority), byPriority, "taskSortPriority") {
                    open = false
                    if (!byPriority) onSort()
                },
            ),
        )
    }
}

@Composable
internal fun LumenTasksEmpty(filtered: Boolean, onClear: () -> Unit) {
    LumenCard(Modifier.fillMaxWidth().testTag("lumenTasksEmpty")) {
        InkEmptyState(
            title = stringResource(if (filtered) R.string.kb_no_open_match else R.string.kb_nothing_left),
            text = stringResource(if (filtered) R.string.kb_try_other_filter else R.string.kb_checkboxes_show_here),
            primaryLabel = if (filtered) stringResource(R.string.kb_clear_filters) else null,
            onPrimary = onClear,
        )
    }
}

/** Keep individual lazy items even when a group has thousands of tasks or handwritten previews. */
@Composable
internal fun LumenTaskGroupRow(lumen: Boolean, index: Int, count: Int, content: @Composable () -> Unit) {
    if (!lumen) return content()
    Column(Modifier.fillMaxWidth().lumenSegment(index, count)) {
        if (index > 0) HorizontalDivider(color = TaskRowTokens.divider(LocalInkColors.current))
        content()
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun LumenTaskRow(
    task: TaskItem,
    today: LocalDate,
    notificationsOn: Boolean,
    onToggle: () -> Unit,
    onOpen: () -> Unit,
    onDate: ((IntRect?) -> Unit)?,
    summary: @Composable (Modifier) -> Unit,
    highlighted: Boolean,
) {
    val ink = LocalInkColors.current
    val label = TaskDisplay.text(task).ifEmpty { stringResource(R.string.cv_insert_checkbox) }
    val state = stringResource(if (task.done) R.string.kb_task_done else R.string.kb_task_open)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 64.dp)
            .then(if (highlighted) Modifier.background(TaskColors.current().tonal)
                .semantics { selected = true } else Modifier)
            .combinedClickable(role = Role.Button, onClick = onOpen, onLongClick = onDate?.let { edit -> { edit(null) } })
            .padding(start = 6.dp, end = Spacing.s4, top = 8.dp, bottom = 8.dp)
            .testTag("task-${task.id}"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Box(
            Modifier.size(InkTokens.Size.hitTarget).clip(CircleShape)
                .toggleable(task.done, role = Role.Checkbox) { onToggle() }
                .semantics {
                    contentDescription = label
                    stateDescription = state
                },
            contentAlignment = Alignment.Center,
        ) {
            val ring = Modifier.size(28.dp)
            if (task.done) {
                Box(ring.background(TaskRowTokens.boxOn(ink), CircleShape), contentAlignment = Alignment.Center) {
                    Icon(painterResource(R.drawable.ic_check), null, Modifier.size(18.dp), tint = TaskRowTokens.check(ink))
                }
            } else {
                Box(ring.border(2.dp, TaskRowTokens.boxEdge(ink), CircleShape))
            }
        }
        if (org.inkstead.app.ui.currentWidthClass().isCompact && task.source != "notebook" &&
            task.stepsTotal == 0 && task.recurrence == null && TaskDisplay.extras(task).isEmpty()) {
            CompactTaskBody(task, label, today, notificationsOn, onDate, Modifier.weight(1f))
        } else {
            // Use the actual pane width, since the inspector and the tablet rail can narrow the list.
            BoxWithConstraints(Modifier.weight(1f)) {
                if (maxWidth >= 480.dp * LocalDensity.current.fontScale) {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                        summary(Modifier.weight(1f))
                        Box(Modifier.weight(1f, fill = false)) { TaskChips(task, today, notificationsOn, onDate) }
                    }
                } else {
                    Column {
                        summary(Modifier.fillMaxWidth())
                        TaskChips(task, today, notificationsOn, onDate)
                    }
                }
            }
        }
        priorityColorOf(task.priority)?.let { color ->
            Icon(painterResource(R.drawable.ic_kb_flag), priorityName(task.priority), Modifier.size(18.dp), tint = color)
        }
    }
}

@Composable
private fun CompactTaskBody(
    task: TaskItem, title: String, today: LocalDate, notificationsOn: Boolean,
    onDate: ((IntRect?) -> Unit)?, modifier: Modifier,
) {
    val ink = LocalInkColors.current
    val date = TaskGroups.dateOf(task)
    val overdue = !task.done && date != null && date < today
    val due = date?.let { TaskDisplay.due(LocalResources.current, it, today) } ?: stringResource(R.string.kb_add_date)
    val reminder = task.reminder?.let { reminderText(TaskDates.reminderLabel(it, date, TaskDisplay::weekday) ?: it) }
    val color = if (overdue) ink.danger else ink.onSurfaceMuted
    Column(modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(title, style = MaterialTheme.typography.bodyLarge, color = if (task.done) ink.onSurfaceMuted else ink.onSurface,
            textDecoration = if (task.done) TextDecoration.LineThrough else null)
        val edit = if (onDate == null) Modifier else Modifier.clickable(role = Role.Button,
            onClickLabel = stringResource(R.string.kb_change_date)) { onDate(null) }
        Row(
            // The date opens its picker: a 48 dp target, as every control (the board draws only the words).
            Modifier.then(edit).then(if (onDate == null) Modifier.padding(vertical = 2.dp) else Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp))
                .testTag("editTask"),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(painterResource(if (reminder == null) R.drawable.ic_kb_calendar
                else if (notificationsOn) R.drawable.ic_kb_bell else R.drawable.ic_kb_bell_off),
                if (reminder != null && !notificationsOn) stringResource(R.string.lumen_tasks_muted, reminder) else null,
                Modifier.size(16.dp), tint = color)
            val dateLabel = if (overdue) stringResource(R.string.lumen_tasks_overdue, due) else due
            Text(listOfNotNull(dateLabel, reminder, isolate(TaskDisplay.fileName(task.path))).joinToString(" · "),
                style = MaterialTheme.typography.bodySmall, color = color)
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TaskChips(task: TaskItem, today: LocalDate, notificationsOn: Boolean, onDate: ((IntRect?) -> Unit)?) {
    val ink = LocalInkColors.current
    val date = TaskGroups.dateOf(task)
    val overdue = !task.done && date != null && date < today
    val due = date?.let { TaskDisplay.due(LocalResources.current, it, today) } ?: stringResource(R.string.kb_add_date)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        Chip(
            if (overdue) R.drawable.ic_alert else R.drawable.ic_kb_calendar,
            if (overdue) stringResource(R.string.lumen_tasks_overdue, due) else due,
            when {
                overdue -> ink.dangerContainer
                date == today -> ink.accentContainer
                else -> ink.surfaceSunken
            },
            when {
                overdue -> TaskRowTokens.overdue(ink)
                date == today -> ink.onAccentContainer
                else -> ink.onSurface
            },
            onDate, Modifier.testTag("editTask"),
        )
        if (task.source == "markdown" && task.stepsTotal > 0) {
            Chip(R.drawable.ic_kb_checklist, stringResource(R.string.task_steps_count, task.stepsDone, task.stepsTotal),
                ink.surfaceSunken, ink.onSurface, null, Modifier.testTag("taskStepCount"))
        }
        task.reminder?.let { reminder ->
            val time = reminderText(TaskDates.reminderLabel(reminder, date, TaskDisplay::weekday) ?: reminder)
            val spoken = stringResource(if (notificationsOn) R.string.lumen_tasks_reminder else R.string.lumen_tasks_muted, time)
            Chip(
                if (notificationsOn) R.drawable.ic_kb_bell else R.drawable.ic_kb_bell_off, time,
                if (notificationsOn) ink.accentContainer else ink.surfaceSunken,
                if (notificationsOn) ink.onAccentContainer else ink.onSurfaceMuted,
                onDate, Modifier.semantics { contentDescription = spoken },
            )
        }
        task.recurrence?.let {
            Chip(R.drawable.ic_kb_repeat, repeatLabel(task.source, it), ink.surfaceSunken, ink.onSurface, onDate)
        }
    }
}

@Composable
private fun Chip(icon: Int, label: String, fill: Color, color: Color, onDate: ((IntRect?) -> Unit)?, modifier: Modifier = Modifier) {
    var bounds by remember { mutableStateOf<IntRect?>(null) }
    Box(
        modifier.sizeIn(minWidth = InkTokens.Size.hitTarget, minHeight = InkTokens.Size.hitTarget)
            .onGloballyPositioned {
                val b = it.boundsInWindow()
                bounds = IntRect(b.left.toInt(), b.top.toInt(), b.right.toInt(), b.bottom.toInt())
            }
            .then(if (onDate == null) Modifier else Modifier.clickable(role = Role.Button, onClickLabel = stringResource(R.string.kb_change_date)) { onDate(bounds) }),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            Modifier.background(fill, CircleShape).padding(horizontal = Spacing.s3, vertical = Spacing.s1),
            horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(painterResource(icon), null, Modifier.size(16.dp), tint = color)
            Text(label, color = color, style = MaterialTheme.typography.labelLarge)
        }
    }
}

private val clockOrRange = Regex("""\p{Nd}{1,2}:\p{Nd}{2}(?:[–-]\p{Nd}{1,2}:\p{Nd}{2})?""")

internal fun reminderText(label: String): String = clockOrRange.replace(label) { TodayLumenModel.ltr(it.value) }


internal fun taskSource(fileAndLocation: String, folder: String): String =
    if (folder.isEmpty()) fileAndLocation else fileAndLocation + " · " + isolate(folder)

/** "9 open, from 6 notes and files", with the sources counted in the language's plural forms. */
@Composable
internal fun openFromSources(open: Int, sources: Int): String =
    androidx.compose.ui.res.pluralStringResource(R.plurals.lumen_tasks_open_from_sources, sources, open, sources)
