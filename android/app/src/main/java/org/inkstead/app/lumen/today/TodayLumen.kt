// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.today

import android.Manifest
import android.text.format.DateFormat
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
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
import androidx.compose.ui.layout.LastBaseline
import androidx.compose.ui.layout.Measured
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.WeekFields
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.LumenRoll
import org.inkstead.app.design.inkToastHold
import org.inkstead.app.design.lumenReveal
import org.inkstead.app.design.lumenStrike
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.AgendaItem
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.TaskFilter
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.knowledge.TodayCalendarEvents
import org.inkstead.app.knowledge.TodayScreen
import org.inkstead.app.knowledge.know
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.lumen.shell.lumenLargeTitle
import org.inkstead.app.planner.CalendarEvents
import org.inkstead.app.planner.PlannerEvent
import org.inkstead.app.tasks.MonthGrid
import org.inkstead.app.tasks.Reminders
import org.inkstead.app.tasks.TaskGroups
import org.inkstead.app.tasks.setTaskDone
import org.inkstead.app.ui.FabClearance
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.LocalNewAsFab
import org.inkstead.app.ui.NewFab
import org.inkstead.app.ui.NewFabItem
import org.inkstead.app.ui.isolate
import org.inkstead.app.ui.sync.relativeTime
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckbox
import org.inkstead.inkdesign.InkEmptyState
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenCanvas
import org.inkstead.inkdesign.LumenCard
import org.inkstead.inkdesign.LumenGlow
import org.inkstead.inkdesign.LumenToastStack
import org.inkstead.inkdesign.LumenToastState

/**
 * Where Today is routed: the Lumen Today when its flag is on (Settings › Developer or the debug `lumen.all` extra),
 * otherwise the Today screen as it was. The old screen stays untouched behind the switch.
 */
@Composable
fun TodayPlace(repository: InkRepository, onOpenPath: (String, Int?) -> Unit, modifier: Modifier = Modifier) {
    if (LocalAppSettings.current?.lumen?.today == true) {
        TodayLumen(repository, onOpenPath, modifier)
    } else {
        TodayScreen(repository, onOpenPath, modifier)
    }
}

/**
 * Today in the Lumen design (boards Phone-Today, Tablet-Today and Tablet-Today-Portrait): the large title "Today" with
 * the date as its over-line, one hero card with the blue light (the item to continue; it breathes only while the
 * library syncs), today's note, the tasks due with a rolling count that strike through when ticked (with Undo), and the
 * agenda from calendar.txt and, when chosen, the device calendar. Wide windows put the agenda in a column of its own.
 * Everything comes from the library; with nothing yet it shows the empty state.
 */
@Composable
fun TodayLumen(repository: InkRepository, onOpenPath: (String, Int?) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val settings = remember { KnowledgeSettings.forApp(context) }
    val locale = LocalConfiguration.current.locales[0]
    val today = LocalDate.now()
    val zone = ZoneId.systemDefault()
    val toasts = remember { LumenToastState() }

    var loaded by remember { mutableStateOf(false) }
    var hero by remember { mutableStateOf<LibraryItem?>(null) }
    var tasks by remember { mutableStateOf<List<TaskItem>>(emptyList()) }
    var struck by remember { mutableStateOf<Set<String>>(emptySet()) }
    var agenda by remember { mutableStateOf<List<AgendaItem>>(emptyList()) }
    var hasDailyNote by remember { mutableStateOf(false) }
    var showSystemCalendar by remember { mutableStateOf(settings.bool(KnowledgeSettings.TODAY_SHOW_CALENDAR)) }
    var systemEvents by remember { mutableStateOf<List<PlannerEvent>>(emptyList()) }
    var calendarPermissionTick by remember { mutableIntStateOf(0) }
    var revision by remember { mutableIntStateOf(0) }
    var menu by remember { mutableStateOf(false) }
    var monthOpen by remember { mutableStateOf(false) }
    val calendarPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        calendarPermissionTick++
    }

    LaunchedEffect(repository.revision, revision) {
        val read = runCatching {
            val known = repository.know {
                Triple(
                    tasks(TaskFilter()).filter { t -> TaskGroups.dateOf(t)?.let { !it.isAfter(today) } == true },
                    agenda(today.toString(), today.toString()).filter { it.source == "calendar" },
                    dailyNoteDates(YearMonth.from(today).toString()).any { it.take(10) == today.toString() },
                )
            }
            known to repository.io { recent(RECENT_LOOKED_AT) }
        }
        // The state changes on the main thread, whatever thread the reads resumed on.
        withContext(Dispatchers.Main) {
            read.onSuccess { (known, recent) ->
                tasks = TodayLumenModel.merge(known.first, tasks, struck)
                agenda = known.second
                hasDailyNote = known.third
                hero = TodayLumenModel.hero(recent)
            }
            loaded = true
        }
    }
    LaunchedEffect(showSystemCalendar, today, calendarPermissionTick) {
        if (!showSystemCalendar || !CalendarEvents.hasPermission(context)) {
            systemEvents = emptyList()
            return@LaunchedEffect
        }
        val (fromMs, toMs) = TodayCalendarEvents.dayRangeMs(today, zone)
        systemEvents = withContext(Dispatchers.IO) { CalendarEvents.events(context, fromMs, toMs) }
    }

    fun toggleSystemCalendar(enable: Boolean) {
        showSystemCalendar = enable
        settings.set(KnowledgeSettings.TODAY_SHOW_CALENDAR, enable)
        if (enable && !CalendarEvents.hasPermission(context)) calendarPermission.launch(Manifest.permission.READ_CALENDAR)
    }

    fun openDaily(date: LocalDate) {
        scope.launch {
            runCatching { repository.know { dailyNote(if (date == today) "" else date.toString()) } }.onSuccess {
                repository.changed()
                onOpenPath(it.path, null)
            }
        }
    }

    val checkedOff = stringResource(R.string.kb_checked_off)
    val undo = stringResource(R.string.undo)
    val failed = stringResource(R.string.kb_action_failed)

    // A ticked task strikes through in place; Undo brings it back. The row leaves on the reload after the toast.
    fun tick(task: TaskItem) {
        struck = struck + task.id
        scope.launch {
            val ok = runCatching { repository.setTaskDone(task, true) }.isSuccess
            if (!ok) {
                struck = struck - task.id
                toasts.show(failed)
                return@launch
            }
            // Other places see the change at once; this list keeps the row struck through its merge.
            repository.changed()
            Reminders.reschedule(context)
            toasts.show(checkedOff, undo) {
                struck = struck - task.id
                scope.launch {
                    runCatching { repository.setTaskDone(task.copy(done = true), false) }
                    repository.changed()
                    revision++
                }
            }
            inkToastHold()
            struck = struck - task.id
            revision++
        }
    }

    val fab = LocalNewAsFab.current
    val agendaCount = agenda.size + systemEvents.size
    LumenCanvas(modifier.fillMaxSize().testTag("todayLumen")) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val wide = maxWidth >= WIDE
            val side = if (maxWidth >= 600.dp) Spacing.s6 else Spacing.s4
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s4),
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(start = side, end = side, top = Spacing.s4, bottom = if (fab) FabClearance else Spacing.s6),
            ) {
                TodayTitle(
                    over = overLine(today, locale),
                    onGoToDate = { monthOpen = true },
                    menu = menu,
                    onMenu = { menu = it },
                    showSystemCalendar = showSystemCalendar,
                    onToggleSystemCalendar = { toggleSystemCalendar(!showSystemCalendar) },
                    onOpenCalendarTxt = { onOpenPath(settings[KnowledgeSettings.CALENDAR_PATH], null) },
                )
                if (loaded && TodayLumenModel.empty(hero, hasDailyNote, tasks, agendaCount)) {
                    InkEmptyState(
                        title = stringResource(R.string.lumen_today_empty_title),
                        text = stringResource(R.string.lumen_today_empty_text),
                        primaryLabel = stringResource(R.string.lumen_today_empty_start),
                        onPrimary = { openDaily(today) },
                        modifier = Modifier.lumenReveal().testTag("todayLumenEmpty"),
                    )
                } else {
                    hero?.let { item ->
                        HeroCard(item, live = TodayLumenModel.live(repository.syncStatus), onOpen = { onOpenPath(item.path, null) })
                    }
                    val note: @Composable ColumnScope.() -> Unit = {
                        DailyNoteCard(hasDailyNote) { openDaily(today) }
                        TasksSection(tasks, struck, today, locale, onTick = ::tick, onOpen = { onOpenPath(it.path, it.line) })
                    }
                    val plan: @Composable ColumnScope.() -> Unit = {
                        AgendaSection(agenda, systemEvents, zone, onOpen = { onOpenPath(it.path, it.line) })
                    }
                    if (wide) {
                        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s6), verticalAlignment = Alignment.Top) {
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Spacing.s4), content = note)
                            Column(Modifier.width(AGENDA_COLUMN), verticalArrangement = Arrangement.spacedBy(Spacing.s4), content = plan)
                        }
                    } else {
                        note()
                        plan()
                    }
                }
            }
            LumenToastStack(
                toasts,
                hold = { inkToastHold() },
                modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = if (fab) FabClearance else 0.dp),
            )
            // On the phone New stays the FAB it was on Today (#312): today's note and a capture written or typed.
            if (fab) {
                NewFab(
                    listOf(
                        NewFabItem(R.drawable.ic_kb_calendar, stringResource(R.string.kb_daily_note), "new-Daily") { openDaily(today) },
                        NewFabItem(R.drawable.ic_kb_pen, stringResource(R.string.kb_capture_write), "new-Write") {
                            context.startActivity(org.inkstead.app.capture.QuickCaptureActivity.intent(context, "notebook", "app"))
                        },
                        NewFabItem(R.drawable.ic_kb_keyboard, stringResource(R.string.kb_capture_type), "new-Type") {
                            context.startActivity(org.inkstead.app.capture.QuickCaptureActivity.intent(context, "note", "app"))
                        },
                    ),
                )
            }
        }
    }

    if (monthOpen) {
        GoToDateDialog(repository, today, locale, onDismiss = { monthOpen = false }) { day ->
            monthOpen = false
            openDaily(day)
        }
    }
}

/** The places' large title: the date as the over-line, "Today" under it, and the place's two actions. */
@Composable
private fun TodayTitle(
    over: String,
    onGoToDate: () -> Unit,
    menu: Boolean,
    onMenu: (Boolean) -> Unit,
    showSystemCalendar: Boolean,
    onToggleSystemCalendar: () -> Unit,
    onOpenCalendarTxt: () -> Unit,
) {
    val ink = LocalInkColors.current
    // The icons stand on the title's baseline, not on the bottom of its line: an Arabic line is taller, which put the
    // buttons below the word. A 24 dp icon in its 48 dp button ends at three quarters of the button.
    val onBaseline: (Measured) -> Int = { it.measuredHeight * 3 / 4 }
    Row(modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.weight(1f).alignBy(LastBaseline).semantics(mergeDescendants = true) { heading() }) {
            Text(over, style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted, modifier = Modifier.testTag("todayLumenDate"))
            Text(stringResource(R.string.kb_today), style = MaterialTheme.typography.headlineLarge, color = ink.onSurface, modifier = Modifier.testTag("todayLumenTitle").lumenLargeTitle())
        }
        InkIconButton(
            painterResource(R.drawable.ic_kb_calendar),
            stringResource(R.string.lumen_today_go_to_date),
            onGoToDate,
            modifier = Modifier.alignBy(onBaseline).testTag("todayGoToDate"),
        )
        Box(Modifier.alignBy(onBaseline)) {
            InkIconButton(painterResource(R.drawable.ic_more), stringResource(R.string.more), { onMenu(true) }, modifier = Modifier.testTag("todayMenu"))
            InkDropdownMenu(expanded = menu, onDismissRequest = { onMenu(false) }) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.kb_today_show_calendar)) },
                    trailingIcon = { if (showSystemCalendar) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                    onClick = {
                        onMenu(false)
                        onToggleSystemCalendar()
                    },
                    modifier = Modifier.testTag("todayShowCalendar"),
                )
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.kb_open_calendar_txt)) },
                    onClick = {
                        onMenu(false)
                        onOpenCalendarTxt()
                    },
                    modifier = Modifier.testTag("todayOpenCalendar"),
                )
            }
        }
    }
}

/** The one hero card of Today: the item to continue, in the Lumen glow. */
@Composable
private fun HeroCard(item: LibraryItem, live: Boolean, onOpen: () -> Unit) {
    val ink = LocalInkColors.current
    val now = remember(item.path) { System.currentTimeMillis() }
    val folder = item.parent.takeIf { it.isNotEmpty() }?.let { LibraryPaths.fileName(it) }
    val edited = stringResource(R.string.lumen_today_edited, relativeTime(item.modifiedMs, now))
    LumenGlow(live = live, modifier = Modifier.fillMaxWidth().lumenReveal().testTag("todayLumenHero")) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Icon(painterResource(kindIcon(item)), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
            Text(stringResource(R.string.lumen_today_continue), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
        }
        Text(
            item.name,
            style = MaterialTheme.typography.headlineSmall,
            color = ink.onSurface,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = Spacing.s2),
        )
        Text(
            listOfNotNull(folder?.let(::isolate), edited).joinToString(" · "),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        InkButton(
            stringResource(R.string.handoff_open),
            onOpen,
            icon = painterResource(kindIcon(item)),
            modifier = Modifier.padding(top = Spacing.s4).testTag("todayLumenContinue"),
        )
    }
}

/** Today's note: one tap opens it, or makes it from the daily template. */
@Composable
private fun DailyNoteCard(exists: Boolean, onOpen: () -> Unit) {
    val ink = LocalInkColors.current
    LumenCard(Modifier.fillMaxWidth()) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
            modifier = Modifier
                .fillMaxWidth()
                .clickable(role = Role.Button, onClick = onOpen)
                .heightIn(min = 72.dp)
                .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                .testTag("openDaily"),
        ) {
            Box(
                Modifier.size(40.dp).clip(CircleShape).background(ink.accentContainer),
                contentAlignment = Alignment.Center,
            ) {
                Icon(painterResource(R.drawable.ic_note), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(22.dp))
            }
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.kb_daily_note), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                Text(
                    stringResource(if (exists) R.string.kb_daily_continue else R.string.kb_daily_start),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                )
            }
            Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = ink.onSurfaceMuted)
        }
    }
}

/** A section title with an optional count that rolls when it changes. */
@Composable
private fun SectionTitle(title: String, count: Int? = null) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier.fillMaxWidth().padding(top = Spacing.s2, start = Spacing.s1, end = Spacing.s1).semantics(mergeDescendants = true) { heading() },
    ) {
        Text(title, style = MaterialTheme.typography.titleMedium, color = ink.onSurface, modifier = Modifier.weight(1f))
        if (count != null) {
            LumenRoll(count, modifier = Modifier.testTag("todayLumenCount")) {
                Text(it.toString(), style = MaterialTheme.typography.titleMedium, color = ink.onSurfaceMuted)
            }
        }
    }
}

/** The tasks due today or overdue. Ticking one strikes it through from the reading start, with Undo. */
@Composable
private fun TasksSection(
    tasks: List<TaskItem>,
    struck: Set<String>,
    today: LocalDate,
    locale: Locale,
    onTick: (TaskItem) -> Unit,
    onOpen: (TaskItem) -> Unit,
) {
    val ink = LocalInkColors.current
    SectionTitle(stringResource(R.string.lumen_today_tasks), TodayLumenModel.openCount(tasks, struck))
    LumenCard(Modifier.fillMaxWidth()) {
        if (tasks.isEmpty()) {
            Text(
                stringResource(R.string.kb_nothing_due),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(Spacing.s4),
            )
        }
        val dayFormat = remember(locale) { DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, "dMMM"), locale) }
        tasks.forEach { task ->
            val done = task.done || task.id in struck
            val due = TaskGroups.dateOf(task)
            val overdue = due?.isBefore(today) == true && !done
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 56.dp)
                    .padding(horizontal = Spacing.s2, vertical = Spacing.s1)
                    .testTag("todayTask:${task.id}"),
            ) {
                InkCheckbox(
                    checked = done,
                    // Always a handler, so a ticked box keeps its 48 dp target and the row does not shift; Undo unticks.
                    onCheckedChange = { if (!done) onTick(task) },
                    modifier = Modifier.semantics { contentDescription = task.text },
                )
                Column(
                    Modifier
                        .weight(1f)
                        .clickable(role = Role.Button) { onOpen(task) }
                        .padding(vertical = Spacing.s1),
                ) {
                    Text(
                        task.text,
                        style = MaterialTheme.typography.bodyLarge,
                        color = ink.onSurface,
                        modifier = Modifier.lumenStrike(done, ink.onSurfaceMuted),
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        if (overdue && due != null) {
                            Text(due.format(dayFormat), style = MaterialTheme.typography.bodyMedium, color = ink.danger)
                        }
                        Text(
                            isolate(LibraryPaths.stem(task.path)),
                            style = MaterialTheme.typography.bodyMedium,
                            color = ink.onSurfaceMuted,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
    }
}

/** Today's agenda: calendar.txt entries, then the device calendar's events when that is on. */
@Composable
private fun AgendaSection(agenda: List<AgendaItem>, events: List<PlannerEvent>, zone: ZoneId, onOpen: (AgendaItem) -> Unit) {
    val ink = LocalInkColors.current
    val allDay = stringResource(R.string.kb_all_day)
    SectionTitle(stringResource(R.string.lumen_today_agenda))
    LumenCard(Modifier.fillMaxWidth().testTag("todayLumenAgenda")) {
        if (agenda.isEmpty() && events.isEmpty()) {
            Text(
                stringResource(R.string.lumen_today_agenda_empty),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(Spacing.s4),
            )
        }
        agenda.forEach { a ->
            AgendaRow(
                time = TodayLumenModel.timeRange(a.start, a.end) ?: allDay,
                title = TodayLumenModel.agendaTitle(a.title, a.start != null),
                modifier = Modifier.clickable(role = Role.Button) { onOpen(a) },
            )
        }
        events.forEach { event ->
            AgendaRow(
                time = if (event.allDay) allDay else TodayLumenModel.ltr(TodayCalendarEvents.timeLabel(event, zone, allDay)),
                title = event.title,
                modifier = Modifier.testTag("todaySystemEvent:${event.id}"),
            )
        }
    }
}

@Composable
private fun AgendaRow(time: String, title: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier.fillMaxWidth().heightIn(min = 48.dp).padding(horizontal = Spacing.s4, vertical = Spacing.s2),
    ) {
        Text(time, style = MaterialTheme.typography.labelLarge, color = ink.accent, modifier = Modifier.widthIn(min = 72.dp))
        Text(title, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
    }
}

/** Go to a date: a month of daily notes; a day opens its note. */
@Composable
private fun GoToDateDialog(
    repository: InkRepository,
    today: LocalDate,
    locale: Locale,
    onDismiss: () -> Unit,
    onPick: (LocalDate) -> Unit,
) {
    val ink = LocalInkColors.current
    var month by remember { mutableStateOf(YearMonth.from(today)) }
    var dates by remember { mutableStateOf<Set<LocalDate>>(emptySet()) }
    LaunchedEffect(month, repository.revision) {
        dates = runCatching { repository.know { dailyNoteDates(month.toString()) } }.getOrDefault(emptyList())
            .mapNotNull { runCatching { LocalDate.parse(it.take(10)) }.getOrNull() }.toSet()
    }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.lumen_today_go_to_date)) },
        text = {
            Column {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        month.atDay(1).format(DateTimeFormatter.ofPattern("LLLL yyyy", locale)),
                        style = MaterialTheme.typography.titleSmall,
                        color = ink.onSurface,
                        modifier = Modifier.weight(1f).padding(start = Spacing.s2),
                    )
                    InkIconButton(painterResource(R.drawable.ic_chevron_left), stringResource(R.string.kb_previous_month), { month = month.minusMonths(1) })
                    InkIconButton(painterResource(R.drawable.ic_chevron_right), stringResource(R.string.kb_next_month), { month = month.plusMonths(1) })
                }
                MonthGrid(month, WeekFields.of(locale).firstDayOfWeek, locale, selected = null, today = today, marked = dates, onPick = onPick)
            }
        },
        confirmButton = {},
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/** "Friday 11 December" in the reader's language. */
private fun overLine(date: LocalDate, locale: Locale): String =
    date.format(DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, "EEEEdMMMM"), locale))

private fun kindIcon(item: LibraryItem): Int = when {
    item.kind == ItemKind.Notebook -> R.drawable.ic_notebook
    item.kind == ItemKind.Note -> R.drawable.ic_note
    item.path.endsWith(".pdf", ignoreCase = true) -> R.drawable.ic_pdf
    else -> R.drawable.ic_book
}

/** How many recent items to look through for the hero (folders and locked items are skipped). */
private const val RECENT_LOOKED_AT = 8

/** From this width the agenda gets its own column (Tablet-Today, landscape). */
private val WIDE = 840.dp

private val AGENDA_COLUMN = 340.dp
