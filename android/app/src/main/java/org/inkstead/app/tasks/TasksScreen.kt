// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkBellSwing
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.KbChip
import org.inkstead.app.knowledge.KbEmpty
import org.inkstead.app.knowledge.KbIconButton
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.TaskFields
import org.inkstead.app.knowledge.TaskFilter
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.knowledge.TextPromptDialog
import org.inkstead.app.knowledge.isolate
import org.inkstead.app.knowledge.know
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

/**
 * The Tasks overview (LRN-01, flow 9): every open task in the library, from notes, todo.txt and
 * notebooks, grouped by date. Filters by source, folder, tag and priority; views can be saved.
 * A tap jumps to the task's line, the box checks it off (with Undo), the clock sets its date.
 */
@Composable
fun TasksScreen(repository: InkRepository, onOpenPath: (String, Int?) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val settings = remember { KnowledgeSettings.forApp(context) }
    val snackbar = remember { SnackbarHostState() }
    var filter by remember { mutableStateOf(TaskFilter()) }
    var source by remember { mutableStateOf<String?>(null) }
    var all by remember { mutableStateOf<List<TaskItem>?>(null) }
    var everything by remember { mutableStateOf<List<TaskItem>>(emptyList()) }
    var revision by remember { mutableIntStateOf(0) }
    var editing by remember { mutableStateOf<TaskItem?>(null) }
    var adding by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var saved by remember { mutableStateOf(TaskGroups.decode(settings[KnowledgeSettings.SAVED_TASK_FILTERS])) }
    var byPriority by remember { mutableStateOf(false) }
    // Flow 9: Later and No date start folded.
    var folded by remember { mutableStateOf(setOf(TaskGroup.Later, TaskGroup.NoDate)) }
    val today = LocalDate.now()

    LaunchedEffect(filter, revision, repository.revision) {
        val f = filter
        val r = runCatching { repository.know { tasks(f) to tasks(TaskFilter(includeDone = f.includeDone)) } }.getOrNull()
        all = r?.first ?: emptyList()
        everything = r?.second ?: emptyList()
    }
    val shown = all?.filter { source == null || it.source == source }
    val checkedOff = stringResource(R.string.kb_checked_off)
    val undo = stringResource(R.string.undo)
    val failed = stringResource(R.string.kb_action_failed)

    fun setDone(task: TaskItem, done: Boolean) {
        scope.launch {
            val ok = runCatching { repository.setTaskDone(task, done) }.isSuccess
            repository.changed()
            revision++
            if (!ok) {
                snackbar.showSnackbar(failed)
                return@launch
            }
            Reminders.reschedule(context)
            if (done && snackbar.showSnackbar(checkedOff, undo, duration = SnackbarDuration.Short) == SnackbarResult.ActionPerformed) {
                runCatching { repository.setTaskDone(task.copy(done = true), false) }
                repository.changed()
                revision++
            }
        }
    }

    fun setFields(task: TaskItem, fields: TaskFields) {
        if (fields.reminder != null && fields.reminder != task.reminder) BellRing.task = task.id
        scope.launch {
            runCatching { repository.know { setTaskFields(task.id, fields) } }.onFailure { snackbar.showSnackbar(failed) }
            repository.changed()
            revision++
            if (fields.reminder != null) Reminders.onReminderAdded(context, repository) else Reminders.reschedule(context)
        }
    }

    Box(modifier.fillMaxSize().background(ink.surface).testTag("tasksScreen")) {
        Column(Modifier.fillMaxSize()) {
            TaskFilterBar(
                tasks = everything,
                shown = shown.orEmpty(),
                byPriority = byPriority,
                onSort = { byPriority = !byPriority },
                filter = filter,
                source = source,
                saved = saved,
                onFilter = { filter = it },
                onSource = { source = it },
                onSave = { saving = true },
                onSaved = { v ->
                    filter = v.filter
                    source = v.source
                },
                onAdd = { adding = true },
            )
            val list = shown
            when {
                list == null -> Unit
                list.isEmpty() -> KbEmpty(
                    stringResource(if (filter == TaskFilter() && source == null) R.string.kb_nothing_left else R.string.kb_no_open_match),
                    stringResource(if (filter == TaskFilter() && source == null) R.string.kb_checkboxes_show_here else R.string.kb_try_other_filter),
                    action = if (filter != TaskFilter() || source != null) stringResource(R.string.kb_clear_filters) else null,
                    onAction = {
                        filter = TaskFilter()
                        source = null
                    },
                )
                else -> LazyColumn(
                    Modifier.fillMaxSize().testTag("taskList"),
                    contentPadding = PaddingValues(start = Spacing.s6, end = Spacing.s6, bottom = Spacing.s8),
                ) {
                    TaskGroups.group(list, today, byPriority).forEach { (group, tasks) ->
                        val isFolded = group in folded
                        item(key = "h:${group.name}") {
                            GroupHeader(
                                title = groupTitle(group),
                                count = tasks.size,
                                folded = isFolded,
                                accent = if (group == TaskGroup.Overdue) ink.danger else null,
                                onToggle = { folded = if (isFolded) folded - group else folded + group },
                            ) {
                                if (group == TaskGroup.Overdue) {
                                    Text(
                                        stringResource(R.string.kb_move_to_today),
                                        style = MaterialTheme.typography.labelLarge,
                                        color = ink.accent,
                                        modifier = Modifier
                                            .clickable(role = Role.Button) {
                                                tasks.forEach { t ->
                                                    setFields(t, TaskFields(today.toString(), t.scheduled, t.start, t.recurrence, t.reminder, t.priority))
                                                }
                                            }
                                            .padding(Spacing.s2)
                                            .testTag("moveToToday"),
                                    )
                                }
                            }
                        }
                        items(if (isFolded) emptyList() else tasks, key = { it.id }) { task ->
                            TaskRow(
                                task = task,
                                today = today,
                                onToggle = { setDone(task, !task.done) },
                                onOpen = { onOpenPath(task.path, task.line) },
                                onEdit = if (task.source != "notebook") ({ editing = task }) else null,
                            )
                        }
                    }
                }
            }
        }
        SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter))
    }

    editing?.let { task ->
        TaskFieldsSheet(
            taskText = task.text,
            initial = TaskFields(task.due, task.scheduled, task.start, task.recurrence, task.reminder, task.priority),
            defaultReminderTime = settings[KnowledgeSettings.TASKS_REMINDER_TIME],
            onDismiss = { editing = null },
            onDone = { fields ->
                editing = null
                setFields(task, fields)
            },
        )
    }
    if (adding) {
        NewTaskDialog(
            onDismiss = { adding = false },
            onAdd = { text, due ->
                adding = false
                val path = settings[KnowledgeSettings.TODO_PATH]
                val line = text.trim() + (due?.let { " due:$it" } ?: "")
                scope.launch {
                    runCatching { repository.know { todoAdd(path, line) } }.onFailure { snackbar.showSnackbar(failed) }
                    repository.changed()
                    revision++
                }
            },
        )
    }
    if (saving) {
        TextPromptDialog(
            title = stringResource(R.string.kb_save_view),
            label = stringResource(R.string.kb_base_name),
            initial = "",
            confirm = stringResource(R.string.kb_save_view),
            onDismiss = { saving = false },
            onConfirm = { name ->
                saving = false
                if (name.isNotBlank()) {
                    saved = saved.filter { it.name != name } + TaskGroups.SavedView(name, filter, source)
                    settings.set(KnowledgeSettings.SAVED_TASK_FILTERS, TaskGroups.encode(saved))
                }
            },
        )
    }
}

@Composable
private fun groupTitle(group: TaskGroup): String = stringResource(
    when (group) {
        TaskGroup.Overdue -> R.string.kb_overdue
        TaskGroup.Today -> R.string.kb_today
        TaskGroup.Next7Days -> R.string.kb_next_7_days
        TaskGroup.Later -> R.string.kb_later
        TaskGroup.NoDate -> R.string.kb_no_date
        TaskGroup.Done -> R.string.kb_done_tasks
    },
)

/**
 * The head of flow 9: how many tasks are open and where from, Save view and New task; under it
 * the filter chips (source, folder, tag, priority), saved views, and how the groups are sorted.
 */
@Composable
private fun TaskFilterBar(
    tasks: List<TaskItem>,
    shown: List<TaskItem>,
    byPriority: Boolean,
    onSort: () -> Unit,
    filter: TaskFilter,
    source: String?,
    saved: List<TaskGroups.SavedView>,
    onFilter: (TaskFilter) -> Unit,
    onSource: (String?) -> Unit,
    onSave: () -> Unit,
    onSaved: (TaskGroups.SavedView) -> Unit,
    onAdd: () -> Unit,
) {
    val ink = LocalInkColors.current
    val filtered = filter != TaskFilter() || source != null
    val open = shown.count { !it.done }
    val view = saved.firstOrNull { it.filter == filter && it.source == source }
    Column(Modifier.fillMaxWidth().background(ink.surface)) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s6, vertical = Spacing.s2),
        ) {
            Text(
                when {
                    view != null -> stringResource(R.string.kb_saved_view_open, open)
                    filtered -> stringResource(R.string.kb_open_filtered, open)
                    else -> stringResource(R.string.kb_open_from_sources, open, shown.filter { !it.done }.map { it.path }.distinct().size)
                },
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.weight(1f),
            )
            if (filtered && view == null) {
                BarButton(stringResource(R.string.kb_save_view), R.drawable.ic_bookmark, prominent = false, tag = "saveView", onClick = onSave)
            }
            BarButton(stringResource(R.string.kb_new_task), R.drawable.ic_plus, prominent = true, tag = "newTask", onClick = onAdd)
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth().padding(start = Spacing.s6, end = Spacing.s4, bottom = Spacing.s2),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier.weight(1f).horizontalScroll(rememberScrollState()),
            ) {
                val sources = listOf("markdown" to R.string.kb_source_notes, "todotxt" to R.string.kb_source_todo, "notebook" to R.string.kb_source_notebooks)
                FilterMenu(
                    label = sources.firstOrNull { it.first == source }?.let { stringResource(it.second) } ?: stringResource(R.string.kb_all_sources),
                    icon = R.drawable.ic_kb_inbox,
                    active = source != null,
                    options = sources.map { stringResource(it.second) to (source == it.first) },
                    onPick = { i -> onSource(sources[i].first.takeIf { it != source }) },
                    tag = "filterSource",
                )
                val folders = TaskGroups.folders(tasks).filter { it.isNotEmpty() }
                if (folders.isNotEmpty()) {
                    FilterMenu(
                        label = filter.folders.firstOrNull() ?: stringResource(R.string.kb_folder),
                        icon = R.drawable.ic_folder,
                        active = filter.folders.isNotEmpty(),
                        options = folders.map { it to (it in filter.folders) },
                        onPick = { i -> onFilter(filter.copy(folders = if (folders[i] in filter.folders) emptyList() else listOf(folders[i]))) },
                        tag = "filterFolder",
                    )
                }
                val tags = TaskGroups.tags(tasks)
                if (tags.isNotEmpty()) {
                    FilterMenu(
                        label = filter.tags.firstOrNull()?.let { isolate("#$it") } ?: stringResource(R.string.kb_tag),
                        icon = R.drawable.ic_tag,
                        active = filter.tags.isNotEmpty(),
                        options = tags.map { isolate("#$it") to (it in filter.tags) },
                        onPick = { i -> onFilter(filter.copy(tags = if (tags[i] in filter.tags) emptyList() else listOf(tags[i]))) },
                        tag = "filterTag",
                    )
                }
                val labels = priorityLabels().drop(1)
                FilterMenu(
                    label = filter.priorities.firstOrNull()?.let { stringResource(labels[it - 1]) } ?: stringResource(R.string.kb_priority),
                    icon = R.drawable.ic_kb_flag,
                    active = filter.priorities.isNotEmpty(),
                    options = labels.mapIndexed { i, l -> stringResource(l) to ((i + 1) in filter.priorities) },
                    onPick = { i -> onFilter(filter.copy(priorities = if ((i + 1) in filter.priorities) emptyList() else listOf(i + 1))) },
                    tag = "filterPriority",
                )
                saved.forEach { v ->
                    KbChip(v.name, selected = v == view, icon = R.drawable.ic_bookmark) { onSaved(v) }
                }
                KbChip(stringResource(R.string.kb_show_done), selected = filter.includeDone, tag = "showDone") { onFilter(filter.copy(includeDone = !filter.includeDone)) }
                if (filtered) {
                    KbChip(stringResource(R.string.kb_clear), tag = "clearFilters") {
                        onFilter(TaskFilter())
                        onSource(null)
                    }
                }
            }
            Text(
                stringResource(if (byPriority) R.string.kb_sorted_by_priority else R.string.kb_sorted_by_date),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                maxLines = 1,
            )
            KbIconButton(
                R.drawable.ic_sort,
                stringResource(if (byPriority) R.string.kb_sort_by_date else R.string.kb_sort_by_priority),
                tag = "taskSort",
                onClick = onSort,
            )
        }
    }
}

/** The 44 dp buttons of a screen head in the prototypes: accent filled or outlined. */
@Composable
private fun BarButton(text: String, icon: Int, prominent: Boolean, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(InkTokens.Radius.m)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier
            .heightIn(min = InkTokens.Size.hitTarget)
            .background(if (prominent) ink.accent else ink.surfaceRaised, shape)
            .then(if (prominent) Modifier else Modifier.border(1.dp, ink.outline, shape))
            .clip(shape)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.s4)
            .testTag(tag),
    ) {
        val color = if (prominent) ink.onAccent else ink.onSurface
        Icon(painterResource(icon), contentDescription = null, tint = color, modifier = Modifier.size(18.dp))
        Text(text, style = MaterialTheme.typography.labelLarge, color = color, maxLines = 1)
    }
}

/** A group's head: the fold chevron, the name (Overdue in red), the count, and its action. */
@Composable
private fun GroupHeader(title: String, count: Int, folded: Boolean, accent: Color?, onToggle: () -> Unit, trailing: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val state = stringResource(if (folded) R.string.kb_folded else R.string.kb_unfolded)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().background(ink.surface).padding(top = Spacing.s2),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier
                .heightIn(min = 36.dp)
                .clip(RoundedCornerShape(InkTokens.Radius.m))
                .clickable(role = Role.Button, onClick = onToggle)
                .semantics(mergeDescendants = true) {
                    heading()
                    stateDescription = state
                }
                .padding(end = Spacing.s2),
        ) {
            Icon(
                painterResource(R.drawable.ic_chevron_down),
                contentDescription = null,
                tint = ink.onSurfaceMuted,
                modifier = Modifier.size(18.dp).rotate(if (folded) (if (rtl) 90f else -90f) else 0f),
            )
            Text(title, style = MaterialTheme.typography.titleSmall, color = accent ?: ink.onSurface)
            Text(count.toString(), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        }
        Box(Modifier.weight(1f))
        trailing()
    }
}

@Composable
private fun FilterMenu(label: String, icon: Int, active: Boolean, options: List<Pair<String, Boolean>>, onPick: (Int) -> Unit, tag: String) {
    val ink = LocalInkColors.current
    var open by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(InkTokens.Radius.m)
    Box {
        // A flow 9 filter chip: icon, name and caret, on the accent container while it filters.
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            modifier = Modifier
                .heightIn(min = 36.dp)
                .background(if (active) ink.accentContainer else ink.surfaceRaised, shape)
                .then(if (active) Modifier else Modifier.border(1.dp, ink.outline, shape))
                .clip(shape)
                .clickable(role = Role.Button) { open = true }
                .semantics { selected = active }
                .padding(horizontal = Spacing.s3)
                .testTag(tag),
        ) {
            val color = if (active) ink.onAccentContainer else ink.onSurface
            Icon(painterResource(icon), contentDescription = null, tint = color, modifier = Modifier.size(16.dp))
            Text(label, style = MaterialTheme.typography.labelLarge, color = color, maxLines = 1)
            Icon(painterResource(R.drawable.ic_chevron_down), contentDescription = null, tint = if (active) color else ink.onSurfaceMuted, modifier = Modifier.size(14.dp))
        }
        InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            options.forEachIndexed { i, (text, on) ->
                DropdownMenuItem(
                    text = { Text(text) },
                    trailingIcon = { if (on) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                    onClick = {
                        open = false
                        onPick(i)
                    },
                )
            }
        }
    }
}

/**
 * One task as a flow 9 card: the square box, the text, where it lives under it, and at the end its
 * repeat, reminder, date (red when overdue, accent today) and priority flag.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun TaskRow(task: TaskItem, today: LocalDate, onToggle: () -> Unit, onOpen: () -> Unit, onEdit: (() -> Unit)?, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val locale = Locale.getDefault()
    val date = TaskGroups.dateOf(task)
    val overdue = !task.done && date != null && date.isBefore(today)
    val doneLabel = stringResource(if (task.done) R.string.kb_task_done else R.string.kb_task_open)
    val card = RoundedCornerShape(InkTokens.Radius.m)
    val box = RoundedCornerShape(InkTokens.Radius.s)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = modifier
            .fillMaxWidth()
            .padding(vertical = 3.dp)
            .heightIn(min = 60.dp)
            .background(ink.surfaceRaised, card)
            .clip(card)
            .combinedClickable(role = Role.Button, onClick = onOpen, onLongClick = onEdit)
            .padding(start = Spacing.s1, end = Spacing.s3)
            .testTag("task-${task.id}"),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(44.dp)
                .clickable(role = Role.Checkbox, onClick = onToggle)
                .semantics {
                    contentDescription = task.text
                    stateDescription = doneLabel
                },
        ) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(22.dp)
                    .background(if (task.done) ink.accent else ink.surfaceRaised, box)
                    .border(2.dp, if (task.done) ink.accent else ink.outlineStrong, box),
            ) {
                if (task.done) Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.onAccent, modifier = Modifier.size(14.dp))
            }
        }
        Column(Modifier.weight(1f).padding(vertical = Spacing.s2)) {
            Text(
                // A notebook checkbox with nothing written beside it has no text.
                task.text.ifEmpty { if (task.source == "notebook") stringResource(R.string.cv_insert_checkbox) else "" },
                style = MaterialTheme.typography.bodyLarge,
                color = if (task.done) ink.onSurfaceMuted else ink.onSurface,
                textDecoration = if (task.done) TextDecoration.LineThrough else null,
            )
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.padding(top = 1.dp)) {
                Icon(
                    painterResource(if (task.source == "notebook") R.drawable.ic_kb_pen else if (task.source == "todotxt") R.drawable.ic_text else R.drawable.ic_file),
                    contentDescription = null,
                    tint = ink.onSurfaceMuted,
                    modifier = Modifier.size(13.dp),
                )
                Text(sourceLabel(task), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            if (task.recurrence != null) Label(R.drawable.ic_kb_repeat, null, ink.onSurfaceMuted)
            task.reminder?.let { r ->
                // The bell swings when this reminder was just set (design/motion.md, "Reminder").
                val bell = Modifier.inkBellSwing(BellRing.task == task.id) { BellRing.task = null }
                Label(R.drawable.ic_kb_bell, r.substringAfter(' ', r).take(5), ink.onSurface, bell, iconColor = ink.accent)
            }
            val dateText = when (date) {
                null -> null
                today -> stringResource(R.string.kb_today)
                today.plusDays(1) -> stringResource(R.string.kb_tomorrow)
                else -> date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale))
            }
            val dateColor = when {
                overdue -> ink.danger
                date == today -> ink.accent
                date == null -> ink.onSurfaceMuted
                else -> ink.onSurface
            }
            Box(
                Modifier
                    .clip(RoundedCornerShape(InkTokens.Radius.s))
                    .then(if (onEdit != null) Modifier.clickable(role = Role.Button, onClick = onEdit) else Modifier)
                    .padding(horizontal = 4.dp, vertical = Spacing.s2)
                    .testTag("editTask"),
            ) {
                Label(R.drawable.ic_kb_calendar, dateText ?: stringResource(R.string.kb_add_date), dateColor)
            }
            Box(Modifier.size(18.dp), contentAlignment = Alignment.Center) {
                priorityColor(task.priority)?.let { Icon(painterResource(R.drawable.ic_kb_flag), contentDescription = null, tint = it, modifier = Modifier.size(16.dp)) }
            }
        }
    }
}

/** "School · Physics lab · +Arabic": the folder, the note or file, and todo.txt projects. */
private fun sourceLabel(task: TaskItem): String {
    val name = task.path.substringAfterLast('/').removeSuffix(".md").removeSuffix(".inkstead")
    val folder = task.path.substringBeforeLast('/', "").substringAfterLast('/')
    val extra = (task.projects.map { "+$it" } + task.contexts.map { "@$it" }).joinToString(" ")
    return (if (folder.isNotEmpty()) isolate(folder) + " · " else "") + isolate(name) + if (extra.isNotEmpty()) " · " + isolate(extra) else ""
}

@Composable
private fun priorityColor(priority: Int): Color? {
    val ink = LocalInkColors.current
    return when (priority) {
        1, 2 -> ink.danger
        3 -> ink.warning
        4, 5 -> InkTokens.Ink.inkBlue
        else -> null
    }
}

@Composable
private fun Label(icon: Int, text: String?, color: Color, iconModifier: Modifier = Modifier, iconColor: Color = color) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Icon(painterResource(icon), contentDescription = null, tint = iconColor, modifier = iconModifier.size(14.dp))
        if (text != null) Text(text, style = MaterialTheme.typography.labelMedium, color = color, maxLines = 1)
    }
}

/** The task whose reminder was just set; its bell swings once. */
private object BellRing {
    var task by androidx.compose.runtime.mutableStateOf<String?>(null)
}

/** "New task" (flow 9): it goes to todo.txt; tasks in notes are written as checkboxes there. */
@Composable
private fun NewTaskDialog(onDismiss: () -> Unit, onAdd: (String, String?) -> Unit) {
    val ink = LocalInkColors.current
    var text by remember { mutableStateOf("") }
    var due by remember { mutableStateOf<LocalDate?>(null) }
    val today = LocalDate.now()
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.kb_new_task)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                OutlinedTextField(
                    value = text,
                    onValueChange = { text = it },
                    singleLine = true,
                    placeholder = { Text(stringResource(R.string.kb_task)) },
                    modifier = Modifier.fillMaxWidth().testTag("newTaskText"),
                )
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    KbChip(stringResource(R.string.kb_no_date), selected = due == null) { due = null }
                    KbChip(stringResource(R.string.kb_today), selected = due == today) { due = today }
                    KbChip(stringResource(R.string.kb_tomorrow), selected = due == today.plusDays(1)) { due = today.plusDays(1) }
                }
                Text(stringResource(R.string.kb_new_task_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.widthIn(max = 360.dp))
            }
        },
        confirmButton = {
            TextButton(enabled = text.isNotBlank(), onClick = { onAdd(text, due?.toString()) }, modifier = Modifier.testTag("addTask")) {
                Text(stringResource(R.string.kb_add_task))
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}
