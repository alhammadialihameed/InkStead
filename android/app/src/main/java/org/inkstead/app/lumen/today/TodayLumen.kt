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
import androidx.compose.foundation.selection.toggleable
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import java.time.ZonedDateTime
import org.inkstead.app.lumen.library.shelfAccess
import org.inkstead.app.lumen.library.lumenSegment
import org.inkstead.app.speech.SpeechBridge
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.horizontalScroll
import androidx.compose.runtime.saveable.rememberSaveable
import org.inkstead.app.lumen.library.readingLabel
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.border
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.graphics.Color
import org.inkstead.inkdesign.InkTextField
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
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
import java.time.format.DateTimeFormatter
import java.time.temporal.WeekFields
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.lumen.library.overview
import org.inkstead.app.library.DailyPreview
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.LumenRoll
import org.inkstead.app.design.inkToastHold
import org.inkstead.app.design.lumenReveal
import org.inkstead.app.design.lumenStrike
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.AgendaItem
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.knowledge.TaskFilter
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.knowledge.TodayCalendarEvents
import org.inkstead.app.knowledge.TodayScreen
import org.inkstead.app.knowledge.know
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.ReadingPlace
import org.inkstead.app.looks.LooksPalette
import org.inkstead.app.looks.inkIsDark
import org.inkstead.app.lumen.shell.lumenLargeTitle
import org.inkstead.app.planner.CalendarEvents
import org.inkstead.app.planner.PlannerEvent
import org.inkstead.app.tasks.MonthGrid
import org.inkstead.app.tasks.Reminders
import org.inkstead.app.tasks.TaskGroups
import org.inkstead.app.tasks.TaskWrite
import org.inkstead.app.ui.FabClearance
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.LocalNewAsFab
import org.inkstead.app.ui.NewFab
import org.inkstead.app.ui.NewFabItem
import org.inkstead.app.ui.isLockedNotebook
import org.inkstead.app.ui.isolate
import org.inkstead.app.ui.sync.relativeTime
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkEmptyState
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenCanvas
import org.inkstead.inkdesign.lumenCard
import org.inkstead.app.lumen.shell.LocalHomeQuickOpen
import org.inkstead.inkdesign.lumenHeroLight
import org.inkstead.app.lumen.shell.lumenOverline
import org.inkstead.inkdesign.LumenToastStack
import org.inkstead.inkdesign.LumenToastState

/**
 * Where Today is routed: the Lumen Today when its flag is on (Settings › Developer or the debug `lumen.all` extra),
 * otherwise the Today screen as it was. The old screen stays untouched behind the switch.
 */
@Composable
fun TodayPlace(repository: InkRepository, onOpenPath: (String, Int?) -> Unit, modifier: Modifier = Modifier,
    onOpenStudy: (() -> Unit)? = null,
) {
    if (LocalAppSettings.current?.lumen?.today == true) {
        androidx.compose.runtime.key(repository, repository.librarySwitches, repository.encryptionRevision) {
            TodayLumen(repository, onOpenPath, modifier, onOpenStudy)
        }
    } else {
        TodayScreen(repository, onOpenPath, modifier)
    }
}

private data class TodayDaySnapshot(
    val summary: Result<DailyPreview>,
    val recording: Result<org.inkstead.app.speech.RecordingSummary?>,
    val tasks: Result<List<TaskItem>>,
    val agenda: Result<List<AgendaItem>>,
)

/**
 * Today in the Lumen design (boards Phone-Today, Tablet-Today and Tablet-Today-Portrait): the large title "Today" with
 * the date as its over-line, one hero card with the blue light (the item to continue; it breathes only while the
 * library syncs), today's note, the tasks due with a rolling count that strike through when ticked (with Undo), and the
 * agenda from calendar.txt and, when chosen, the device calendar. Wide windows put the agenda in a column of its own.
 * Everything comes from the library; with nothing yet it shows the empty state.
 */
@Composable
fun TodayLumen(repository: InkRepository, onOpenPath: (String, Int?) -> Unit, modifier: Modifier = Modifier,
    onOpenStudy: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val settings = remember { KnowledgeSettings.forApp(context) }
    val locale = LocalConfiguration.current.locales[0]
    var clock by remember { mutableStateOf(ZonedDateTime.now()) }
    LaunchedEffect(Unit) {
        while (true) {
            kotlinx.coroutines.delay(60_000L - System.currentTimeMillis() % 60_000L)
            clock = ZonedDateTime.now()
        }
    }
    val today = clock.toLocalDate()
    var selected by rememberSaveable(today) { mutableStateOf(today.toString()) }
    val day = remember(selected) { LocalDate.parse(selected) }
    val week = remember(day, locale) { weekOf(day, locale) }
    val over = remember(day, locale) { overLine(day, locale) }
    val drafts = remember(repository) { androidx.compose.runtime.mutableStateMapOf<String, String>() }
    var writing by remember { mutableStateOf(false) }
    val zone = clock.zone
    val toasts = remember { LumenToastState() }

    var taskRetry by remember(day) { mutableIntStateOf(0) }
    var agendaRetry by remember(day) { mutableIntStateOf(0) }
    var recentRetry by remember { mutableIntStateOf(0) }
    var noteRetry by remember(day) { mutableIntStateOf(0) }
    var pending by remember(day) { mutableStateOf(emptyList<TaskItem>()) }
    val struck = remember(pending) { pending.mapTo(mutableSetOf()) { it.id } }
    var typing by remember(day) { mutableStateOf(false) }
    val dailyFolder = settings[KnowledgeSettings.DAILY_FOLDER]
    val calendar = settings[KnowledgeSettings.CALENDAR_PATH]
    val summaryForStudy = LocalStudySummary.current ?: rememberStudySummary(repository)
    val studyRead = if (day == today) summaryForStudy.read else Result.success(null)
    val study = studyRead?.getOrNull()?.takeIf { it.waiting > 0 }
    var showSystemCalendar by remember { mutableStateOf(settings.bool(KnowledgeSettings.TODAY_SHOW_CALENDAR)) }
    var systemEvents by remember(day) { mutableStateOf<List<PlannerEvent>>(emptyList()) }
    var calendarPermissionTick by remember { mutableIntStateOf(0) }
    var revision by remember { mutableIntStateOf(0) }
    var menu by remember { mutableStateOf(false) }
    var monthOpen by remember { mutableStateOf(false) }
    var addCalendarOpen by remember { mutableStateOf(false) }
    var dismissedHero by rememberSaveable { mutableStateOf<String?>(null) }
    val dark = inkIsDark()
    val calendarPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        calendarPermissionTick++
    }

    // Reads that do not depend on the selected day stay mounted when another day is picked.
    val recentRead = repository.overview(repository.recentRevision, recentRetry) {
        val access = shelfAccess()
        recent(RECENT_LOOKED_AT).filter(access::visible)
    }
    val foldersRead = repository.overview(repository.revision) {
        val access = shelfAccess()
        runCatching {
            listFolder(LibraryPaths.ROOT, org.inkstead.app.library.SortOrder.Default)
                .filter { it.kind == ItemKind.Folder && access.visible(it) }
        }.getOrDefault(emptyList())
    }
    val folderColors = remember(foldersRead, dark) {
        foldersRead?.getOrNull().orEmpty().mapNotNull { folder ->
            val tint = LooksPalette.color(folder.color, dark) ?: return@mapNotNull null
            folder.name.lowercase(Locale.ROOT) to tint
        }.toMap()
    }
    val weekMarkedRead = repository.overview(week, calendar, revision) {
        val kb = KnowledgeBridge.library(this)
        val events = runCatching {
            kb.calendarDays(calendar, week.first().toString(), week.last().toString())
        }.getOrDefault(emptyList()).filter { it.items.isNotEmpty() }.map { it.date }
        val dates = week.map { YearMonth.from(it) }.distinct().flatMap {
            runCatching { kb.dailyNoteDates(it.toString()) }.getOrDefault(emptyList())
        }
        (dates + events).toSet()
    }
    var lastMarked by remember { mutableStateOf(emptySet<String>()) }
    weekMarkedRead?.getOrNull()?.let { lastMarked = it }
    val marked = weekMarkedRead?.getOrNull() ?: lastMarked

    // Batch the day-dependent reads behind one shelfAccess() and one state update.
    val dayRead = repository.overview(day, zone, dailyFolder, calendar, revision) {
        val access = shelfAccess()
        val kb = KnowledgeBridge.library(this)
        val date = day.toString()
        val summary = runCatching {
            val daily = dayPreview(date)
            if (daily.locked || !access.allows(daily.path ?: dailyFolder)) {
                DailyPreview(null, true, "", 0, 0, emptyList())
            } else daily
        }
        val recording = runCatching {
            val speech = SpeechBridge.support?.library(this) ?: return@runCatching null
            val (from, until) = TodayCalendarEvents.dayRangeMs(day, zone)
            // The core returns unlocked recordings newest first. Stop at the first day boundary.
            var offset = 0L
            while (true) {
                val page = speech.recordingsOverview(offset, if (offset == 0L && day == today) 1 else 16)
                for (row in page.rows) {
                    if (row.startedMs < from) return@runCatching null
                    if (row.startedMs < until && access.allows(row.owner)) return@runCatching row
                }
                offset += page.rows.size
                if (page.rows.isEmpty() || offset >= page.total) break
            }
            null
        }
        val tasks = runCatching {
            kb.tasks(TaskFilter()).filter { task ->
                if (!access.allows(task.path)) return@filter false
                TaskGroups.dateOf(task)?.let { it == day || (day == today && it.isBefore(today)) } == true
            }
        }
        val agenda = runCatching {
            val entries = kb.agenda(date, date).filter { it.source == "calendar" }.toMutableList()
            if (entries.none { it.path == calendar }) {
                kb.calendarDays(calendar, date, date).firstOrNull()?.let { custom ->
                    entries += custom.items.map {
                        AgendaItem(custom.date, it.start, it.end, it.text, "calendar", calendar, custom.line)
                    }
                    entries.sortBy { it.start ?: "24:00" }
                }
            }
            entries.filter { access.allows(it.path) }
        }
        TodayDaySnapshot(summary, recording, tasks, agenda)
    }
    // Each retry reloads only its own part without re-reading the rest of the day.
    val retriedSummary = if (noteRetry > 0) repository.overview(day, dailyFolder, noteRetry) {
        val access = shelfAccess()
        val daily = dayPreview(day.toString())
        if (daily.locked || !access.allows(daily.path ?: dailyFolder)) {
            DailyPreview(null, true, "", 0, 0, emptyList())
        } else daily
    } else null
    val retriedTasks = if (taskRetry > 0) repository.overview(day, revision, taskRetry) {
        val access = shelfAccess()
        KnowledgeBridge.library(this).tasks(TaskFilter()).filter { task ->
            if (!access.allows(task.path)) return@filter false
            TaskGroups.dateOf(task)?.let { it == day || (day == today && it.isBefore(today)) } == true
        }
    } else null
    val retriedAgenda = if (agendaRetry > 0) repository.overview(day, calendar, agendaRetry) {
        val date = day.toString()
        val access = shelfAccess()
        with(KnowledgeBridge.library(this)) {
            val entries = agenda(date, date).filter { it.source == "calendar" }.toMutableList()
            if (entries.none { it.path == calendar }) {
                calendarDays(calendar, date, date).firstOrNull()?.let { custom ->
                    entries += custom.items.map {
                        AgendaItem(custom.date, it.start, it.end, it.text, "calendar", calendar, custom.line)
                    }
                    entries.sortBy { it.start ?: "24:00" }
                }
            }
            entries.filter { access.allows(it.path) }
        }
    } else null
    val daySnapshot = dayRead?.getOrNull()
    val summary = if (noteRetry > 0) retriedSummary else daySnapshot?.summary
    val recordingRead = daySnapshot?.recording
    val recording = recordingRead?.getOrNull()
    val preview = summary?.getOrNull()
    val hero = recentRead?.getOrNull()?.let(TodayLumenModel::hero)
    val taskRead = if (taskRetry > 0) retriedTasks else daySnapshot?.tasks
    val tasks = taskRead?.getOrNull()?.let { TodayLumenModel.merge(it, pending, struck) }.orEmpty()
    val agendaRead = if (agendaRetry > 0) retriedAgenda else daySnapshot?.agenda
    val agenda = agendaRead?.getOrNull().orEmpty()
    val loaded = todayReady(listOf(recentRead, taskRead, agendaRead, summary, studyRead)) && recordingRead != null
    LaunchedEffect(showSystemCalendar, day, calendarPermissionTick) {
        if (!showSystemCalendar || !CalendarEvents.hasPermission(context)) {
            systemEvents = emptyList()
            return@LaunchedEffect
        }
        val (fromMs, toMs) = TodayCalendarEvents.dayRangeMs(day, zone)
        systemEvents = withContext(Dispatchers.IO) { CalendarEvents.events(context, fromMs, toMs) }
    }

    fun toggleSystemCalendar(enable: Boolean) {
        showSystemCalendar = enable
        settings.set(KnowledgeSettings.TODAY_SHOW_CALENDAR, enable)
        if (enable && !CalendarEvents.hasPermission(context)) calendarPermission.launch(Manifest.permission.READ_CALENDAR)
    }

    val failed = stringResource(R.string.kb_action_failed)
    val photo = todayPhoto(repository, { onOpenPath(it, null) }, { toasts.show(failed) })
    fun openDaily(date: LocalDate) {
        val root = repository.libraryRoot
        val lock = repository.encryptionRevision
        scope.launch {
            runCatching { repository.know { dailyNote(if (date == today) "" else date.toString()) } }.onSuccess {
                repository.changed()
                if (selected == date.toString() && root == repository.libraryRoot && lock == repository.encryptionRevision) {
                    onOpenPath(it.path, null)
                }
            }.onFailure { toasts.show(failed) }
        }
    }

    val checkedOff = stringResource(R.string.kb_checked_off)
    val undo = stringResource(R.string.undo)
    fun appendLine() {
        val key = day.toString()
        val line = drafts[key] ?: return
        if (writing || line.isBlank()) return
        writing = true
        scope.launch {
            runCatching {
                val item = repository.know { dailyNote(key) }
                repository.io {
                    val note = openNote(item.path)
                    val body = note.text()
                    note.replace(body.length, 0, dailySuffix(body, line))
                    note.save()
                }
            }.onSuccess {
                drafts.remove(key)
                repository.changed()
            }.onFailure { toasts.show(failed) }
            writing = false
        }
    }

    val composer: @Composable () -> Unit = {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            InkTextField(drafts[selected].orEmpty(), { drafts[selected] = it }, stringResource(R.string.daily_line),
                Modifier.weight(1f).testTag("dailyLine"), enabled = !writing)
            InkIconButton(painterResource(R.drawable.ic_plus), stringResource(R.string.daily_append), ::appendLine,
                enabled = !writing && !drafts[selected].isNullOrBlank(), modifier = Modifier.testTag("dailyAppend"))
        }
    }

    // A ticked task strikes through in place; Undo brings it back. The row leaves on the reload after the toast.
    fun tick(task: TaskItem) {
        pending = pending + task
        val write = TaskWrite(repository.library, task) { Reminders.reschedule(context) }
        scope.launch {
            val ok = runCatching { write.save(true) }.isSuccess
            if (!ok) {
                pending = pending - task
                toasts.show(failed)
                return@launch
            }
            // Other places see the change at once; this list keeps the row struck through its merge.
            repository.changed()
            toasts.show(checkedOff, undo) {
                pending = pending - task
                scope.launch {
                    write.undo(reload = {
                        repository.changed()
                        revision++
                    }) { toasts.show(failed) }
                }
            }
            inkToastHold()
            pending = pending - task
            revision++
        }
    }

    val fab = LocalNewAsFab.current
    val agendaCount = agenda.size + systemEvents.size
    LumenCanvas(modifier.fillMaxSize().testTag("todayLumen")) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val fontScale = LocalDensity.current.fontScale.coerceAtLeast(1f)
            val wide = maxWidth >= WIDE * fontScale
            val side = if (maxWidth >= 600.dp) Spacing.s6 else Spacing.s4
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s4),
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(start = side, end = side, top = if (LocalTodayBar.current != null) 0.dp else Spacing.s4, bottom = if (fab) FabClearance else Spacing.s6),
            ) {
                val weekStrip: @Composable () -> Unit = {
                    WeekRow(week, day, marked, locale) { selected = it.toString() }
                }
                TodayTitle(
                    week = if (wide) weekStrip else null,
                    over = over,
                    current = day == today,
                    onGoToDate = { monthOpen = true },
                    menu = menu,
                    onMenu = { menu = it },
                    showSystemCalendar = showSystemCalendar,
                    onToggleSystemCalendar = { toggleSystemCalendar(!showSystemCalendar) },
                    onOpenCalendarTxt = { onOpenPath(settings[KnowledgeSettings.CALENDAR_PATH], null) },
                )
                if (!wide) weekStrip()
                if (day == today && loaded && study == null && recording == null && preview?.canCreate == true && preview.agenda.isEmpty() &&
                    TodayLumenModel.empty(hero, false, tasks, agendaCount)) {
                    InkEmptyState(
                        title = stringResource(R.string.lumen_today_empty_title),
                        text = stringResource(R.string.lumen_today_empty_text),
                        primaryLabel = stringResource(R.string.lumen_today_empty_start),
                        onPrimary = { openDaily(today) },
                        quietLabel = stringResource(R.string.kb_open_calendar_txt),
                        onQuiet = { onOpenPath(calendar, null) },
                        art = {
                            Box(Modifier.size(80.dp).background(ink.accentContainer, RoundedCornerShape(28.dp)),
                                contentAlignment = Alignment.Center) {
                                Icon(painterResource(R.drawable.ic_today), null, Modifier.size(36.dp), tint = ink.onAccentContainer)
                            }
                        },
                        modifier = Modifier.align(Alignment.CenterHorizontally).widthIn(max = 440.dp)
                            .lumenReveal().testTag("todayLumenEmpty"),
                    )
                    composer()
                } else {
                    if (recentRead?.isSuccess != true) {
                        TodayReadStatus(R.string.lumen_today_continue, recentRead == null, "Recent") { recentRetry++ }
                    }
                    TodayLumenModel.shownHero(hero, dismissedHero)?.let { item ->
                        HeroCard(
                            repository = repository,
                            item = item,
                            live = TodayLumenModel.live(repository.syncStatus),
                            onOpen = { onOpenPath(item.path, null) },
                            onDismiss = { dismissedHero = item.path },
                        )
                    }
                    val note: @Composable ColumnScope.() -> Unit = {
                        if (summary?.isSuccess != true) {
                            TodayReadStatus(R.string.kb_daily_note, summary == null, "Note") { noteRetry++ }
                        }
                        if (preview != null) {
                            DailyNoteCard(preview,
                                onOpen = { if (preview.path != null) onOpenPath(preview.path, null) else openDaily(day) },
                                onType = { typing = !typing }, onPhoto = photo,
                                composer = if (typing) composer else null,
                            )
                        }
                        if (studyRead?.isFailure == true) {
                            TodayReadStatus(R.string.study_cards_due, false, "Study", summaryForStudy.retry)
                        } else if (study != null) StudyCard(study, onOpenStudy)
                        if (taskRead?.isSuccess != true) {
                            TodayReadStatus(R.string.lumen_today_tasks, taskRead == null, "Tasks") { taskRetry++ }
                        } else TasksSection(tasks, struck, today, locale, folderColors, onTick = ::tick, onOpen = { onOpenPath(it.path, it.line) })
                    }
                    val plan: @Composable ColumnScope.() -> Unit = {
                        if (agendaRead?.isSuccess != true) {
                            TodayReadStatus(R.string.lumen_today_agenda, agendaRead == null, "Agenda") { agendaRetry++ }
                        }
                        if (agendaRead?.isSuccess == true || systemEvents.isNotEmpty()) {
                            AgendaSection(
                                agenda = agenda,
                                events = systemEvents,
                                day = day,
                                zone = zone,
                                now = clock.toLocalTime().takeIf { day == today },
                                folderColors = folderColors,
                                onAddToCalendar = { addCalendarOpen = true },
                            ) {
                                onOpenPath(it.path, it.line)
                            }
                        }
                        if (recording != null) LatestRecording(recording) { onOpenPath(it, null) }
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
        GoToDateDialog(
            repository = repository,
            today = day,
            locale = locale,
            // The phone's bar has these in its More menu. Without that bar the week strip has only the calendar button.
            options = if (LocalTodayBar.current != null) null else ({
                CalendarOptions(
                    showSystemCalendar = showSystemCalendar,
                    onToggleSystemCalendar = { toggleSystemCalendar(!showSystemCalendar) },
                    onOpenCalendarTxt = {
                        monthOpen = false
                        onOpenPath(calendar, null)
                    },
                )
            }),
            onDismiss = { monthOpen = false },
        ) { day ->
            monthOpen = false
            selected = day.toString()
        }
    }

    if (addCalendarOpen) {
        AddCalendarEntryDialog(
            onDismiss = { addCalendarOpen = false },
            onAdd = { entry ->
                addCalendarOpen = false
                scope.launch {
                    runCatching { repository.know { calendarAdd(calendar, day.toString(), entry) } }
                        .onSuccess {
                            repository.changed()
                            revision++
                        }
                        .onFailure { toasts.show(failed) }
                }
            },
        )
    }
}

/** The phone owns the bar, while Today owns the selected day and the calendar permission. */
internal class TodayBar {
    var actions by mutableStateOf<(@Composable () -> Unit)?>(null)
}

internal val LocalTodayBar = staticCompositionLocalOf<TodayBar?> { null }

/** The places' large title: the date as the over-line, "Today" under it, and the place's two actions. */
@Composable
private fun TodayTitle(
    week: (@Composable () -> Unit)?,
    over: String,
    current: Boolean,
    onGoToDate: () -> Unit,
    menu: Boolean,
    onMenu: (Boolean) -> Unit,
    showSystemCalendar: Boolean,
    onToggleSystemCalendar: () -> Unit,
    onOpenCalendarTxt: () -> Unit,
) {
    val ink = LocalInkColors.current
    val bar = LocalTodayBar.current
    val quickOpen = LocalHomeQuickOpen.current
    val buttons: @Composable () -> Unit = {
        TodayActions(onGoToDate, menu, onMenu, showSystemCalendar, onToggleSystemCalendar, onOpenCalendarTxt, quickOpen)
    }
    if (bar != null) {
        val latest by rememberUpdatedState(buttons)
        DisposableEffect(bar) {
            val entry: @Composable () -> Unit = { latest() }
            bar.actions = entry
            onDispose { if (bar.actions === entry) bar.actions = null }
        }
    }
    Row(modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.weight(1f).alignBy(LastBaseline).semantics(mergeDescendants = true) { heading() }) {
            Text(over.uppercase(LocalConfiguration.current.locales[0]), style = lumenOverline(), color = ink.onSurfaceMuted, modifier = Modifier.testTag("todayLumenDate"))
            Text(stringResource(if (current) R.string.kb_today else R.string.kb_daily_note), style = MaterialTheme.typography.headlineLarge, fontWeight = FontWeight.Bold, color = ink.onSurface, modifier = Modifier.testTag("todayLumenTitle").lumenLargeTitle())
        }
        if (week != null) Box(Modifier.width(350.dp).align(Alignment.CenterVertically)) { week() }
        if (bar == null) {
            // Align with the title baseline even when an Arabic line is taller.
            // Tablet keeps only the calendar button beside the week strip; calendar options live in its dialog.
            val baseline: (Measured) -> Int = { it.measuredHeight * 3 / 4 }
            Row(Modifier.alignBy(baseline)) {
                InkIconButton(
                    painterResource(R.drawable.ic_kb_calendar),
                    stringResource(R.string.lumen_today_go_to_date),
                    onGoToDate,
                    modifier = Modifier.testTag("todayGoToDate"),
                )
            }
        }
    }
}

@Composable
private fun TodayActions(
    onGoToDate: () -> Unit,
    menu: Boolean,
    onMenu: (Boolean) -> Unit,
    showSystemCalendar: Boolean,
    onToggleSystemCalendar: () -> Unit,
    onOpenCalendarTxt: () -> Unit,
    quickOpen: (() -> Unit)?,
) {
    InkIconButton(
        painterResource(R.drawable.ic_kb_calendar),
        stringResource(R.string.lumen_today_go_to_date),
        onGoToDate,
        modifier = Modifier.testTag("todayGoToDate"),
    )
    Box {
        InkIconButton(painterResource(R.drawable.ic_more), stringResource(R.string.more), { onMenu(true) }, modifier = Modifier.testTag("todayMenu"))
        InkDropdownMenu(expanded = menu, onDismissRequest = { onMenu(false) }) {
            if (quickOpen != null) DropdownMenuItem(
                text = { Text(stringResource(R.string.quick_open)) },
                onClick = { onMenu(false); quickOpen() },
                modifier = Modifier.testTag("quickOpen"),
            )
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

/** The one hero card of Today: the item to continue, in the Lumen glow. */
@Composable
private fun HeroCard(
    repository: InkRepository,
    item: LibraryItem,
    live: Boolean,
    onOpen: () -> Unit,
    onDismiss: () -> Unit,
) {
    val ink = LocalInkColors.current
    val now = remember(item.path) { System.currentTimeMillis() }
    val supportsPosition = !isLockedNotebook(item) &&
        (item.kind == ItemKind.Notebook || item.path.endsWith(".pdf", true) || item.path.endsWith(".epub", true))
    val positionRead = if (supportsPosition) {
        repository.overview(item.path, repository.recentRevision) { readingPosition(item.path) }
    } else null
    val place: ReadingPlace? = positionRead?.getOrNull()
    val progress = readingLabel(repository, item)
    val percent = TodayLumenModel.percentRead(place)
    val folder = item.parent.takeIf { it.isNotEmpty() }?.let { LibraryPaths.fileName(it) }
    val edited = stringResource(R.string.lumen_today_edited, relativeTime(item.modifiedMs, now))
    val title = TodayLumenModel.displayTitle(item)
    Column(Modifier.fillMaxWidth().lumenReveal().testTag("todayLumenHero")
        .lumenCard(radius = 28.dp).lumenHeroLight(live).padding(horizontal = 22.dp, vertical = 20.dp)) {
        BoxWithConstraints(Modifier.fillMaxWidth()) {
            val separate = maxWidth >= 520.dp * LocalDensity.current.fontScale && progress != null
            Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Column(Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Icon(painterResource(kindIcon(item)), null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
                        Text(stringResource(R.string.lumen_today_continue).uppercase(LocalConfiguration.current.locales[0]),
                            style = lumenOverline(), color = ink.onSurfaceMuted)
                    }
                    Text(title, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold,
                        color = ink.onSurface, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 6.dp))
                    Text(listOfNotNull(folder?.let(::isolate), progress.takeUnless { separate }, edited).joinToString(" · "),
                        style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    Row(
                        modifier = Modifier.padding(top = 14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        InkButton(stringResource(R.string.doc_continue), onOpen, icon = painterResource(kindIcon(item)),
                            modifier = Modifier.testTag("todayLumenContinue"))
                        if (percent != null) {
                            Text(
                                stringResource(R.string.lumen_today_percent_read, percent),
                                style = MaterialTheme.typography.bodyMedium,
                                color = ink.onSurfaceMuted,
                                modifier = Modifier.testTag("todayHeroPercent"),
                            )
                        }
                    }
                }
                if (separate && progress != null) {
                    val pageNum = place?.pageNumber
                    val total = place?.total
                    if (pageNum != null && total != null) {
                        Row(
                            Modifier.width(120.dp).align(Alignment.CenterVertically).testTag("todayPosition"),
                            horizontalArrangement = Arrangement.Center,
                            verticalAlignment = Alignment.Bottom,
                        ) {
                            Text(pageNum.toString(), style = MaterialTheme.typography.displaySmall, color = ink.onSurface)
                            Text(" / $total", style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(bottom = 6.dp))
                        }
                    } else {
                        Text(progress, Modifier.width(144.dp).align(Alignment.CenterVertically).testTag("todayPosition"),
                            style = MaterialTheme.typography.titleLarge, textAlign = TextAlign.Center, color = ink.onSurface)
                    }
                }
                InkIconButton(
                    painterResource(R.drawable.ic_close),
                    stringResource(R.string.lumen_today_dismiss),
                    onDismiss,
                    modifier = Modifier.testTag("todayHeroDismiss"),
                )
            }
        }
    }
}

/** A section title with an optional count that rolls when it changes. */
@Composable
internal fun SectionTitle(title: String, count: Int? = null) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier.fillMaxWidth().padding(top = Spacing.s2, start = Spacing.s1, end = Spacing.s1).semantics(mergeDescendants = true) { heading() },
    ) {
        Text(title, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold, color = ink.onSurface, modifier = Modifier.weight(1f))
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
    folderColors: Map<String, Color>,
    onTick: (TaskItem) -> Unit,
    onOpen: (TaskItem) -> Unit,
) {
    val ink = LocalInkColors.current
    val mono = LocalEink.current
    SectionTitle(stringResource(R.string.lumen_today_tasks), TodayLumenModel.openCount(tasks, struck))
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        if (tasks.isEmpty()) {
            Text(
                stringResource(R.string.kb_nothing_due),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(Spacing.s4),
            )
        }
        val dayFormat = remember(locale) { DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, "dMMM"), locale) }
        tasks.forEachIndexed { index, task ->
            val done = task.done || task.id in struck
            val due = TaskGroups.dateOf(task)
            val overdue = due?.isBefore(today) == true && !done
            val cleanText = TodayLumenModel.taskTitle(task)
            val subtitle = TodayLumenModel.taskSubtitle(task)
            val dotColor = if (!mono) resolveFolderColor(TodayLumenModel.taskFolderKey(task), folderColors) else null
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier
                    .fillMaxWidth()
                    .lumenSegment(index, tasks.size)
                    .heightIn(min = 64.dp)
                    .padding(horizontal = Spacing.s2, vertical = Spacing.s1)
                    .testTag("todayTask:${task.id}"),
            ) {
                Box(Modifier.size(48.dp).toggleable(value = done, enabled = !done, role = Role.Checkbox,
                    onValueChange = { onTick(task) }).semantics { contentDescription = cleanText },
                    contentAlignment = Alignment.Center) {
                    val edge = if (overdue) ink.danger else ink.onSurfaceMuted
                    Box(Modifier.size(28.dp).then(if (done) Modifier.background(ink.accent, CircleShape)
                        else Modifier.border(2.dp, edge, CircleShape)), contentAlignment = Alignment.Center) {
                        if (done) Icon(painterResource(R.drawable.ic_check), null, Modifier.size(18.dp), tint = ink.onAccent)
                    }
                }
                Column(
                    Modifier
                        .weight(1f)
                        .clickable(role = Role.Button) { onOpen(task) }
                        .heightIn(min = 48.dp)
                        .padding(vertical = Spacing.s1),
                ) {
                    Text(
                        cleanText,
                        style = MaterialTheme.typography.bodyLarge,
                        color = ink.onSurface,
                        modifier = Modifier.lumenStrike(done, ink.onSurfaceMuted),
                    )
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        if (overdue && due != null) {
                            Text(due.format(dayFormat), style = MaterialTheme.typography.bodyMedium, color = ink.danger)
                        }
                        if (dotColor != null) {
                            Box(Modifier.size(8.dp).background(dotColor, CircleShape))
                        }
                        if (subtitle.isNotEmpty()) {
                            Text(
                                isolate(subtitle),
                                style = MaterialTheme.typography.bodyMedium,
                                color = ink.onSurfaceMuted,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        if (task.recurrence != null) {
                            Icon(painterResource(R.drawable.ic_kb_repeat), null, Modifier.size(14.dp), tint = ink.onSurfaceMuted)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AddCalendarEntryDialog(onDismiss: () -> Unit, onAdd: (String) -> Unit) {
    var text by remember { mutableStateOf("") }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.lumen_today_add_calendar)) },
        text = {
            InkTextField(
                value = text,
                onValueChange = { text = it },
                label = stringResource(R.string.lumen_today_calendar_entry),
                placeholder = stringResource(R.string.lumen_today_calendar_hint),
                modifier = Modifier.fillMaxWidth().testTag("todayCalendarInput"),
            )
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.kb_add_entry),
                onClick = { if (text.isNotBlank()) onAdd(text.trim()) },
                enabled = text.isNotBlank(),
                modifier = Modifier.testTag("todayCalendarConfirm"),
            )
        },
        dismissButton = {
            InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet)
        },
    )
}

/** Go to a date: a month of daily notes; a day selects its week. */
@Composable
private fun GoToDateDialog(
    repository: InkRepository,
    today: LocalDate,
    locale: Locale,
    options: (@Composable () -> Unit)?,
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
            // The options and large text can be taller than a low window.
            Column(Modifier.verticalScroll(rememberScrollState())) {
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
                MonthGrid(month, WeekFields.of(locale).firstDayOfWeek, locale, selected = today, today = LocalDate.now(), marked = dates, onPick = onPick)
                if (options != null) options()
            }
        },
        confirmButton = {},
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/** What the phone keeps in Today's More menu: your Android calendar in the agenda, and calendar.txt. */
@Composable
private fun CalendarOptions(showSystemCalendar: Boolean, onToggleSystemCalendar: () -> Unit, onOpenCalendarTxt: () -> Unit) {
    val ink = LocalInkColors.current
    HorizontalDivider(Modifier.padding(vertical = Spacing.s2), color = ink.outline)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .clip(RoundedCornerShape(Spacing.s2))
            .toggleable(value = showSystemCalendar, role = Role.Checkbox) { onToggleSystemCalendar() }
            .padding(horizontal = Spacing.s2)
            .testTag("todayShowCalendar"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
    ) {
        Text(
            stringResource(R.string.kb_today_show_calendar),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurface,
            modifier = Modifier.weight(1f),
        )
        if (showSystemCalendar) {
            Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.accent, modifier = Modifier.size(18.dp))
        }
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .clip(RoundedCornerShape(Spacing.s2))
            .clickable(role = Role.Button, onClick = onOpenCalendarTxt)
            .padding(horizontal = Spacing.s2)
            .testTag("todayOpenCalendar"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
    ) {
        Icon(painterResource(R.drawable.ic_kb_calendar), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
        Text(
            stringResource(R.string.kb_open_calendar_txt),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurface,
            modifier = Modifier.weight(1f),
        )
    }
}

/** "Friday 11 December" in the reader's language. */
private fun overLine(date: LocalDate, locale: Locale): String = date.format(overLineFormat(locale))

/** "Sunday 13 December" in the locale's own order; building it asks ICU for a pattern, so the week keeps one. */
private fun overLineFormat(locale: Locale): DateTimeFormatter =
    DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, "EEEEdMMMM"), locale)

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

internal fun weekOf(day: LocalDate, locale: Locale): List<LocalDate> {
    val first = day.with(java.time.temporal.TemporalAdjusters.previousOrSame(WeekFields.of(locale).firstDayOfWeek))
    return (0L..6L).map { first.plusDays(it) }
}

internal fun dailySuffix(body: String, line: String): String {
    val newline = if ("\r\n" in body) "\r\n" else "\n"
    return (if (body.isEmpty() || body.endsWith('\n')) "" else newline) + line + newline
}

@Composable
private fun WeekRow(week: List<LocalDate>, day: LocalDate, marked: Set<String>, locale: Locale, pick: (LocalDate) -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(Spacing.s4)
    BoxWithConstraints(Modifier.fillMaxWidth().testTag("todayWeek")) {
        val width = (maxWidth / 7).coerceIn(48.dp, 54.dp)
        val dayStyle = if (LocalDensity.current.fontScale > 1.15f || locale.language == "ar") {
            java.time.format.TextStyle.NARROW
        } else java.time.format.TextStyle.SHORT
        val format = remember(locale) { overLineFormat(locale) }
        Row(Modifier.horizontalScroll(rememberScrollState())) {
            week.forEach { date ->
                val chosen = date == day
                val hasEntry = date.toString() in marked
                val description = date.format(format) + if (hasEntry) ", " + stringResource(R.string.daily_marked) else ""
                val color = if (chosen) ink.onAccent else ink.onSurface
                Column(
                    Modifier.width(width).heightIn(min = 58.dp)
                        .selectable(chosen, role = Role.RadioButton) { pick(date) }
                        .padding(horizontal = 2.dp).clip(shape)
                        .background(if (chosen) ink.accent else Color.Transparent)
                        .then(if (chosen) Modifier.border(1.dp, ink.accent, shape) else Modifier)
                        .padding(vertical = 6.dp)
                        .semantics(mergeDescendants = true) { contentDescription = description }
                        .testTag("week-$date"),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Text(date.dayOfWeek.getDisplayName(dayStyle, locale),
                        style = MaterialTheme.typography.labelSmall, color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(String.format(locale, "%d", date.dayOfMonth), style = MaterialTheme.typography.titleMedium, color = color)
                    Box(Modifier.size(5.dp).background(if (hasEntry) color else Color.Transparent, CircleShape))
                }
            }
        }
    }
}

internal fun todayReady(sources: List<Result<*>?>): Boolean = sources.all { it?.isSuccess == true }

@Composable
internal fun TodayReadStatus(title: Int, loading: Boolean, source: String, retry: () -> Unit) {
    Column(Modifier.fillMaxWidth().testTag("todayRead$source"), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        SectionTitle(stringResource(title))
        if (loading) {
            org.inkstead.inkdesign.InkProgress(stringResource(R.string.round7_reading), null)
        } else {
            Text(stringResource(R.string.kb_action_failed), color = LocalInkColors.current.onSurface)
            InkButton(stringResource(R.string.kb_try_again), retry, modifier = Modifier.testTag("todayRetry$source"))
        }
    }
}
