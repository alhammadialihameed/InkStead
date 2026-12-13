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
import androidx.compose.foundation.layout.BoxWithConstraints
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
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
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
import java.time.LocalDate
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalAppLocked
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
import org.inkstead.app.knowledge.StepEdit
import org.inkstead.app.knowledge.TextPromptDialog
import org.inkstead.app.knowledge.isolate
import org.inkstead.app.knowledge.know
import org.inkstead.app.lumen.library.LumenLibraryLook
import org.inkstead.app.lumen.tasks.LumenQuickAdd
import org.inkstead.app.lumen.tasks.openFromSources
import org.inkstead.app.lumen.tasks.LumenTaskGroupRow
import org.inkstead.app.lumen.tasks.LumenTaskRow
import org.inkstead.app.lumen.tasks.LumenTaskSort
import org.inkstead.app.lumen.tasks.LumenTasksEmpty
import org.inkstead.app.lumen.tasks.LumenTasksHead
import org.inkstead.app.lumen.tasks.TaskPreview
import org.inkstead.app.lumen.tasks.TaskShortcut
import org.inkstead.app.lumen.tasks.taskShortcuts
import org.inkstead.app.lumen.tasks.taskWeek
import org.inkstead.app.lumen.tasks.TaskListBar
import org.inkstead.app.lumen.tasks.TaskListChips
import org.inkstead.app.lumen.tasks.TaskNotice
import org.inkstead.app.lumen.tasks.TaskScope
import org.inkstead.app.lumen.tasks.label
import org.inkstead.inkdesign.LumenPredictiveBackPane
import androidx.compose.runtime.saveable.Saver
import org.inkstead.app.lumen.tasks.TaskSummary
import org.inkstead.app.lumen.tasks.TaskTiles
import org.inkstead.app.lumen.tasks.rememberTask
import org.inkstead.app.lumen.tasks.taskSource
import org.inkstead.app.lumen.tasks.visibleTask
import org.inkstead.app.ui.FabClearance
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.LocalNewAsFab
import org.inkstead.app.ui.NewFab
import org.inkstead.app.ui.NewFabItem
import org.inkstead.app.ui.Place
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkFilterChip
import org.inkstead.inkdesign.InkFilterMenuChip
import org.inkstead.inkdesign.InkFilterValue
import org.inkstead.inkdesign.InkTextField

/**
 * The Tasks overview (LRN-01, flow 9): every open task in the library, from notes, todo.txt and
 * notebooks, grouped by date. Filter chips with menus (source, folder, tag, priority) narrow it;
 * a filtered list can be saved as a view, which then sits under Tasks in the sidebar
 * ([sidebarViews]) or on the phone overview. Tapping the task opens its inspector,
 * the box checks it off (with Undo), the date opens the date and reminder picker at the line.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun TasksScreen(repository: InkRepository, onOpenPath: (String, Int?) -> Unit, modifier: Modifier = Modifier, sidebarViews: Boolean = true) {
    val lumen = LocalAppSettings.current?.lumen?.tasks == true
    if (lumen && LocalAppLocked.current) return
    key(lumen, if (lumen) repository.libraryRoot else null, if (lumen) repository.librarySwitches else 0,
        if (lumen) repository.encryptionRevision else 0) {
        TasksContent(repository, onOpenPath, modifier, sidebarViews, lumen)
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TasksContent(
    repository: InkRepository,
    onOpenPath: (String, Int?) -> Unit,
    modifier: Modifier,
    sidebarViews: Boolean,
    lumen: Boolean,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    val settings = remember { KnowledgeSettings.forApp(context) }
    val snackbar = remember { SnackbarHostState() }
    LaunchedEffect(Unit) { TaskViews.load(context) }
    val view = TaskViews.view(TaskViews.current)
    val phone = lumen && org.inkstead.app.ui.currentWidthClass().isCompact
    val filterSaver = remember {
        Saver<TaskFilter, String>(
            save = { TaskGroups.encode(listOf(TaskGroups.SavedView("", it))) },
            restore = { TaskGroups.decode(it).singleOrNull()?.filter },
        )
    }
    var filter by if (lumen) rememberSaveable(stateSaver = filterSaver) { mutableStateOf(view?.filter ?: TaskFilter()) }
        else remember { mutableStateOf(view?.filter ?: TaskFilter()) }
    var sources by if (lumen) rememberSaveable { mutableStateOf(view?.sources.orEmpty()) }
        else remember { mutableStateOf(view?.sources.orEmpty()) }
    var activeKey by rememberSaveable { mutableStateOf(view?.scope.takeIf { lumen }) }
    val selection = remember(activeKey) { TaskScope.from(activeKey) }
    val summary = selection.summary
    val activeShortcut = selection.shortcut
    var inList by rememberSaveable { mutableStateOf(TaskViews.current != null) }
    var file by rememberSaveable { mutableStateOf<String?>(null) }
    var savedName by rememberSaveable { mutableStateOf(TaskViews.current) }
    val overview = phone && !inList
    val todo = settings[KnowledgeSettings.TODO_PATH]
    val calendar = settings[KnowledgeSettings.CALENDAR_PATH]
    val listState = rememberLazyListState()
    val overviewState = rememberLazyListState()
    val version = if (lumen) repository.revision else 0
    var everything by remember(version) { mutableStateOf<List<TaskItem>?>(null) }
    var loadFailed by remember(version) { mutableStateOf(false) }
    var revision by remember { mutableIntStateOf(0) }
    var picking by remember(version) { mutableStateOf<Pair<TaskItem, IntRect?>?>(null) }
    // Flow 9, Main: "Correct" under "Read as" for a handwritten task.
    var correcting by remember(version) { mutableStateOf<TaskItem?>(null) }
    // T2 (Ali 2026-11-27): a tap on a task opens the inspector (side panel on tablets, sheet on phones).
    var inspecting by if (lumen) rememberSaveable { mutableStateOf<String?>(null) }
        else remember { mutableStateOf<String?>(null) }
    var savingStep by remember { mutableStateOf(false) }
    var stepWarning by remember(inspecting) { mutableStateOf<Int?>(null) }
    var includeCompleted by rememberSaveable { mutableStateOf(false) }
    var adding by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var renaming by remember { mutableStateOf(false) }
    var byPriority by if (lumen) rememberSaveable { mutableStateOf(false) } else remember { mutableStateOf(false) }
    // Flow 9: Later and No date start folded.
    var folded by remember { mutableStateOf(if (lumen && inList) emptySet() else setOf(TaskGroup.Later, TaskGroup.NoDate)) }
    fun canNotify(): Boolean = Reminders.notificationsOn(context) && (!lumen ||
        context.getSystemService(android.app.NotificationManager::class.java)
            ?.getNotificationChannel(Reminders.CHANNEL)?.importance != android.app.NotificationManager.IMPORTANCE_NONE)
    var notificationsOn by remember { mutableStateOf(canNotify()) }
    var bannerClosed by if (lumen) rememberSaveable { mutableStateOf(false) } else remember { mutableStateOf(false) }
    val today = LocalDate.now()

    fun openView(next: TaskGroups.SavedView?) {
        savedName = next?.name
        TaskViews.current = savedName
        filter = next?.filter ?: TaskFilter(includeDone = if (lumen) includeCompleted else filter.includeDone)
        sources = next?.sources.orEmpty()
        activeKey = next?.scope.takeIf { lumen }
        file = null
        inList = next != null
        if (lumen) {
            folded = emptySet()
            listState.requestScrollToItem(0)
        }
    }

    // The sidebar lives outside this screen. A restored instance can arrive before it loads.
    var lastReset by remember { mutableIntStateOf(TaskViews.resets) }
    LaunchedEffect(TaskViews.current, TaskViews.resets, TaskViews.saved) {
        when {
            lastReset != TaskViews.resets -> {
                lastReset = TaskViews.resets
                openView(null)
            }
            lumen && TaskViews.current == null && savedName != null -> TaskViews.current = TaskViews.view(savedName)?.name
            view != null && (savedName != view.name || filter != view.filter || sources != view.sources) -> openView(view)
        }
    }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, e -> if (e == Lifecycle.Event.ON_RESUME) notificationsOn = canNotify() }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    val includeDone = lumen || filter.includeDone
    LaunchedEffect(includeDone, revision, repository.revision) {
        loadFailed = false
        val all = try {
            repository.know { tasks(TaskFilter(includeDone = includeDone)) }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            if (lumen) {
                if (version == repository.revision) {
                    loadFailed = true
                    everything = null
                    TaskViews.update(null)
                }
                return@LaunchedEffect
            }
            emptyList()
        }
        if (lumen && version != repository.revision) return@LaunchedEffect
        everything = all
        TaskViews.update(if (lumen) all.filterNot { it.done } else all)
    }
    val all = everything
    val candidates = remember(lumen, all, filter, sources) {
        val both = filter.copy(includeDone = true)
        when {
            !lumen -> null
            !TaskFilters.active(filter, sources) -> all
            else -> all?.filter { TaskFilters.matches(it, both, sources) }
        }
    }
    val filtered = TaskFilters.active(filter, sources)
    val open = remember(all) { all.orEmpty().filterNot { it.done } }
    val shown = remember(lumen, all, candidates, selection, filter, sources, today, overview) {
        when {
            !lumen -> all?.filter { TaskFilters.matches(it, filter, sources) }
            overview -> if (all != null) open else null
            else -> candidates?.filter { selection.includes(it, today, filter.includeDone) }
        }
    }
    val groups = remember(overview, file, shown, today, byPriority) {
        if (overview || file != null) emptyList() else TaskGroups.group(shown.orEmpty(), today, byPriority)
    }
    val counts = remember(shown) { taskHeaderCounts(shown) }
    val locale = androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
    var weekCount by remember(version, calendar, today, locale) { mutableStateOf<Int?>(null) }
    LaunchedEffect(overview, version, calendar, today, locale, all != null) {
        if (!overview || all == null) return@LaunchedEffect
        val days = taskWeek(today, locale, emptyList()).keys
        weekCount = try {
            repository.know { calendarDays(calendar, days.first().toString(), days.last().toString()).sumOf { it.items.size } }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            null
        }
    }
    val muted = !notificationsOn && !bannerClosed && settings.bool(KnowledgeSettings.REMIND_HERE)
    var pending by remember(version, muted, overview, file) { mutableStateOf(false) }
    LaunchedEffect(muted, open, overview, file, version) {
        if (!lumen || overview || file != null || !muted || open.isEmpty()) return@LaunchedEffect
        // Only the core knows about automatic due reminders and the reminder time zone.
        while (true) {
            val next = try {
                repository.know { reminders(System.currentTimeMillis(), 1).firstOrNull()?.fireAtMs }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                null
            }
            pending = next != null
            if (next == null) break
            kotlinx.coroutines.delay((next - System.currentTimeMillis()).coerceAtLeast(0L) + 1L)
        }
    }
    val checkedOff = stringResource(R.string.kb_checked_off)
    val undo = stringResource(R.string.undo)
    val failed = stringResource(R.string.kb_action_failed)

    // Any change by hand leaves the saved view.
    fun change(f: TaskFilter = filter, s: List<String> = sources) {
        savedName = null
        if (f.includeDone != filter.includeDone) activeKey = null
        includeCompleted = f.includeDone
        filter = f
        sources = s
        TaskViews.current = null
    }

    fun saveStep(task: TaskItem, expected: String, action: StepEdit) {
        if (savingStep) return
        savingStep = true
        stepWarning = null
        val generation = repository.librarySwitches
        val lock = repository.encryptionRevision
        // Keep the write alive through the document notification that invalidates the inspector.
        scope.launch {
            try {
                repository.know {
                    check(generation == repository.librarySwitches && lock == repository.encryptionRevision)
                    editTaskStep(task.path, task.id, expected, action)
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (failure: Exception) {
                val message = stepFailure(failure)
                if (inspecting == task.id) stepWarning = message
                scope.launch { snackbar.showSnackbar(uiResources.getString(message)) }
            } finally {
                savingStep = false
                if (generation == repository.librarySwitches && lock == repository.encryptionRevision) {
                    repository.changed()
                }
            }
        }
    }

    fun setDone(task: TaskItem, done: Boolean) {
        val write = TaskWrite(repository.library, task) { Reminders.reschedule(context) }
        scope.launch {
            val ok = runCatching { write.save(done) }.isSuccess
            repository.changed()
            revision++
            if (!ok) {
                snackbar.showSnackbar(failed)
                return@launch
            }
            if (done && snackbar.showSnackbar(checkedOff, undo, duration = SnackbarDuration.Short) == SnackbarResult.ActionPerformed) {
                write.undo(reload = {
                    repository.changed()
                    revision++
                }) { snackbar.showSnackbar(failed) }
            }
        }
    }

    fun setFields(task: TaskItem, fields: TaskFields, message: String? = null) {
        if (!lumen && fields.reminder != null && fields.reminder != task.reminder) BellRing.task = task.id
        scope.launch {
            val ok = runCatching { repository.setTaskFields(task, fields) }.isSuccess
            repository.changed()
            revision++
            if (fields.reminder != null) Reminders.onReminderAdded(context, repository) else Reminders.reschedule(context)
            if (!ok) snackbar.showSnackbar(failed) else if (message != null) snackbar.showSnackbar(message)
        }
    }

    fun addTask(line: String, reminder: Boolean, done: (Boolean) -> Unit) {
        val path = settings[KnowledgeSettings.TODO_PATH]
        scope.launch {
            val saved = runCatching { repository.know { todoAdd(path, line) } }.isSuccess
            done(saved)
            if (!saved) {
                snackbar.showSnackbar(failed)
                return@launch
            }
            if (reminder) Reminders.onReminderAdded(context, repository)
            repository.changed()
            revision++
        }
    }

    fun select(next: TaskScope) {
        activeKey = next.key
        if (filter.includeDone) {
            filter = filter.copy(includeDone = false)
            includeCompleted = false
        }
        inList = true
        savedName = null
        TaskViews.current = null
        folded = emptySet()
        listState.requestScrollToItem(0)
    }

    fun deleteView() {
        TaskViews.store(context, TaskViews.saved.filter { it.name != view?.name })
        openView(null)
    }

    @Composable
    fun Header() {
        if (!phone) {
            TasksHead(
                lumen = lumen,
                open = counts?.open ?: 0,
                sourceCount = if (lumen) counts?.sources ?: 0 else open.map { it.path }.distinct().size,
                reading = lumen && counts == null,
                failed = lumen && loadFailed,
                filtered = filtered,
                view = view,
                sidebarViews = sidebarViews,
                onSave = { saving = true },
                onRename = { renaming = true },
                onDelete = ::deleteView,
                onOpenView = ::openView,
                onAdd = { adding = true },
            )
        }
        if (candidates != null) {
            if (phone) {
                val current = if (activeKey == null && !filter.includeDone) TaskScope(TaskSummary.All) else selection
                TaskListChips(candidates, today, current, ::select)
            } else {
                TaskTiles(candidates, today, summary ?: TaskSummary.All.takeUnless { filter.includeDone || activeShortcut != null }, false) {
                    select(TaskScope(it))
                }
            }
        }
        if (muted && (if (lumen) pending else open.any { it.reminder != null })) {
            NotificationsOffBanner(lumen, onClose = { bannerClosed = true })
        }
        if (lumen) LumenQuickAdd(todo, (activeShortcut as? TaskShortcut.Day)?.date ?: today) { task, done ->
            addTask(task.line, task.reminder != null, done)
        }
        if (!lumen || candidates != null) FilterRow(
            lumen = lumen,
            tasks = open,
            filter = filter,
            sources = sources,
            shownCount = shown.orEmpty().count { !it.done },
            byPriority = byPriority,
            onSort = { byPriority = !byPriority },
            onSave = if (lumen && view == null) ({ saving = true }) else null,
            onChange = { f, s -> change(f, s) },
        )
    }

    val list = shown
    val inspected = visibleTask(inspecting, if (lumen) list else everything)
    LaunchedEffect(lumen, inspecting, inspected, list != null) {
        if (lumen && list != null && inspected == null) inspecting = null
    }

    @Composable
    fun TaskListContent(split: Boolean) {
        if (!lumen) Header()
        if (!lumen && list.isNullOrEmpty()) {
            if (list != null) {
                KbEmpty(
                    stringResource(if (filtered) R.string.kb_no_open_match else R.string.kb_nothing_left),
                    stringResource(if (filtered) R.string.kb_try_other_filter else R.string.kb_checkboxes_show_here),
                    action = if (filtered) stringResource(R.string.kb_clear_filters) else null,
                    onAction = { change(TaskFilter(includeDone = filter.includeDone), emptyList()) },
                )
            }
        } else {
            val margin = if (phone) 16.dp else if (lumen) LumenLibraryLook.margin() else Spacing.s6
            LazyColumn(
                Modifier.fillMaxSize().testTag("taskList"),
                state = listState,
                contentPadding = PaddingValues(start = margin, end = margin, bottom = if (!lumen && LocalNewAsFab.current) FabClearance else Spacing.s8),
            ) {
                if (lumen) item(key = "tasksHead") { Header() }
                if (loadFailed) {
                    item {
                        InkButton(stringResource(R.string.kb_try_again), { revision++ },
                            modifier = Modifier.testTag("retryTasks"))
                    }
                } else if (list != null && list.isEmpty()) {
                    item {
                        LumenTasksEmpty(filtered || summary != null || activeShortcut != null) {
                            activeKey = null
                            change(TaskFilter(), emptyList())
                        }
                    }
                }
                groups.forEach { (group, tasks) ->
                    val isFolded = group in folded
                    item(key = "h:${group.name}") {
                        GroupHeader(
                            lumen = lumen,
                            title = if (phone && groups.size == 1 && (activeShortcut != null || summary == TaskSummary.Flagged))
                                selection.label() ?: groupTitle(group) else groupTitle(group),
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
                    itemsIndexed(if (isFolded) emptyList() else tasks, key = { _, task -> task.id }) { index, task ->
                        LumenTaskGroupRow(lumen, index, tasks.size) {
                            TaskRow(
                                highlighted = split && task.id == inspected?.id,
                                lumen = lumen,
                                repository = repository,
                                revision = repository.revision,
                                task = task,
                                today = today,
                                notificationsOn = notificationsOn,
                                onToggle = { setDone(task, !task.done) },
                                onOpen = { inspecting = task.id },
                                onDate = { anchor -> picking = task to anchor },
                                onCorrect = { correcting = task },
                            )
                        }
                    }
                }
            }
        }
    }

    // The phone frame normally supplies the insets through Scaffold. A standalone place owns them.
    val standalone = phone && !org.inkstead.app.lumen.shell.LocalLumenShell.current && !LocalNewAsFab.current
    BoxWithConstraints(modifier.fillMaxSize().background(if (lumen) ink.surfaceGrouped else ink.surface)
        .then(if (standalone) Modifier.statusBarsPadding() else Modifier).testTag("tasksScreen")) {
        // Tablet-Tasks-Portrait: the inspector sits beside the list only when the list keeps its own
        // room next to it. Decided by this pane's width, not the orientation, so split screen and
        // large text get the full-page inspector with Back as well.
        val split = lumen && maxWidth >= INSPECTOR_WIDTH + LIST_MIN_WIDTH * LocalDensity.current.fontScale
        val inset = if (split && inspected != null) INSPECTOR_WIDTH else 0.dp
        // Keep the entire quick-add row reachable at every scroll position and text scale.
        // The phone board has no FAB on Tasks: tasks are added in the list's quick-add row.
        val showFab = LocalNewAsFab.current && file == null && !phone
        val reserveFab = lumen && showFab
        val body = Modifier.fillMaxSize().padding(end = inset, bottom = if (reserveFab) FabClearance else 0.dp)
        if (overview) {
            val views = TaskViews.saved
            val viewCounts = remember(views, all, today) {
                if (all != null) TaskViews.viewCounts(views, all, today) else emptyMap()
            }
            LazyColumn(body.testTag("taskOverview"), state = overviewState,
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp)) {
                item("overviewHead") {
                    val subtitle = when {
                        loadFailed -> stringResource(R.string.kb_action_failed)
                        counts == null -> stringResource(R.string.round7_reading)
                        else -> openFromSources(counts.open, counts.sources)
                    }
                    LumenTasksHead(subtitle) {
                        KbIconButton(R.drawable.ic_search, stringResource(R.string.search), tag = "tasksSearch") { KnowledgeNav.go(Place.Search) }
                        if (!showFab && !phone && !org.inkstead.app.ui.LocalNewInRail.current) {
                            KbIconButton(R.drawable.ic_plus, stringResource(R.string.kb_new_task), tag = "newTask") { adding = true }
                        }
                    }
                }
                if (loadFailed) item("retry") {
                    InkButton(stringResource(R.string.kb_try_again), { revision++ }, modifier = Modifier.testTag("retryTasks"))
                }
                if (all != null) {
                    item("tiles") { TaskTiles(all, today, null, true) { select(TaskScope(it)) } }
                    taskShortcuts(views, viewCounts, TaskViews::iconRes, todo, calendar,
                        open.count { it.path == todo }, weekCount, open.count(TaskShortcut.Reminders::includes),
                        onView = ::openView, onTodo = { file = "todo"; inList = true },
                        onCalendar = { file = "calendar"; inList = true },
                        onReminders = { select(TaskScope(shortcut = TaskShortcut.Reminders)) })
                }
            }
        } else {
            val detail = phone || file != null
            val back = { openView(null) }
            if (!detail) {
                Column(body) { TaskListContent(split) }
            } else {
                LumenPredictiveBackPane(
                    enabled = inspecting == null && picking == null && !adding && !saving && !renaming,
                    onBack = back, modifier = body, key = file ?: activeKey,
                ) {
                    Column(Modifier.fillMaxSize()) {
                        val subtitle = when {
                            file == "todo" -> isolate(todo)
                            file == "calendar" -> isolate(calendar)
                            view != null -> view.name
                            loadFailed -> stringResource(R.string.kb_action_failed)
                            counts == null -> stringResource(R.string.round7_reading)
                            LocalDensity.current.fontScale > 1.4f -> null
                            else -> openFromSources(counts.open, counts.sources)
                        }
                        TaskListBar(subtitle, back, { KnowledgeNav.go(Place.Search) }) {
                            if (view != null) ViewOptions({ renaming = true }, ::deleteView)
                        }
                        when (file) {
                            "todo" -> TodoTxtScreen(repository, todo, null, onOpenPath)
                            "calendar" -> CalendarTxtScreen(repository, calendar, null)
                            else -> TaskListContent(split)
                        }
                    }
                }
            }
        }
        if (showFab) {
            Box(Modifier.fillMaxSize().padding(end = inset)) {
                NewFab(listOf(NewFabItem(R.drawable.ic_plus, stringResource(R.string.kb_new_task), "newTask") { adding = true }))
            }
        }
        // The tablet rail's FAB on Tasks asks for a new task (T5).
        val railAsks = TaskNewRequests.count
        val seenAsks = remember { railAsks }
        LaunchedEffect(railAsks) { if (railAsks > seenAsks) adding = true }
        if (inspected != null) {
            TaskInspector(
                repository = repository,
                task = inspected,
                today = today,
                wide = if (lumen) split else !org.inkstead.app.ui.currentWidthClass().isCompact,
                onClose = { inspecting = null },
                onToggle = { setDone(inspected, !inspected.done) },
                onDate = { picking = inspected to null },
                onPriority = { priority ->
                    setFields(
                        inspected,
                        TaskFields(inspected.due, inspected.scheduled, inspected.start, inspected.recurrence, inspected.reminder, priority),
                    )
                },
                onCorrect = { correcting = inspected },
                onOpenPath = onOpenPath,
                steps = {
                    if (lumen && inspected.source == "markdown") {
                        TaskStepEditor(repository, inspected, savingStep, stepWarning) { expected, action ->
                            saveStep(inspected, expected, action)
                        }
                    }
                },
                modifier = Modifier.align(Alignment.TopEnd).then(if (split) Modifier.width(inset) else Modifier),
            )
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
            lumen = lumen,
            onAdd = { line, reminder, done ->
                if (!lumen) adding = false
                addTask(line, reminder) { saved ->
                    done(saved)
                    if (saved && lumen) {
                        adding = false
                        if (overview) select(TaskScope(TaskSummary.All))
                    }
                }
            },
        )
    }
    if (saving) {
        SaveViewDialog(
            filter = filter,
            sources = sources,
            scopeLabel = if (lumen) selection.label() ?: stringResource(R.string.kb_all_tasks) else null,
            onDismiss = { saving = false },
            onSave = { name, icon ->
                saving = false
                TaskViews.store(context, TaskViews.saved.filter { it.name != name } + TaskGroups.SavedView(name, filter, sources, icon, activeKey))
                savedName = name
                TaskViews.current = name
                scope.launch {
                    snackbar.showSnackbar(uiResources.getString(if (sidebarViews) R.string.kb_view_saved_sidebar else R.string.kb_view_saved_menu, name))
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
                    savedName = n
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
    lumen: Boolean,
    open: Int,
    sourceCount: Int,
    reading: Boolean,
    failed: Boolean,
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
    val context = LocalContext.current
    val subtitle = when {
        failed -> stringResource(R.string.kb_action_failed)
        reading -> stringResource(R.string.round7_reading)
        lumen -> openFromSources(open, sourceCount)
        view != null -> stringResource(R.string.kb_saved_view_open, open)
        filtered -> stringResource(R.string.kb_open_filtered, open)
        else -> stringResource(R.string.kb_open_from_sources, open, sourceCount)
    }
    val actions: @Composable () -> Unit = {
        // T4 (Ali 2026-11-27): one Views menu on both devices: All tasks, the saved views, todo.txt and calendar.txt.
        run {
            var menu by remember { mutableStateOf(false) }
            val kbSettings = remember { org.inkstead.app.knowledge.KnowledgeSettings.forApp(context) }
            Box {
                if (lumen && view == null) {
                    KbIconButton(R.drawable.ic_bookmark, stringResource(R.string.kb_views), tag = "savedViews") { menu = true }
                } else BarButton(view?.name ?: stringResource(R.string.kb_views), R.drawable.ic_bookmark, prominent = false, tag = "savedViews") { menu = true }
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
                    HorizontalDivider(color = ink.outline)
                    DropdownMenuItem(
                        text = { Text("todo.txt") },
                        leadingIcon = { Icon(painterResource(R.drawable.ic_kb_checklist), contentDescription = null) },
                        onClick = {
                            menu = false
                            org.inkstead.app.knowledge.KnowledgeNav.openDoc(
                                org.inkstead.app.ui.OpenDoc.Knowledge(org.inkstead.app.knowledge.KnowledgeRoutes.TODO, kbSettings[org.inkstead.app.knowledge.KnowledgeSettings.TODO_PATH]),
                            )
                        },
                        modifier = Modifier.testTag("viewsTodo"),
                    )
                    DropdownMenuItem(
                        text = { Text("calendar.txt") },
                        leadingIcon = { Icon(painterResource(R.drawable.ic_kb_calendar), contentDescription = null) },
                        onClick = {
                            menu = false
                            org.inkstead.app.knowledge.KnowledgeNav.openDoc(
                                org.inkstead.app.ui.OpenDoc.Knowledge(org.inkstead.app.knowledge.KnowledgeRoutes.CALENDAR, kbSettings[org.inkstead.app.knowledge.KnowledgeSettings.CALENDAR_PATH]),
                            )
                        },
                        modifier = Modifier.testTag("viewsCalendar"),
                    )
                }
            }
        }
        if (filtered && view == null) {
            BarButton(stringResource(R.string.kb_save_view), R.drawable.ic_bookmark, prominent = false, tag = "saveView", onClick = onSave)
        }
        if (view != null) ViewOptions(onRename, onDelete)
        if (lumen) {
            KbIconButton(R.drawable.ic_search, stringResource(R.string.search), tag = "tasksSearch") { KnowledgeNav.go(Place.Search) }
        } else Box(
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
        // #312: on the phone New task is the FAB (P3 A); on a tablet the rail's FAB (T5).
        if (!LocalNewAsFab.current && !org.inkstead.app.ui.LocalNewInRail.current) {
            if (lumen) KbIconButton(R.drawable.ic_plus, stringResource(R.string.kb_new_task), tag = "newTask", onClick = onAdd)
            else BarButton(stringResource(R.string.kb_new_task), R.drawable.ic_plus, prominent = true, tag = "newTask", onClick = onAdd)
        }
    }
    if (lumen) {
        LumenTasksHead(if (failed || reading) subtitle else null, actions)
    } else {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth().background(ink.surface).padding(horizontal = Spacing.s6, vertical = Spacing.s2),
        ) {
            Text(subtitle, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.weight(1f).testTag("tasksSubtitle"))
            actions()
        }
    }
}

@Composable
private fun ViewOptions(onRename: () -> Unit, onDelete: () -> Unit) {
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

/** Notify A3: reminders cannot ring; the way to the app's notification settings. */
@Composable
private fun NotificationsOffBanner(lumen: Boolean, onClose: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val openSettings: () -> Unit = {
        runCatching {
            val intent = if (lumen && Reminders.notificationsOn(context)) {
                Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_CHANNEL_ID, Reminders.CHANNEL)
            } else Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            context.startActivity(intent.putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }
    if (lumen) {
        TaskNotice(openSettings, onClose)
        return
    }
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
        BarButton(stringResource(R.string.kb_open_settings), null, prominent = false, tag = "openNotificationSettings", onClick = openSettings)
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
    lumen: Boolean,
    tasks: List<TaskItem>,
    filter: TaskFilter,
    sources: List<String>,
    shownCount: Int,
    byPriority: Boolean,
    onSort: () -> Unit,
    onSave: (() -> Unit)?,
    onChange: (TaskFilter, List<String>) -> Unit,
) {
    val ink = LocalInkColors.current
    val res = LocalContext.current.resources
    val filtered = TaskFilters.active(filter, sources)
    var expanded by rememberSaveable { mutableStateOf(false) }
    val compact = lumen && org.inkstead.app.ui.currentWidthClass().isCompact
    val chips: @Composable () -> Unit = {
        val sourceNames = mapOf("notebook" to stringResource(R.string.kb_source_notebooks), "markdown" to stringResource(R.string.kb_source_markdown), "todotxt" to stringResource(R.string.kb_source_todo))
        InkFilterMenuChip(
            name = stringResource(R.string.kb_all_sources),
            values = (TaskFilters.sources.map { s -> MenuItem(sourceNames.getValue(s), s in sources, tasks.count { it.source == s }) }).map { InkFilterValue(it.label, it.count.toString(), it.on) },
            onToggle = { i -> val s = TaskFilters.sources[i]; onChange(filter, if (s in sources) sources - s else sources + s) },
            onClear = { onChange(filter, emptyList()) },
            clearLabel = stringResource(R.string.kb_remove_filter),
            shown = TaskFilters.chipLabel(sources.map { sourceNames.getValue(it) }, stringResource(R.string.kb_all_sources), { res.getString(R.string.kb_from_source, it) }, { res.getQuantityString(R.plurals.kb_n_sources, it, it) }).takeIf { sources.isNotEmpty() },
            modifier = Modifier.testTag("filterSource"),
        )
        if (lumen && !compact && !filtered) {
            InkFilterChip(stringResource(R.string.search_filters), expanded, { expanded = it },
                modifier = Modifier.testTag("taskFilters"))
        }
        if (!lumen || expanded || filtered) {
            val folderCounts = remember(tasks) { tasks.groupingBy(TaskFilters::folderOf).eachCount() }
            val folders = remember(tasks) { TaskFilters.folders(tasks) }
            InkFilterMenuChip(
                name = stringResource(R.string.kb_folder),
                values = (folders.map { f -> MenuItem(isolate(f), f in filter.folders, folderCounts[f] ?: 0) }).map { InkFilterValue(it.label, it.count.toString(), it.on) },
                onToggle = { i -> val f = folders[i]; onChange(filter.copy(folders = if (f in filter.folders) filter.folders - f else filter.folders + f), sources) },
                onClear = { onChange(filter.copy(folders = emptyList()), sources) },
                clearLabel = stringResource(R.string.kb_remove_filter),
                shown = TaskFilters.shown(stringResource(R.string.kb_folder), (folders.map { f -> MenuItem(isolate(f), f in filter.folders, folderCounts[f] ?: 0) }).filter { it.on }.map { it.label }, { n, v -> res.getString(R.string.kb_filter_shown, n, v) }, { s1, k -> res.getString(R.string.kb_filter_more, s1, k) }),
                modifier = Modifier.testTag("filterFolder"),
            )
            val tagCounts = remember(tasks) { tasks.flatMap { TaskFilters.tagKeys(it).distinct() }.groupingBy { it }.eachCount() }
            val tags = remember(tasks) { TaskFilters.tagKeys(tasks) }
            val picked = TaskFilters.pickedTags(filter)
            InkFilterMenuChip(
                name = stringResource(R.string.kb_tags_and_projects),
                values = (tags.map { k -> MenuItem(isolate(k), k in picked, tagCounts[k] ?: 0) }).map { InkFilterValue(it.label, it.count.toString(), it.on) },
                onToggle = { i -> onChange(TaskFilters.toggleTag(filter, tags[i]), sources) },
                onClear = { onChange(filter.copy(tags = emptyList(), projects = emptyList(), contexts = emptyList()), sources) },
                clearLabel = stringResource(R.string.kb_remove_filter),
                shown = TaskFilters.shown(stringResource(R.string.kb_tags_and_projects), (tags.map { k -> MenuItem(isolate(k), k in picked, tagCounts[k] ?: 0) }).filter { it.on }.map { it.label }, { n, v -> res.getString(R.string.kb_filter_shown, n, v) }, { s1, k -> res.getString(R.string.kb_filter_more, s1, k) }),
                modifier = Modifier.testTag("filterTag"),
            )
            val bandNames = mapOf(
                TaskFilters.Band.High to stringResource(R.string.kb_priority_a),
                TaskFilters.Band.Medium to stringResource(R.string.kb_priority_b),
                TaskFilters.Band.Low to stringResource(R.string.kb_priority_c),
                TaskFilters.Band.None to stringResource(R.string.kb_none),
            )
            val bands = TaskFilters.bands(filter)
            val flags = mapOf(TaskFilters.Band.High to 2, TaskFilters.Band.Medium to 3, TaskFilters.Band.Low to 4).mapValues { priorityColorOf(it.value) }
            InkFilterMenuChip(
                name = stringResource(R.string.kb_priority),
                values = (TaskFilters.Band.entries.map { b -> MenuItem(bandNames.getValue(b), b in bands, tasks.count { TaskFilters.bandOf(it.priority) == b }, flags[b]) }).map { InkFilterValue(it.label, it.count.toString(), it.on) },
                onToggle = { i -> onChange(TaskFilters.toggle(filter, TaskFilters.Band.entries[i]), sources) },
                onClear = { onChange(filter.copy(priorities = emptyList()), sources) },
                clearLabel = stringResource(R.string.kb_remove_filter),
                shown = TaskFilters.shown(stringResource(R.string.kb_priority), (TaskFilters.Band.entries.map { b -> MenuItem(bandNames.getValue(b), b in bands, tasks.count { TaskFilters.bandOf(it.priority) == b }, flags[b]) }).filter { it.on }.map { it.label }, { n, v -> res.getString(R.string.kb_filter_shown, n, v) }, { s1, k -> res.getString(R.string.kb_filter_more, s1, k) }),
                modifier = Modifier.testTag("filterPriority"),
            )
        }
        if (lumen) {
            InkFilterChip(
                stringResource(R.string.kb_show_done), filter.includeDone,
                { onChange(filter.copy(includeDone = it), sources) },
                modifier = Modifier.testTag("showDone"),
            )
        } else {
            KbChip(stringResource(R.string.kb_show_done), selected = filter.includeDone, tag = "showDone") { onChange(filter.copy(includeDone = !filter.includeDone), sources) }
        }
    }
    val controls: @Composable () -> Unit = {
        if (filtered) {
            InkButton(stringResource(R.string.kb_clear), { onChange(TaskFilter(includeDone = filter.includeDone), emptyList()) }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("clearFilters"))
            Text(
                stringResource(R.string.kb_n_of_m, shownCount, tasks.size),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                maxLines = 1,
                modifier = Modifier.testTag("filterCount"),
            )
        } else if (lumen && org.inkstead.app.ui.currentWidthClass().isCompact) {
            LumenTaskSort(byPriority, onSort)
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
    if (lumen) {
        // Wrap whole chips, including the sort control, instead of leaving half a label at the edge.
        FlowRow(
            modifier = Modifier.fillMaxWidth().padding(bottom = Spacing.s2),
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            InkFilterChip(stringResource(R.string.lumen_tasks_sources), expanded, { expanded = it },
                modifier = Modifier.testTag("taskFilters"), soft = true)
            LumenTaskSort(byPriority, onSort)
            if (onSave != null) InkButton(stringResource(R.string.kb_save_view), onSave,
                style = InkButtonStyle.Quiet, modifier = Modifier.testTag("saveView"), icon = painterResource(R.drawable.ic_bookmark))
            if (expanded) chips()
            if (filtered) controls()
        }
    } else {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth().padding(start = Spacing.s6, end = Spacing.s4, bottom = Spacing.s2),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier.weight(1f).horizontalScroll(rememberScrollState()),
            ) { chips() }
            controls()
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
        Text(text, style = MaterialTheme.typography.labelLarge, color = color, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
    }
}

/** A group's head: the fold chevron, the name (Overdue in red), the count, and its action. */
@Composable
private fun GroupHeader(lumen: Boolean, title: String, count: Int, folded: Boolean, accent: Color?, onToggle: () -> Unit, trailing: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val state = stringResource(if (folded) R.string.kb_folded else R.string.kb_unfolded)
    if (lumen) {
        org.inkstead.app.lumen.tasks.TaskListHeading(title, count, state, folded, accent, onToggle, trailing)
        return
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().background(if (lumen) ink.surfaceGrouped else ink.surface).padding(top = Spacing.s2),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier
                .heightIn(min = if (lumen) InkTokens.Size.hitTarget else 36.dp)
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
            Text(title, style = if (lumen) MaterialTheme.typography.titleMedium else MaterialTheme.typography.titleSmall, color = accent ?: ink.onSurface)
            Text(count.toString(), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        }
        Box(Modifier.weight(1f))
        trailing()
    }
}

/** One choice of a filter menu: its name, whether it is ticked, its open count and flag. */
private class MenuItem(val label: String, val on: Boolean, val count: Int, val flag: Color? = null)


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
    lumen: Boolean = false,
    highlighted: Boolean = false,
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
    val summary: @Composable (Modifier) -> Unit = { summaryModifier ->
        Column(summaryModifier.padding(vertical = Spacing.s2)) {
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
                val where = whereLabel(task, crop, lumen)
                Text(
                    if (ink2 != null && task.text.isNotEmpty()) stringResource(R.string.kb_read_as, isolate(task.text)) + " · " + where else where,
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    maxLines = if (lumen) 2 else 1,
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
                            .then(if (lumen) Modifier.heightIn(min = InkTokens.Size.hitTarget).widthIn(min = InkTokens.Size.hitTarget) else Modifier)
                            .padding(horizontal = Spacing.s1, vertical = 2.dp)
                            .testTag("taskCorrect"),
                    )
                }
            }
        }
    }
    if (lumen) {
        LumenTaskRow(task, today, notificationsOn, onToggle, onOpen, onDate, summary, highlighted)
        return
    }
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
        summary(Modifier.weight(1f))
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
internal fun priorityName(priority: Int): String? = when (TaskFilters.bandOf(priority)) {
    TaskFilters.Band.High -> stringResource(R.string.kb_priority_named, stringResource(R.string.kb_priority_a))
    TaskFilters.Band.Medium -> stringResource(R.string.kb_priority_named, stringResource(R.string.kb_priority_b))
    TaskFilters.Band.Low -> stringResource(R.string.kb_priority_named, stringResource(R.string.kb_priority_c))
    TaskFilters.Band.None -> null
}

/** "Every week", "Every 2 weeks"; a rule the picker cannot read as it is written. */
@Composable
internal fun repeatLabel(source: String, rule: String): String {
    val kind = if (source == "todotxt") TaskPickerModel.Kind.Todo else TaskPickerModel.Kind.Markdown
    val parsed = TaskPickerModel.parseRule(kind, rule) ?: return rule.replaceFirstChar { it.titlecase() }
    return pluralStringResource(unitPlural(parsed.second), parsed.first, parsed.first)
}

/**
 * Where a task lives, as Main writes it: "School · The pendulum, line 19", "todo.txt, line 2",
 * "School · Physics lab, p. 48".
 */
@Composable
internal fun whereLabel(task: TaskItem, crop: TaskInk.Crop?, lumen: Boolean): String {
    val folder = TaskDisplay.folderName(task.path)
    val name = TaskDisplay.fileName(task.path)
    val place = when {
        task.source == "notebook" -> crop?.page?.let { stringResource(R.string.kb_file_page, isolate(name), it) } ?: isolate(name)
        else -> stringResource(R.string.kb_file_line, isolate(name), TaskDisplay.lineNumber(task.line))
    }
    if (lumen) return taskSource(place, folder)
    return if (folder.isNotEmpty()) isolate(folder) + " · " + place else place
}

@Composable
private fun Label(icon: Int, text: String?, color: Color, iconModifier: Modifier = Modifier, iconColor: Color = color) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Icon(painterResource(icon), contentDescription = null, tint = iconColor, modifier = iconModifier.size(14.dp))
        if (text != null) Text(text, style = MaterialTheme.typography.labelMedium, color = color, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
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
    val uiResources = androidx.compose.ui.platform.LocalResources.current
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
                runCatching { TextFiles.textOrNull(repository, task.path)?.split('\n')?.getOrNull(task.line)?.removeSuffix("\r") }.getOrNull()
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
                day == null -> uiResources.getString(R.string.kb_no_date)
                time != null -> uiResources.getString(R.string.kb_date_reminder_at, TaskDisplay.due(context, day), TaskDates.clock(time))
                else -> TaskDisplay.due(context, day)
            }
            onDone(fields, uiResources.getString(R.string.kb_saved_in, summary, name))
        },
    )
}

/** "New task" (flow 9): it goes to todo.txt; tasks in notes are written as checkboxes there. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun NewTaskDialog(lumen: Boolean, onDismiss: () -> Unit, onAdd: (String, Boolean, (Boolean) -> Unit) -> Unit) {
    val ink = LocalInkColors.current
    var text by remember { mutableStateOf("") }
    val today = LocalDate.now()
    var due by remember { mutableStateOf<LocalDate?>(today) }
    val task = if (lumen) rememberTask(text, due) else null
    var saving by remember { mutableStateOf(false) }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.kb_new_task)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                InkTextField(text, { text = it }, stringResource(R.string.kb_task), enabled = !saving, modifier = Modifier.fillMaxWidth().testTag("newTaskText"), placeholder = stringResource(R.string.kb_what_needs_doing))
                if (lumen && text.isNotBlank()) TaskPreview(task)
                if (task?.inferred != true) FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    KbChip(stringResource(R.string.kb_today), selected = due == today) { due = today }
                    KbChip(stringResource(R.string.kb_tomorrow), selected = due == today.plusDays(1)) { due = today.plusDays(1) }
                    KbChip(stringResource(R.string.kb_no_date), selected = due == null) { due = null }
                }
                Text(stringResource(R.string.kb_new_task_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.widthIn(max = 360.dp))
            }
        },
        confirmButton = {
            InkButton(stringResource(R.string.kb_add_task), {
                saving = true
                val line = task?.line ?: (text.trim() + (due?.let { " due:$it" } ?: ""))
                onAdd(line, task?.reminder != null) { saving = false }
            }, style = InkButtonStyle.Quiet, enabled = !saving && text.isNotBlank() && (!lumen || task?.conflict == false), modifier = Modifier.testTag("addTask"))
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
private fun SaveViewDialog(filter: TaskFilter, sources: List<String>, scopeLabel: String?, onDismiss: () -> Unit, onSave: (String, String) -> Unit) {
    val ink = LocalInkColors.current
    val sourceNames = mapOf("notebook" to stringResource(R.string.kb_source_notebooks), "markdown" to stringResource(R.string.kb_source_markdown), "todotxt" to stringResource(R.string.kb_source_todo))
    val bandNames = mapOf(
        TaskFilters.Band.High to stringResource(R.string.kb_priority_a),
        TaskFilters.Band.Medium to stringResource(R.string.kb_priority_b),
        TaskFilters.Band.Low to stringResource(R.string.kb_priority_c),
        TaskFilters.Band.None to stringResource(R.string.kb_none),
    )
    val chips = listOfNotNull(scopeLabel) + sources.map { stringResource(R.string.kb_from_source, sourceNames.getValue(it)) } + filter.folders + TaskFilters.pickedTags(filter) +
        TaskFilters.bands(filter).map { stringResource(R.string.kb_priority_named, bandNames.getValue(it)) }
    var name by remember { mutableStateOf(chips.joinToString(", ")) }
    var icon by remember { mutableStateOf(TaskGroups.ICONS[0]) }
    val iconNames = listOf(R.string.kb_icon_bookmark, R.string.kb_icon_flag, R.string.kb_icon_pen, R.string.kb_icon_home, R.string.kb_icon_book)
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.kb_save_view)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                InkTextField(name, { name = it }, stringResource(R.string.kb_view_name), modifier = Modifier.fillMaxWidth().testTag("viewName"))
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

/** New task from outside the screen: the tablet rail's FAB on Tasks (T5). */
object TaskNewRequests {
    var count by androidx.compose.runtime.mutableIntStateOf(0)
        private set

    fun request() {
        count++
    }
}

internal data class TaskHeaderCounts(val open: Int, val sources: Int)

internal fun taskHeaderCounts(shown: List<TaskItem>?): TaskHeaderCounts? {
    val open = shown?.filterNot { it.done } ?: return null
    return TaskHeaderCounts(open.size, open.distinctBy { it.path }.size)
}

/** The side inspector's width on wide panes (Tablet-Tasks board). */
private val INSPECTOR_WIDTH = 360.dp

/** The narrowest list kept beside the inspector at 100 % text; it grows with the font scale. */
private val LIST_MIN_WIDTH = 480.dp
