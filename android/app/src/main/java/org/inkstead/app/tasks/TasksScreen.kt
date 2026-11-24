// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import android.content.Intent
import android.provider.Settings
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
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
import androidx.compose.runtime.DisposableEffect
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
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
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
import org.inkstead.app.knowledge.KnowledgeNav
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.TaskFields
import org.inkstead.app.knowledge.TaskFilter
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.knowledge.TextPromptDialog
import org.inkstead.app.knowledge.isolate
import org.inkstead.app.knowledge.know
import org.inkstead.app.ui.FabClearance
import org.inkstead.app.ui.LocalNewAsFab
import org.inkstead.app.ui.NewFab
import org.inkstead.app.ui.NewFabItem
import org.inkstead.app.ui.Place
import java.time.LocalDate
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/**
 * The Tasks overview (LRN-01, flow 9): every open task in the library, from notes, todo.txt and
 * notebooks, grouped by date. Filter chips with menus (source, folder, tag, priority) narrow it;
 * a filtered list can be saved as a view, which then sits under Tasks in the sidebar
 * ([sidebarViews]; on a phone the views are a menu in the head). A tap jumps to the task's line,
 * the box checks it off (with Undo), the date opens the date and reminder picker at the line.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun TasksScreen(repository: InkRepository, onOpenPath: (String, Int?) -> Unit, modifier: Modifier = Modifier, sidebarViews: Boolean = true) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val settings = remember { KnowledgeSettings.forApp(context) }
    val snackbar = remember { SnackbarHostState() }
    LaunchedEffect(Unit) { TaskViews.load(context) }
    val view = TaskViews.view(TaskViews.current)
    var filter by remember { mutableStateOf(view?.filter ?: TaskFilter()) }
    var sources by remember { mutableStateOf(view?.sources ?: emptyList()) }
    var everything by remember { mutableStateOf<List<TaskItem>?>(null) }
    var revision by remember { mutableIntStateOf(0) }
    var picking by remember { mutableStateOf<Pair<TaskItem, IntRect?>?>(null) }
    // Flow 9, Main: "Correct" under "Read as" for a handwritten task.
    var correcting by remember { mutableStateOf<TaskItem?>(null) }
    var adding by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var renaming by remember { mutableStateOf(false) }
    var byPriority by remember { mutableStateOf(false) }
    // Flow 9: Later and No date start folded.
    var folded by remember { mutableStateOf(setOf(TaskGroup.Later, TaskGroup.NoDate)) }
    var notificationsOn by remember { mutableStateOf(Reminders.notificationsOn(context)) }
    var bannerClosed by remember { mutableStateOf(false) }
    val today = LocalDate.now()

    // A saved view opened from the sidebar, or Tasks itself (all tasks).
    LaunchedEffect(TaskViews.current, TaskViews.resets) {
        val v = TaskViews.view(TaskViews.current)
        filter = v?.filter ?: TaskFilter(includeDone = filter.includeDone)
        sources = v?.sources ?: emptyList()
    }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, e -> if (e == Lifecycle.Event.ON_RESUME) notificationsOn = Reminders.notificationsOn(context) }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    LaunchedEffect(filter.includeDone, revision, repository.revision) {
        val all = runCatching { repository.know { tasks(TaskFilter(includeDone = filter.includeDone)) } }.getOrNull() ?: emptyList()
        everything = all
        TaskViews.update(all)
    }
    val all = everything
    val shown = all?.filter { TaskFilters.matches(it, filter, sources) }
    val open = all.orEmpty().filter { !it.done }
    val filtered = TaskFilters.active(filter, sources)
    val checkedOff = stringResource(R.string.kb_checked_off)
    val undo = stringResource(R.string.undo)
    val failed = stringResource(R.string.kb_action_failed)

    // Any change by hand leaves the saved view.
    fun change(f: TaskFilter = filter, s: List<String> = sources) {
        filter = f
        sources = s
        TaskViews.current = null
    }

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

    fun setFields(task: TaskItem, fields: TaskFields, message: String? = null) {
        if (fields.reminder != null && fields.reminder != task.reminder) BellRing.task = task.id
        scope.launch {
            val ok = runCatching { repository.setTaskFields(task, fields) }.isSuccess
            repository.changed()
            revision++
            if (fields.reminder != null) Reminders.onReminderAdded(context, repository) else Reminders.reschedule(context)
            if (!ok) snackbar.showSnackbar(failed) else if (message != null) snackbar.showSnackbar(message)
        }
    }

    Box(modifier.fillMaxSize().background(ink.surface).testTag("tasksScreen")) {
        Column(Modifier.fillMaxSize()) {
            TasksHead(
                open = shown.orEmpty().count { !it.done },
                sourceCount = open.map { it.path }.distinct().size,
                filtered = filtered,
                view = view,
                sidebarViews = sidebarViews,
                onSave = { saving = true },
                onRename = { renaming = true },
                onDelete = {
                    val name = view?.name
                    TaskViews.store(context, TaskViews.saved.filter { it.name != name })
                    TaskViews.current = null
                },
                onOpenView = { v -> TaskViews.current = v?.name },
                onAdd = { adding = true },
            )
            if (!notificationsOn && !bannerClosed && settings.bool(KnowledgeSettings.REMIND_HERE) && open.any { it.reminder != null }) {
                NotificationsOffBanner(onClose = { bannerClosed = true })
            }
            FilterRow(
                tasks = open,
                filter = filter,
                sources = sources,
                shownCount = shown.orEmpty().count { !it.done },
                byPriority = byPriority,
                onSort = { byPriority = !byPriority },
                onChange = { f, s -> change(f, s) },
            )
            val list = shown
            when {
                list == null -> Unit
                list.isEmpty() -> KbEmpty(
                    stringResource(if (filtered) R.string.kb_no_open_match else R.string.kb_nothing_left),
                    stringResource(if (filtered) R.string.kb_try_other_filter else R.string.kb_checkboxes_show_here),
                    action = if (filtered) stringResource(R.string.kb_clear_filters) else null,
                    onAction = { change(TaskFilter(includeDone = filter.includeDone), emptyList()) },
                )
                else -> LazyColumn(
                    Modifier.fillMaxSize().testTag("taskList"),
                    contentPadding = PaddingValues(start = Spacing.s6, end = Spacing.s6, bottom = if (LocalNewAsFab.current) FabClearance else Spacing.s8),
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
                                    val moved = pluralStringResource(R.plurals.kb_moved_to_today, tasks.size, tasks.size)
                                    Text(
                                        stringResource(R.string.kb_move_to_today),
                                        style = MaterialTheme.typography.labelLarge,
                                        color = ink.accent,
                                        modifier = Modifier
                                            .clip(RoundedCornerShape(InkTokens.Radius.s))
                                            .clickable(role = Role.Button) {
                                                tasks.forEach { t -> setFields(t, TaskFields(today.toString(), t.scheduled, t.start, t.recurrence, t.reminder, t.priority)) }
                                                scope.launch { snackbar.showSnackbar(moved) }
                                            }
                                            .heightIn(min = InkTokens.Size.hitTarget)
                                            .padding(Spacing.s2)
                                            .testTag("moveToToday"),
                                    )
                                }
                            }
                        }
                        items(if (isFolded) emptyList() else tasks, key = { it.id }) { task ->
                            TaskRow(
                                repository = repository,
                                revision = repository.revision,
                                task = task,
                                today = today,
                                notificationsOn = notificationsOn,
                                onToggle = { setDone(task, !task.done) },
                                onOpen = { onOpenPath(task.path, task.line) },
                                onDate = { anchor -> picking = task to anchor },
                                onCorrect = { correcting = task },
                            )
                        }
                    }
                }
            }
        }
        if (LocalNewAsFab.current) {
            NewFab(listOf(NewFabItem(R.drawable.ic_plus, stringResource(R.string.kb_new_task), "newTask") { adding = true }))
        }
        SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter))
    }

    correcting?.let { task ->
        TaskCorrectDialog(repository, task) { saved ->
            correcting = null
            if (saved) {
                repository.changed()
                revision++
            }
        }
    }
    picking?.let { (task, anchor) ->
        TaskPickerFor(
            repository = repository,
            task = task,
            anchor = anchor,
            markedDays = open.mapNotNull { TaskGroups.dateOf(it) }.toSet(),
            otherTime = TaskDates.parseTime(settings[KnowledgeSettings.TASKS_REMINDER_TIME]) ?: java.time.LocalTime.of(16, 0),
            dataview = settings[KnowledgeSettings.TASKS_SYNTAX] == "dataview",
            onDismiss = { picking = null },
            onDone = { fields, message ->
                picking = null
                setFields(task, fields, message)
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
        SaveViewDialog(
            filter = filter,
            sources = sources,
            onDismiss = { saving = false },
            onSave = { name, icon ->
                saving = false
                TaskViews.store(context, TaskViews.saved.filter { it.name != name } + TaskGroups.SavedView(name, filter, sources, icon))
                TaskViews.current = name
                scope.launch {
                    snackbar.showSnackbar(context.getString(if (sidebarViews) R.string.kb_view_saved_sidebar else R.string.kb_view_saved_menu, name))
                }
            },
        )
    }
    if (renaming && view != null) {
        TextPromptDialog(
            title = stringResource(R.string.kb_rename_view),
            label = stringResource(R.string.kb_view_name),
            initial = view.name,
            confirm = stringResource(R.string.kb_rename_view),
            onDismiss = { renaming = false },
            onConfirm = { name ->
                renaming = false
                val n = name.trim()
                if (n.isNotEmpty() && n != view.name) {
                    TaskViews.store(context, TaskViews.saved.map { if (it.name == view.name) it.copy(name = n) else it }.distinctBy { it.name })
                    TaskViews.current = n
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
 * The head of flow 9: how many tasks are open and where from; Save view while a filter is on
 * (and the view's menu in a saved view); the magnifier, which opens Search as in Main; New task.
 * The title itself is the app's top bar. On a phone the saved views are a menu here.
 */
@Composable
private fun TasksHead(
    open: Int,
    sourceCount: Int,
    filtered: Boolean,
    view: TaskGroups.SavedView?,
    sidebarViews: Boolean,
    onSave: () -> Unit,
    onRename: () -> Unit,
    onDelete: () -> Unit,
    onOpenView: (TaskGroups.SavedView?) -> Unit,
    onAdd: () -> Unit,
) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier.fillMaxWidth().background(ink.surface).padding(horizontal = Spacing.s6, vertical = Spacing.s2),
    ) {
        Text(
            when {
                view != null -> stringResource(R.string.kb_saved_view_open, open)
                filtered -> stringResource(R.string.kb_open_filtered, open)
                else -> stringResource(R.string.kb_open_from_sources, open, sourceCount)
            },
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
            modifier = Modifier.weight(1f).testTag("tasksSubtitle"),
        )
        if (!sidebarViews && TaskViews.saved.isNotEmpty()) {
            var menu by remember { mutableStateOf(false) }
            Box {
                BarButton(view?.name ?: stringResource(R.string.kb_saved_views), R.drawable.ic_bookmark, prominent = false, tag = "savedViews") { menu = true }
                InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.kb_all_tasks)) }, onClick = {
                        menu = false
                        onOpenView(null)
                    })
                    TaskViews.saved.forEach { v ->
                        DropdownMenuItem(
                            text = { Text(v.name) },
                            leadingIcon = { Icon(painterResource(TaskViews.iconRes(v.icon)), contentDescription = null) },
                            trailingIcon = { TaskViews.counts[v.name]?.let { Text(it.toString()) } },
                            onClick = {
                                menu = false
                                onOpenView(v)
                            },
                        )
                    }
                }
            }
        }
        if (filtered && view == null) {
            BarButton(stringResource(R.string.kb_save_view), R.drawable.ic_bookmark, prominent = false, tag = "saveView", onClick = onSave)
        }
        if (view != null) {
            var menu by remember { mutableStateOf(false) }
            Box {
                KbIconButton(R.drawable.ic_more, stringResource(R.string.kb_view_options), tag = "viewMenu") { menu = true }
                InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.kb_rename_view)) }, onClick = {
                        menu = false
                        onRename()
                    })
                    DropdownMenuItem(text = { Text(stringResource(R.string.kb_delete_view)) }, onClick = {
                        menu = false
                        onDelete()
                    }, modifier = Modifier.testTag("deleteView"))
                }
            }
        }
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(InkTokens.Size.hitTarget)
                .border(1.dp, ink.outline, RoundedCornerShape(InkTokens.Radius.m))
                .clip(RoundedCornerShape(InkTokens.Radius.m))
                .clickable(role = Role.Button, onClickLabel = stringResource(R.string.search)) { KnowledgeNav.go(Place.Search) }
                .testTag("tasksSearch"),
        ) {
            Icon(painterResource(R.drawable.ic_search), contentDescription = stringResource(R.string.search), tint = ink.onSurface, modifier = Modifier.size(20.dp))
        }
        // #312: on the phone New task is the FAB (P3 A).
        if (!LocalNewAsFab.current) {
            BarButton(stringResource(R.string.kb_new_task), R.drawable.ic_plus, prominent = true, tag = "newTask", onClick = onAdd)
        }
    }
}

/** Notify A3: reminders cannot ring; the way to the app's notification settings. */
@Composable
private fun NotificationsOffBanner(onClose: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val shape = RoundedCornerShape(InkTokens.Radius.l)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier
            .padding(horizontal = Spacing.s6, vertical = Spacing.s1)
            .fillMaxWidth()
            .background(ink.warningContainer, shape)
            .padding(start = Spacing.s3, end = Spacing.s1, top = Spacing.s2, bottom = Spacing.s2)
            .testTag("notificationsOff"),
    ) {
        Box(Modifier.size(32.dp).background(ink.surfaceRaised, RoundedCornerShape(InkTokens.Radius.s)), contentAlignment = Alignment.Center) {
            Icon(painterResource(R.drawable.ic_kb_bell_off), contentDescription = null, tint = ink.warning, modifier = Modifier.size(18.dp))
        }
        Column(Modifier.weight(1f)) {
            Text(stringResource(R.string.kb_notifications_off), style = MaterialTheme.typography.labelLarge, color = ink.onSurface)
            Text(stringResource(R.string.kb_notifications_off_body), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        BarButton(stringResource(R.string.kb_open_settings), null, prominent = false, tag = "openNotificationSettings") {
            runCatching {
                context.startActivity(
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
            }
        }
        KbIconButton(R.drawable.ic_close, stringResource(R.string.close), tag = "closeNotificationsOff", onClick = onClose)
    }
}

/**
 * The chips of flow 9 (Filters A1): source, folder, tag and priority, each a menu where several
 * can be ticked, with the open count beside each choice; a picked chip says what it shows and
 * has its own ×. Then Show done, and at the end the sort ("Sorted by date"), or while filtering
 * Clear and "4 of 11".
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun FilterRow(
    tasks: List<TaskItem>,
    filter: TaskFilter,
    sources: List<String>,
    shownCount: Int,
    byPriority: Boolean,
    onSort: () -> Unit,
    onChange: (TaskFilter, List<String>) -> Unit,
) {
    val ink = LocalInkColors.current
    val res = LocalContext.current.resources
    val filtered = TaskFilters.active(filter, sources)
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
            val sourceNames = mapOf("notebook" to stringResource(R.string.kb_source_notebooks), "markdown" to stringResource(R.string.kb_source_markdown), "todotxt" to stringResource(R.string.kb_source_todo))
            FilterMenu(
                label = TaskFilters.chipLabel(sources.map { sourceNames.getValue(it) }, stringResource(R.string.kb_all_sources), { res.getString(R.string.kb_from_source, it) }, { res.getQuantityString(R.plurals.kb_n_sources, it, it) }),
                icon = R.drawable.ic_kb_inbox,
                title = stringResource(R.string.kb_show_tasks_from),
                items = TaskFilters.sources.map { s -> MenuItem(sourceNames.getValue(s), s in sources, tasks.count { it.source == s }) },
                onPick = { i -> val s = TaskFilters.sources[i]; onChange(filter, if (s in sources) sources - s else sources + s) },
                onClear = { onChange(filter, emptyList()) },
                tag = "filterSource",
            )
            val folders = TaskFilters.folders(tasks)
            FilterMenu(
                label = TaskFilters.chipLabel(filter.folders, stringResource(R.string.kb_folder), { isolate(it) }, { res.getQuantityString(R.plurals.kb_n_folders, it, it) }),
                icon = R.drawable.ic_folder,
                title = stringResource(R.string.kb_folder),
                items = folders.map { f -> MenuItem(isolate(f), f in filter.folders, tasks.count { TaskFilters.folderOf(it) == f }) },
                onPick = { i -> val f = folders[i]; onChange(filter.copy(folders = if (f in filter.folders) filter.folders - f else filter.folders + f), sources) },
                onClear = { onChange(filter.copy(folders = emptyList()), sources) },
                tag = "filterFolder",
            )
            val tags = TaskFilters.tagKeys(tasks)
            val picked = TaskFilters.pickedTags(filter)
            FilterMenu(
                label = TaskFilters.chipLabel(picked, stringResource(R.string.kb_tag), { isolate(it) }, { res.getQuantityString(R.plurals.kb_n_tags, it, it) }),
                icon = R.drawable.ic_tag,
                title = stringResource(R.string.kb_tags_and_projects),
                items = tags.map { k -> MenuItem(isolate(k), k in picked, tasks.count { k in TaskFilters.tagKeys(it) }) },
                onPick = { i -> onChange(TaskFilters.toggleTag(filter, tags[i]), sources) },
                onClear = { onChange(filter.copy(tags = emptyList(), projects = emptyList(), contexts = emptyList()), sources) },
                tag = "filterTag",
            )
            val bandNames = mapOf(
                TaskFilters.Band.High to stringResource(R.string.kb_priority_high),
                TaskFilters.Band.Medium to stringResource(R.string.kb_priority_medium),
                TaskFilters.Band.Low to stringResource(R.string.kb_priority_low),
                TaskFilters.Band.None to stringResource(R.string.kb_none),
            )
            val bands = TaskFilters.bands(filter)
            val flags = mapOf(TaskFilters.Band.High to 2, TaskFilters.Band.Medium to 3, TaskFilters.Band.Low to 4).mapValues { priorityColorOf(it.value) }
            FilterMenu(
                label = TaskFilters.chipLabel(bands.map { bandNames.getValue(it) }, stringResource(R.string.kb_priority), { res.getString(R.string.kb_priority_named, it) }, { res.getQuantityString(R.plurals.kb_n_priorities, it, it) }),
                icon = R.drawable.ic_kb_flag,
                title = stringResource(R.string.kb_priority),
                items = TaskFilters.Band.entries.map { b -> MenuItem(bandNames.getValue(b), b in bands, tasks.count { TaskFilters.bandOf(it.priority) == b }, flags[b]) },
                onPick = { i -> onChange(TaskFilters.toggle(filter, TaskFilters.Band.entries[i]), sources) },
                onClear = { onChange(filter.copy(priorities = emptyList()), sources) },
                tag = "filterPriority",
            )
            KbChip(stringResource(R.string.kb_show_done), selected = filter.includeDone, tag = "showDone") { onChange(filter.copy(includeDone = !filter.includeDone), sources) }
        }
        if (filtered) {
            InkButton(stringResource(R.string.kb_clear), { onChange(TaskFilter(includeDone = filter.includeDone), emptyList()) }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("clearFilters"))
            Text(
                stringResource(R.string.kb_n_of_m, shownCount, tasks.size),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                maxLines = 1,
                modifier = Modifier.testTag("filterCount"),
            )
        } else {
            Text(
                stringResource(if (byPriority) R.string.kb_sorted_by_priority else R.string.kb_sorted_by_date),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                maxLines = 1,
            )
            KbIconButton(
                R.drawable.ic_sort,
                stringResource(R.string.kb_change_sort),
                tag = "taskSort",
                onClick = onSort,
            )
        }
    }
}

/** The 44 dp buttons of a screen head in the prototypes: accent filled or outlined. */
@Composable
private fun BarButton(text: String, icon: Int?, prominent: Boolean, tag: String, onClick: () -> Unit) {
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
        if (icon != null) Icon(painterResource(icon), contentDescription = null, tint = color, modifier = Modifier.size(18.dp))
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

/** One choice of a filter menu: its name, whether it is ticked, its open count and flag. */
private class MenuItem(val label: String, val on: Boolean, val count: Int, val flag: Color? = null)

@Composable
private fun FilterMenu(label: String, icon: Int, title: String, items: List<MenuItem>, onPick: (Int) -> Unit, onClear: () -> Unit, tag: String) {
    val ink = LocalInkColors.current
    var open by remember { mutableStateOf(false) }
    val active = items.any { it.on }
    val shape = RoundedCornerShape(InkTokens.Radius.m)
    Box {
        // A flow 9 filter chip: icon, name and caret, on the accent container with its × while it filters.
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .heightIn(min = 36.dp)
                .background(if (active) ink.accentContainer else ink.surfaceRaised, shape)
                .then(if (active) Modifier else Modifier.border(1.dp, ink.outline, shape))
                .clip(shape),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier
                    .heightIn(min = 36.dp)
                    .clickable(role = Role.Button) { open = true }
                    .semantics { selected = active }
                    .padding(start = Spacing.s3, end = if (active) Spacing.s1 else Spacing.s3)
                    .testTag(tag),
            ) {
                val color = if (active) ink.onAccentContainer else ink.onSurface
                Icon(painterResource(icon), contentDescription = null, tint = color, modifier = Modifier.size(16.dp))
                Text(label, style = MaterialTheme.typography.labelLarge, color = color, maxLines = 1)
                if (!active) Icon(painterResource(R.drawable.ic_chevron_down), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(14.dp))
            }
            if (active) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .size(36.dp)
                        .clickable(role = Role.Button, onClickLabel = stringResource(R.string.kb_remove_filter), onClick = onClear)
                        .testTag("$tag-clear"),
                ) {
                    Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.kb_remove_filter), tint = ink.onAccentContainer, modifier = Modifier.size(14.dp))
                }
            }
        }
        InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            Text(
                title.uppercase(),
                style = MaterialTheme.typography.labelSmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2).semantics { heading() },
            )
            if (items.isEmpty()) {
                Text(stringResource(R.string.kb_nothing_here), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2))
            }
            items.forEachIndexed { i, item ->
                val state = stringResource(if (item.on) R.string.kb_ticked else R.string.kb_not_ticked)
                DropdownMenuItem(
                    text = { Text(item.label, fontWeight = if (item.on) FontWeight.SemiBold else null, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                    leadingIcon = {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                            TickBox(item.on)
                            item.flag?.let { Icon(painterResource(R.drawable.ic_kb_flag), contentDescription = null, tint = it, modifier = Modifier.size(16.dp)) }
                        }
                    },
                    trailingIcon = { Text(item.count.toString(), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted) },
                    // Several can be ticked: the menu stays open, as in Main.
                    onClick = { onPick(i) },
                    modifier = Modifier
                        .widthIn(min = 220.dp)
                        .background(if (item.on) ink.accentContainer.copy(alpha = 0.45f) else Color.Transparent)
                        .semantics { stateDescription = state }
                        .testTag("$tag-$i"),
                )
            }
        }
    }
}

@Composable
private fun TickBox(on: Boolean) {
    val ink = LocalInkColors.current
    val box = RoundedCornerShape(InkTokens.Radius.s)
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(20.dp)
            .background(if (on) ink.accent else ink.surfaceRaised, box)
            .border(1.5.dp, if (on) ink.accent else ink.outlineStrong, box),
    ) {
        if (on) Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.onAccent, modifier = Modifier.size(14.dp))
    }
}

/**
 * One task as a flow 9 card: the square box, the text (or for a handwritten task its ink, with
 * "Read as …" under it), where it lives, and at the end its repeat, reminder, date (red when
 * overdue, accent today) and priority flag.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun TaskRow(
    repository: InkRepository,
    revision: Int,
    task: TaskItem,
    today: LocalDate,
    notificationsOn: Boolean,
    onToggle: () -> Unit,
    onOpen: () -> Unit,
    /** Opens the picker at the date; null where the date only shows. */
    onDate: ((IntRect?) -> Unit)?,
    modifier: Modifier = Modifier,
    /** "Correct" beside "Read as" for a handwritten task; null where it is not offered. */
    onCorrect: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val date = TaskGroups.dateOf(task)
    val overdue = !task.done && date != null && date.isBefore(today)
    val doneLabel = stringResource(if (task.done) R.string.kb_task_done else R.string.kb_task_open)
    val card = RoundedCornerShape(InkTokens.Radius.m)
    val box = RoundedCornerShape(InkTokens.Radius.s)
    val text = TaskDisplay.text(task)
    // A handwritten task's ink, cut from its page.
    // Handwriting runs to the right of its box unless the page holds nothing there.
    val rtl = false
    val heightPx = with(LocalDensity.current) { 26.dp.roundToPx() }
    val darkInk = if (ink.surface.luminance() < 0.5f) ink.onSurface.toArgb() else null
    var crop by remember(task.id, revision, darkInk) { mutableStateOf(if (task.source == "notebook") TaskInk.cached(task, revision, darkInk) else null) }
    if (task.source == "notebook") {
        LaunchedEffect(task.id, revision, darkInk) {
            crop = withContext(Dispatchers.IO) { TaskInk.crop(repository, task, revision, heightPx, rtl, darkInk) }
        }
    }
    val ink2 = crop?.bitmap
    var dateBounds by remember { mutableStateOf<IntRect?>(null) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = modifier
            .fillMaxWidth()
            .padding(vertical = 3.dp)
            .heightIn(min = 60.dp)
            .background(ink.surfaceRaised, card)
            .clip(card)
            .combinedClickable(role = Role.Button, onClick = onOpen, onLongClick = onDate?.let { d -> { d(dateBounds) } })
            .padding(start = Spacing.s1, end = Spacing.s3)
            .testTag("task-${task.id}"),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(44.dp)
                .clickable(role = Role.Checkbox, onClick = onToggle)
                .semantics {
                    contentDescription = text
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
            if (ink2 != null) {
                val described = if (task.text.isNotEmpty()) stringResource(R.string.kb_handwritten_read_as, task.text) else stringResource(R.string.kb_handwritten)
                Image(
                    ink2.asImageBitmap(),
                    contentDescription = described,
                    contentScale = ContentScale.Fit,
                    alignment = Alignment.CenterStart,
                    alpha = if (task.done) 0.5f else 1f,
                    modifier = Modifier.height(26.dp).widthIn(max = 360.dp).testTag("taskInk"),
                )
            } else {
                Text(
                    buildAnnotatedString {
                        // A notebook checkbox with nothing written beside it has no text.
                        append(text.ifEmpty { if (task.source == "notebook") stringResource(R.string.cv_insert_checkbox) else "" })
                        TaskDisplay.extras(task).forEach { e ->
                            append(' ')
                            withStyle(SpanStyle(color = if (e.startsWith("+")) InkTokens.Ink.inkBlue else ink.success)) { append(isolate(e)) }
                        }
                    },
                    style = MaterialTheme.typography.bodyLarge,
                    color = if (task.done) ink.onSurfaceMuted else ink.onSurface,
                    textDecoration = if (task.done) TextDecoration.LineThrough else null,
                )
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.padding(top = 1.dp)) {
                Icon(
                    painterResource(if (task.source == "notebook") R.drawable.ic_kb_pen else if (task.source == "todotxt") R.drawable.ic_text else R.drawable.ic_file),
                    contentDescription = null,
                    tint = ink.onSurfaceMuted,
                    modifier = Modifier.size(13.dp),
                )
                val where = whereLabel(task, crop)
                Text(
                    if (ink2 != null && task.text.isNotEmpty()) stringResource(R.string.kb_read_as, isolate(task.text)) + " · " + where else where,
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                // Flow 9, Main: the words typed again; the ink stays as written.
                if (onCorrect != null && ink2 != null && task.text.isNotEmpty() && task.objectId != null) {
                    Text(
                        stringResource(R.string.kb_correct),
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                        color = ink.accent,
                        maxLines = 1,
                        modifier = Modifier
                            .clip(RoundedCornerShape(InkTokens.Radius.s))
                            .clickable(role = Role.Button, onClick = onCorrect)
                            .padding(horizontal = Spacing.s1, vertical = 2.dp)
                            .testTag("taskCorrect"),
                    )
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            task.recurrence?.let { r ->
                Label(R.drawable.ic_kb_repeat, repeatLabel(task.source, r), ink.onSurfaceMuted)
            }
            task.reminder?.let { r ->
                // The bell swings when this reminder was just set (design/motion.md, "Reminder").
                val bell = Modifier.inkBellSwing(BellRing.task == task.id) { BellRing.task = null }
                val label = TaskDates.reminderLabel(r, date, TaskDisplay::weekday) ?: r
                Label(
                    if (notificationsOn) R.drawable.ic_kb_bell else R.drawable.ic_kb_bell_off,
                    label,
                    ink.onSurface,
                    bell,
                    iconColor = if (notificationsOn) ink.accent else ink.onSurfaceMuted,
                )
            }
            val dateColor = when {
                overdue -> ink.danger
                date == today -> ink.accent
                else -> ink.onSurfaceMuted
            }
            Box(
                Modifier
                    .clip(RoundedCornerShape(InkTokens.Radius.s))
                    .onGloballyPositioned { c ->
                        val b = c.boundsInWindow()
                        dateBounds = IntRect(b.left.toInt(), b.top.toInt(), b.right.toInt(), b.bottom.toInt())
                    }
                    .then(if (onDate != null) Modifier.clickable(role = Role.Button, onClickLabel = stringResource(R.string.kb_change_date)) { onDate(dateBounds) } else Modifier)
                    .heightIn(min = InkTokens.Size.hitTarget)
                    .padding(horizontal = 4.dp),
                contentAlignment = Alignment.Center,
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.testTag("editTask")) {
                    Icon(painterResource(R.drawable.ic_kb_calendar), contentDescription = null, tint = dateColor, modifier = Modifier.size(14.dp))
                    Text(
                        date?.let { TaskDisplay.due(context, it, today) } ?: stringResource(R.string.kb_add_date),
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = if (overdue || date == today) FontWeight.SemiBold else FontWeight.Medium),
                        color = dateColor,
                        maxLines = 1,
                    )
                }
            }
            val flag = priorityColorOf(task.priority)
            val priorityName = priorityName(task.priority)
            Box(Modifier.size(18.dp).semantics { if (priorityName != null) contentDescription = priorityName }, contentAlignment = Alignment.Center) {
                flag?.let { Icon(painterResource(R.drawable.ic_kb_flag), contentDescription = null, tint = it, modifier = Modifier.size(16.dp)) }
            }
        }
    }
}

private fun Color.luminance(): Float = 0.2126f * red + 0.7152f * green + 0.0722f * blue

/** "High priority", or null for none. */
@Composable
private fun priorityName(priority: Int): String? = when (TaskFilters.bandOf(priority)) {
    TaskFilters.Band.High -> stringResource(R.string.kb_priority_named, stringResource(R.string.kb_priority_high))
    TaskFilters.Band.Medium -> stringResource(R.string.kb_priority_named, stringResource(R.string.kb_priority_medium))
    TaskFilters.Band.Low -> stringResource(R.string.kb_priority_named, stringResource(R.string.kb_priority_low))
    TaskFilters.Band.None -> null
}

/** "Every week", "Every 2 weeks"; a rule the picker cannot read as it is written. */
@Composable
private fun repeatLabel(source: String, rule: String): String {
    val kind = if (source == "todotxt") TaskPickerModel.Kind.Todo else TaskPickerModel.Kind.Markdown
    val parsed = TaskPickerModel.parseRule(kind, rule) ?: return rule.replaceFirstChar { it.titlecase() }
    return pluralStringResource(unitPlural(parsed.second), parsed.first, parsed.first)
}

/**
 * Where a task lives, as Main writes it: "School · The pendulum, line 19", "todo.txt, line 2",
 * "School · Physics lab, p. 48".
 */
@Composable
private fun whereLabel(task: TaskItem, crop: TaskInk.Crop?): String {
    val folder = TaskDisplay.folderName(task.path)
    val name = TaskDisplay.fileName(task.path)
    val place = when {
        task.source == "notebook" -> crop?.page?.let { stringResource(R.string.kb_file_page, isolate(name), it) } ?: isolate(name)
        else -> stringResource(R.string.kb_file_line, isolate(name), TaskDisplay.lineNumber(task.line))
    }
    return if (folder.isNotEmpty()) isolate(folder) + " · " + place else place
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

/**
 * The picker for a task in the list: what kind of line it is, the line as it will be written
 * (read from the file), and for a notebook where the fields are kept.
 */
@Composable
private fun TaskPickerFor(
    repository: InkRepository,
    task: TaskItem,
    anchor: IntRect?,
    markedDays: Set<LocalDate>,
    otherTime: java.time.LocalTime,
    dataview: Boolean,
    onDismiss: () -> Unit,
    onDone: (TaskFields, String) -> Unit,
) {
    val context = LocalContext.current
    val kind = when (task.source) {
        "notebook" -> TaskPickerModel.Kind.Notebook
        "todotxt" -> TaskPickerModel.Kind.Todo
        else -> TaskPickerModel.Kind.Markdown
    }
    var raw by remember(task.id) { mutableStateOf<String?>(null) }
    val page = if (kind == TaskPickerModel.Kind.Notebook) TaskInk.pageOf(task) else null
    LaunchedEffect(task.id) {
        if (kind != TaskPickerModel.Kind.Notebook) {
            raw = withContext(Dispatchers.IO) {
                runCatching { TextFiles.read(repository.library, task.path).split('\n').getOrNull(task.line)?.removeSuffix("\r") }.getOrNull()
            }
        }
    }
    val name = TaskDisplay.fileName(task.path)
    TaskDatePicker(
        title = TaskDisplay.text(task),
        kind = kind,
        initial = TaskFields(task.due, task.scheduled, task.start, task.recurrence, task.reminder, task.priority),
        anchor = anchor,
        markedDays = markedDays,
        preview = raw?.let { line ->
            { fields: TaskFields -> if (kind == TaskPickerModel.Kind.Todo) TaskLine.setTodoFields(line, fields) else TaskLine.setFields(line, fields, dataview) }
        },
        previewLabel = stringResource(if (kind == TaskPickerModel.Kind.Todo) R.string.kb_written_to_todo else R.string.kb_written_to_file),
        notebookNote = if (kind == TaskPickerModel.Kind.Notebook) {
            page?.let { stringResource(R.string.kb_saved_with_page, it, name) } ?: stringResource(R.string.kb_saved_with_notebook, name)
        } else {
            null
        },
        otherTime = otherTime,
        onDismiss = onDismiss,
        onDone = { fields ->
            val day = fields.due?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
            val time = TaskDates.splitReminder(fields.reminder, "09:00")?.second
            val summary = when {
                day == null -> context.getString(R.string.kb_no_date)
                time != null -> context.getString(R.string.kb_date_reminder_at, TaskDisplay.due(context, day), TaskDates.clock(time))
                else -> TaskDisplay.due(context, day)
            }
            onDone(fields, context.getString(R.string.kb_saved_in, summary, name))
        },
    )
}

/** "New task" (flow 9): it goes to todo.txt; tasks in notes are written as checkboxes there. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun NewTaskDialog(onDismiss: () -> Unit, onAdd: (String, String?) -> Unit) {
    val ink = LocalInkColors.current
    var text by remember { mutableStateOf("") }
    val today = LocalDate.now()
    var due by remember { mutableStateOf<LocalDate?>(today) }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.kb_new_task)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                OutlinedTextField(
                    value = text,
                    onValueChange = { text = it },
                    singleLine = true,
                    placeholder = { Text(stringResource(R.string.kb_what_needs_doing)) },
                    label = { Text(stringResource(R.string.kb_task)) },
                    modifier = Modifier.fillMaxWidth().testTag("newTaskText"),
                )
                FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    KbChip(stringResource(R.string.kb_today), selected = due == today) { due = today }
                    KbChip(stringResource(R.string.kb_tomorrow), selected = due == today.plusDays(1)) { due = today.plusDays(1) }
                    KbChip(stringResource(R.string.kb_no_date), selected = due == null) { due = null }
                }
                Text(stringResource(R.string.kb_new_task_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.widthIn(max = 360.dp))
            }
        },
        confirmButton = {
            InkButton(stringResource(R.string.kb_add_task), { onAdd(text, due?.toString()) }, style = InkButtonStyle.Quiet, enabled = text.isNotBlank(), modifier = Modifier.testTag("addTask"))
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/**
 * Save view (Main): the name (the filters' names to start with), its icon, and what it shows.
 * It then sits under Tasks in the sidebar.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun SaveViewDialog(filter: TaskFilter, sources: List<String>, onDismiss: () -> Unit, onSave: (String, String) -> Unit) {
    val ink = LocalInkColors.current
    val sourceNames = mapOf("notebook" to stringResource(R.string.kb_source_notebooks), "markdown" to stringResource(R.string.kb_source_markdown), "todotxt" to stringResource(R.string.kb_source_todo))
    val bandNames = mapOf(
        TaskFilters.Band.High to stringResource(R.string.kb_priority_high),
        TaskFilters.Band.Medium to stringResource(R.string.kb_priority_medium),
        TaskFilters.Band.Low to stringResource(R.string.kb_priority_low),
        TaskFilters.Band.None to stringResource(R.string.kb_none),
    )
    val chips = sources.map { stringResource(R.string.kb_from_source, sourceNames.getValue(it)) } + filter.folders + TaskFilters.pickedTags(filter) +
        TaskFilters.bands(filter).map { stringResource(R.string.kb_priority_named, bandNames.getValue(it)) }
    var name by remember { mutableStateOf(chips.joinToString(", ")) }
    var icon by remember { mutableStateOf(TaskGroups.ICONS[0]) }
    val iconNames = listOf(R.string.kb_icon_bookmark, R.string.kb_icon_flag, R.string.kb_icon_pen, R.string.kb_icon_home, R.string.kb_icon_book)
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.kb_save_view)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    singleLine = true,
                    label = { Text(stringResource(R.string.kb_view_name)) },
                    modifier = Modifier.fillMaxWidth().testTag("viewName"),
                )
                Text(stringResource(R.string.kb_icon), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    TaskGroups.ICONS.forEachIndexed { i, key ->
                        val on = icon == key
                        val label = stringResource(iconNames[i])
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = Modifier
                                .size(InkTokens.Size.hitTarget)
                                .clip(RoundedCornerShape(InkTokens.Radius.m))
                                .background(if (on) ink.accentContainer else ink.surfaceRaised)
                                .then(if (on) Modifier else Modifier.border(1.dp, ink.outline, RoundedCornerShape(InkTokens.Radius.m)))
                                .clickable(role = Role.RadioButton, onClickLabel = label) { icon = key }
                                .semantics {
                                    contentDescription = label
                                    selected = on
                                },
                        ) {
                            Icon(painterResource(TaskViews.iconRes(key)), contentDescription = null, tint = if (on) ink.onAccentContainer else ink.onSurface, modifier = Modifier.size(20.dp))
                        }
                    }
                }
                Text(stringResource(R.string.kb_shows), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    chips.forEach { c ->
                        Text(
                            isolate(c),
                            style = MaterialTheme.typography.labelLarge,
                            color = ink.onAccentContainer,
                            modifier = Modifier.background(ink.accentContainer, CircleShape).padding(horizontal = Spacing.s3, vertical = Spacing.s1),
                        )
                    }
                    Text(
                        stringResource(if (filter.includeDone) R.string.kb_with_done else R.string.kb_open_only),
                        style = MaterialTheme.typography.labelLarge,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.border(1.dp, ink.outline, CircleShape).padding(horizontal = Spacing.s3, vertical = Spacing.s1),
                    )
                }
            }
        },
        confirmButton = {
            InkButton(stringResource(R.string.kb_save_view), { onSave(name.trim(), icon) }, style = InkButtonStyle.Quiet, enabled = name.isNotBlank(), modifier = Modifier.testTag("confirmSaveView"))
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}
