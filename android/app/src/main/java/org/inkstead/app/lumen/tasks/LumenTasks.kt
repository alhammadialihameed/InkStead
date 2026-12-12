// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.text.BasicTextField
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
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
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
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.KbIconButton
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
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkEmptyState
import org.inkstead.inkdesign.InkListMenu
import org.inkstead.inkdesign.InkMenuItem
import org.inkstead.app.design.LocalEink
import org.inkstead.inkdesign.LumenCard
import org.inkstead.inkdesign.TaskRowTokens
import org.inkstead.inkdesign.InkButtonStyle
import java.time.LocalDate

@Composable
internal fun LumenTasksHead(subtitle: String, actions: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    val heading: @Composable () -> Unit = {
        Text(subtitle, Modifier.testTag("tasksSubtitle"), color = ink.onSurfaceMuted,
            style = MaterialTheme.typography.labelMedium)
        LumenLargeTitle(stringResource(R.string.tasks), null)
    }
    val buttons: @Composable () -> Unit = {
        FlowRow(
            Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End,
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
internal fun LumenQuickAdd(onAdd: (QuickTask, (Boolean) -> Unit) -> Unit) {
    var draft by rememberSaveable { mutableStateOf("") }
    val focus = LocalFocusManager.current
    val task = rememberTask(draft, LocalDate.now())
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
    Column(Modifier.padding(vertical = 12.dp)) {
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
            InkButton(stringResource(R.string.lumen_tasks_add), ::submit, enabled = ready,
                style = InkButtonStyle.Secondary, modifier = Modifier.testTag("quickTaskAdd"))
        }
        if (draft.isNotBlank()) TaskPreview(task)
    }
}

/** Leave the width of a phone to the filter chips. The selected order is read on the button too. */
@Composable
internal fun LumenTaskSort(byPriority: Boolean, onSort: () -> Unit) {
    var open by remember { mutableStateOf(false) }
    val current = stringResource(if (byPriority) R.string.kb_sorted_by_priority else R.string.kb_sorted_by_date)
    Box(Modifier.semantics(mergeDescendants = true) { stateDescription = current }) {
        KbIconButton(R.drawable.ic_sort, stringResource(R.string.kb_change_sort), tag = "taskSort") { open = true }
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
            .then(if (highlighted) Modifier.background(ink.accentContainer)
                .semantics { selected = true } else Modifier)
            .combinedClickable(role = Role.Button, onClick = onOpen, onLongClick = onDate?.let { edit -> { edit(null) } })
            .padding(start = Spacing.s2, end = Spacing.s4, top = Spacing.s1, bottom = Spacing.s1)
            .testTag("task-${task.id}"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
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
        priorityColorOf(task.priority)?.let { color ->
            Icon(painterResource(R.drawable.ic_kb_flag), priorityName(task.priority), Modifier.size(18.dp), tint = color)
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

/** Phone shortcuts use the same saved filters and text files as the Views menu. */
@Composable
internal fun TaskShortcuts(
    views: List<TaskGroups.SavedView>,
    counts: Map<String, Int>,
    todo: String,
    calendar: String,
    tasks: List<TaskItem>,
    today: LocalDate,
    active: TaskShortcut?,
    onSelect: (TaskShortcut) -> Unit,
    viewIcon: (String) -> Int,
    onView: (String) -> Unit,
    onTodo: () -> Unit,
    onCalendar: () -> Unit,
) {
    val ink = LocalInkColors.current
    val numbers = java.text.NumberFormat.getIntegerInstance(androidx.compose.ui.platform.LocalConfiguration.current.locales[0])
    @Composable
    fun Shortcut(
        label: String, icon: Int, tag: String, count: Int? = null,
        chosen: Boolean? = null, action: () -> Unit,
    ) {
        Row(
            Modifier.fillMaxWidth()
                .then(if (chosen == true) Modifier.background(ink.accentContainer) else Modifier)
                .then(if (chosen != null) Modifier.semantics { selected = chosen } else Modifier)
                .clickable(role = Role.Button, onClick = action)
                .heightIn(min = InkTokens.Size.hitTarget).testTag(tag).padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            val tint = when (icon) {
                R.drawable.ic_kb_calendar -> ink.warning
                R.drawable.ic_kb_bell -> ink.ai
                else -> ink.accent
            }
            Icon(painterResource(icon), null, Modifier.size(22.dp), tint = tint)
            Text(label, Modifier.weight(1f), color = ink.onSurface)
            if (count != null) Text(numbers.format(count), color = ink.onSurfaceMuted)
            Icon(painterResource(R.drawable.ic_chevron_right), null, Modifier.size(20.dp), tint = ink.onSurfaceMuted)
        }
    }
    if (views.isNotEmpty()) {
        org.inkstead.inkdesign.InkSectionHeader(stringResource(R.string.kb_saved_views))
        LumenCard(Modifier.fillMaxWidth()) {
            Column {
                views.take(3).forEach { view ->
                    Shortcut(view.name, viewIcon(view.icon), "taskShortcutView", counts[view.name]) {
                        onView(view.name)
                    }
                }
            }
        }
    }
    org.inkstead.inkdesign.InkSectionHeader(stringResource(R.string.lumen_tasks_shortcuts))
    LumenCard(Modifier.fillMaxWidth()) {
        Column {
            Shortcut(isolate(todo), R.drawable.ic_kb_checklist, "taskShortcutTodo", action = onTodo)
            HorizontalDivider(color = ink.outline)
            Shortcut(isolate(calendar), R.drawable.ic_kb_calendar, "taskShortcutCalendar", action = onCalendar)
            HorizontalDivider(color = ink.outline)
            val reminders = TaskShortcut.Reminders
            Shortcut(stringResource(R.string.lumen_tasks_reminders), R.drawable.ic_kb_bell, "taskShortcutReminders",
                tasks.count(reminders::includes), active == reminders) { onSelect(reminders) }
        }
    }
    TaskWeek(today, tasks, active, onSelect)
}
