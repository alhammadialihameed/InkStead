// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.lumen.knowledge.knowledgeOn
import org.inkstead.app.lumen.knowledge.knowledgeCard
import android.Manifest
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.foundation.layout.size
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.planner.CalendarEvents
import org.inkstead.app.planner.PlannerEvent
import org.inkstead.app.ui.FabClearance
import org.inkstead.app.ui.LocalNewAsFab
import org.inkstead.app.ui.NewFab
import org.inkstead.app.ui.NewFabItem
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.tasks.MonthGrid
import org.inkstead.app.tasks.Reminders
import org.inkstead.app.tasks.TaskGroups
import org.inkstead.app.tasks.TaskRow
import org.inkstead.app.tasks.setTaskDone
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.temporal.WeekFields
import java.util.Locale
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonRow
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkSwitch

/*
 * Daily notes (MD-12) and the Today place: today's note, what is due, today's calendar.txt
 * entries, and a month of daily notes.
 */

/** The date of a daily note from its path, when it is one. */
fun dailyDateOf(path: String, folder: String): LocalDate? {
    if (folder.isNotEmpty() && !path.startsWith("$folder/")) return null
    val name = LibraryPaths.fileName(path).removeSuffix(".md")
    return runCatching { LocalDate.parse(name.take(10)) }.getOrNull()
}

/** Formats a system calendar event's time span for the Today screen. */
internal object TodayCalendarEvents {
    private val timeFormat = DateTimeFormatter.ofPattern("HH:mm")

    fun dayRangeMs(date: LocalDate, zone: ZoneId = ZoneId.systemDefault()): Pair<Long, Long> {
        val start = date.atStartOfDay(zone).toInstant().toEpochMilli()
        val end = date.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
        return start to end
    }

    fun timeLabel(event: PlannerEvent, zone: ZoneId, allDayLabel: String): String {
        if (event.allDay) return allDayLabel
        val start = Instant.ofEpochMilli(event.startMs).atZone(zone).toLocalTime().format(timeFormat)
        val end = Instant.ofEpochMilli(event.endMs).atZone(zone).toLocalTime().format(timeFormat)
        return if (event.endMs > event.startMs) "$start–$end" else start
    }
}

/** Today: the daily note, what is due or overdue, the agenda, and the month. */
@Composable
fun TodayScreen(repository: InkRepository, onOpenPath: (String, Int?) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val settings = remember { KnowledgeSettings.forApp(context) }
    val locale = LocalConfiguration.current.locales[0]
    val today = LocalDate.now()
    val zone = ZoneId.systemDefault()
    var tasks by remember { mutableStateOf<List<TaskItem>>(emptyList()) }
    var agenda by remember { mutableStateOf<List<AgendaItem>>(emptyList()) }
    var showSystemCalendar by remember { mutableStateOf(settings.bool(KnowledgeSettings.TODAY_SHOW_CALENDAR)) }
    var systemEvents by remember { mutableStateOf<List<PlannerEvent>>(emptyList()) }
    var calendarPermissionTick by remember { mutableIntStateOf(0) }
    var todayMenu by remember { mutableStateOf(false) }
    var month by remember { mutableStateOf(YearMonth.from(today)) }
    var dates by remember { mutableStateOf<Set<LocalDate>>(emptySet()) }
    var revision by remember { mutableIntStateOf(0) }
    val calendarPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        calendarPermissionTick++
    }

    fun toggleSystemCalendar(enable: Boolean) {
        showSystemCalendar = enable
        settings.set(KnowledgeSettings.TODAY_SHOW_CALENDAR, enable)
        if (enable && !CalendarEvents.hasPermission(context)) {
            calendarPermission.launch(Manifest.permission.READ_CALENDAR)
        }
    }

    fun openCalendarTxt() {
        onOpenPath(settings[KnowledgeSettings.CALENDAR_PATH], null)
    }

    LaunchedEffect(repository.revision, revision) {
        runCatching {
            repository.know {
                tasks(TaskFilter()).filter { t -> TaskGroups.dateOf(t)?.let { !it.isAfter(today) } == true } to
                    agenda(today.toString(), today.toString()).filter { it.source == "calendar" }
            }
        }.onSuccess { (t, a) ->
            tasks = t
            agenda = a
        }
    }
    LaunchedEffect(showSystemCalendar, today, calendarPermissionTick) {
        if (!showSystemCalendar || !CalendarEvents.hasPermission(context)) {
            systemEvents = emptyList()
            return@LaunchedEffect
        }
        val (fromMs, toMs) = TodayCalendarEvents.dayRangeMs(today, zone)
        systemEvents = withContext(Dispatchers.IO) {
            CalendarEvents.events(context, fromMs, toMs)
        }
    }
    LaunchedEffect(month, repository.revision) {
        dates = runCatching { repository.know { dailyNoteDates(month.toString()) } }.getOrDefault(emptyList())
            .mapNotNull { runCatching { LocalDate.parse(it.take(10)) }.getOrNull() }.toSet()
    }

    fun openDaily(date: LocalDate) {
        scope.launch {
            runCatching { repository.know { dailyNote(if (date == today) "" else date.toString()) } }.onSuccess {
                repository.changed()
                onOpenPath(it.path, null)
            }
        }
    }

    val fab = LocalNewAsFab.current
    Box(modifier.fillMaxSize()) {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s4),
            modifier = Modifier
                .fillMaxSize()
                .background(ink.surface)
                .verticalScroll(rememberScrollState())
                .padding(start = Spacing.s4, top = Spacing.s4, end = Spacing.s4, bottom = if (fab) FabClearance else Spacing.s4)
                .testTag("todayScreen"),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth().widthIn(max = 720.dp),
            ) {
                Text(
                    today.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(locale)),
                    style = MaterialTheme.typography.headlineSmall.copy(fontFamily = ReadingFont),
                    color = ink.onSurface,
                    modifier = Modifier.weight(1f).semantics { heading() },
                )
                Box {
                    KbIconButton(R.drawable.ic_more, stringResource(R.string.more), tag = "todayMenu") { todayMenu = true }
                    InkDropdownMenu(expanded = todayMenu, onDismissRequest = { todayMenu = false }) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.kb_today_show_calendar)) },
                            trailingIcon = { if (showSystemCalendar) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                            onClick = {
                                todayMenu = false
                                toggleSystemCalendar(!showSystemCalendar)
                            },
                            modifier = Modifier.testTag("todayShowCalendar"),
                        )
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.kb_open_calendar_txt)) },
                            onClick = {
                                todayMenu = false
                                openCalendarTxt()
                            },
                            modifier = Modifier.testTag("todayOpenCalendar"),
                        )
                    }
                }
            }
            // T9 (Ali 2026-11-27): this week as a strip at the top; a day opens its daily note.
            WeekStrip(today, locale, dates, onPick = ::openDaily)
            // Today's note.
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier
                    .fillMaxWidth()
                    .widthIn(max = 720.dp)
                    .background(ink.accentContainer, RoundedCornerShape(InkTokens.Radius.m))
                    .clickable(role = Role.Button) { openDaily(today) }
                    .padding(Spacing.s4)
                    .testTag("openDaily"),
            ) {
                Icon(painterResource(R.drawable.ic_note), contentDescription = null, tint = ink.onAccentContainer)
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.kb_daily_note), style = MaterialTheme.typography.titleSmall, color = ink.onAccentContainer)
                    Text(
                        stringResource(if (today in dates) R.string.kb_daily_continue else R.string.kb_daily_start),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onAccentContainer,
                    )
                }
                Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = ink.onAccentContainer)
            }
            // Due and overdue.
            Column(Modifier.widthIn(max = 720.dp)) {
                KbSectionHeader(stringResource(R.string.kb_due_today), tasks.size)
                if (tasks.isEmpty()) {
                    Text(stringResource(R.string.kb_nothing_due), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(horizontal = Spacing.s4))
                }
                tasks.forEach { task ->
                    TaskRow(
                        repository = repository,
                        revision = repository.revision,
                        task = task,
                        today = today,
                        notificationsOn = org.inkstead.app.tasks.Reminders.notificationsOn(context),
                        onToggle = {
                            scope.launch {
                                runCatching { repository.setTaskDone(task, !task.done) }
                                repository.changed()
                                revision++
                                Reminders.reschedule(context)
                            }
                        },
                        onOpen = { onOpenPath(task.path, task.line) },
                        onDate = null,
                    )
                }
            }
            if (agenda.isNotEmpty() || systemEvents.isNotEmpty()) {
                val allDayLabel = stringResource(R.string.kb_all_day)
                Column(Modifier.widthIn(max = 720.dp)) {
                    KbSectionHeader(stringResource(R.string.kb_calendar_today), agenda.size + systemEvents.size)
                    agenda.forEach { a ->
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable(role = Role.Button) { onOpenPath(a.path, a.line) }
                                .padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                        ) {
                            Text(
                                listOfNotNull(a.start, a.end).joinToString("–").ifEmpty { allDayLabel },
                                style = MaterialTheme.typography.labelLarge,
                                color = ink.accent,
                                modifier = Modifier.widthIn(min = 88.dp),
                            )
                            Text(a.title, style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont), color = ink.onSurface)
                        }
                    }
                    systemEvents.forEach { event ->
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                                .testTag("todaySystemEvent:${event.id}"),
                        ) {
                            Text(
                                TodayCalendarEvents.timeLabel(event, zone, allDayLabel),
                                style = MaterialTheme.typography.labelLarge,
                                color = ink.accent,
                                modifier = Modifier.widthIn(min = 88.dp),
                            )
                            Text(event.title, style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont), color = ink.onSurface)
                        }
                    }
                }
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier.fillMaxWidth().widthIn(max = 720.dp).padding(horizontal = Spacing.s2),
            ) {
                Text(
                    stringResource(R.string.kb_today_show_calendar),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurface,
                    modifier = Modifier.weight(1f),
                )
                InkSwitch(
                    checked = showSystemCalendar,
                    onCheckedChange = ::toggleSystemCalendar,
                    modifier = Modifier.testTag("todayShowCalendarSwitch"),
                )
            }
            // The month of daily notes behind "Go to a date…", and "Open calendar.txt".
            var monthOpen by remember { mutableStateOf(false) }
            InkButtonRow {
                InkButton(
                    stringResource(R.string.kb_go_to_date),
                    { monthOpen = true },
                    style = InkButtonStyle.Quiet,
                    modifier = Modifier.testTag("todayGoToDate"),
                )
                InkButton(
                    stringResource(R.string.kb_open_calendar_txt),
                    ::openCalendarTxt,
                    style = InkButtonStyle.Quiet,
                    modifier = Modifier.testTag("todayOpenCalendarButton"),
                )
            }
            if (monthOpen) {
                org.inkstead.app.design.InkAlertDialog(
                    onDismissRequest = { monthOpen = false },
                    title = { Text(stringResource(R.string.kb_go_to_date)) },
                    text = {
                        Column {
                            MonthHeader(month, locale, onMonth = { month = it })
                            MonthGrid(month, WeekFields.of(locale).firstDayOfWeek, locale, selected = null, today = today, marked = dates, onPick = { d ->
                                monthOpen = false
                                openDaily(d)
                            })
                        }
                    },
                    confirmButton = {},
                    dismissButton = { org.inkstead.inkdesign.InkButton(stringResource(R.string.cancel), { monthOpen = false }, style = org.inkstead.inkdesign.InkButtonStyle.Quiet) },
                )
            }
        }
        // #312: on the phone New is a FAB (P3 A) with what the iPad's Today makes: today's note,
        // and a capture written or typed (Photo has no capture on Android yet).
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

@Composable
private fun MonthHeader(month: YearMonth, locale: Locale, onMonth: (YearMonth) -> Unit) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(
            month.atDay(1).format(DateTimeFormatter.ofPattern("LLLL yyyy", locale)),
            style = MaterialTheme.typography.titleSmall,
            color = ink.onSurface,
            modifier = Modifier.weight(1f).padding(start = Spacing.s2),
        )
        KbIconButton(R.drawable.ic_chevron_left, stringResource(R.string.kb_previous_month)) { onMonth(month.minusMonths(1)) }
        KbIconButton(R.drawable.ic_chevron_right, stringResource(R.string.kb_next_month)) { onMonth(month.plusMonths(1)) }
    }
}

/**
 * The bar above a daily note: the day before, a month of daily notes, the day after (MD-12).
 * Shown when the note's name is a date in the daily notes folder.
 */
@Composable
fun DailyNoteHeader(repository: InkRepository, path: String, date: LocalDate, onOpenPath: (String) -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val locale = LocalConfiguration.current.locales[0]
    var calendar by remember { mutableStateOf(false) }
    // The day the bar shows: the open note's, or a day without a note (Ali 2026-11-26, M10: browsing makes no files).
    val previewDays = knowledgeOn
    var shown by remember(date, path, repository.librarySwitches, repository.encryptionRevision) { mutableStateOf(date) }
    fun step(n: Int) {
        val target = shown.plusDays(n.toLong())
        if (previewDays || target == date) {
            shown = target
            return
        }
        scope.launch {
            val has = runCatching { repository.know { dailyNoteDates(YearMonth.from(target).toString()) } }.getOrDefault(emptyList())
                .any { it.take(10) == target.toString() }
            if (has) {
                runCatching { repository.know { dailyNote(target.toString()) } }.onSuccess { onOpenPath(it.path) }
            } else {
                shown = target
            }
        }
    }
    fun create(day: LocalDate) {
        scope.launch {
            runCatching { repository.know { dailyNote(day.toString()) } }
                .onSuccess {
                    repository.changed()
                    onOpenPath(it.path)
                }
        }
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .then(if (knowledgeOn) Modifier.knowledgeCard() else Modifier.background(ink.surfaceSunken))
            .padding(horizontal = Spacing.s2)
            .heightIn(min = if (knowledgeOn) 48.dp else 44.dp)
            .testTag("dailyHeader"),
    ) {
        KbIconButton(R.drawable.ic_chevron_left, stringResource(R.string.kb_previous_day), tag = "dailyPrevious") { step(-1) }
        Text(
            shown.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(locale)),
            style = if (knowledgeOn) MaterialTheme.typography.titleSmall else MaterialTheme.typography.labelLarge,
            color = ink.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f).padding(horizontal = Spacing.s2),
        )
        KbIconButton(R.drawable.ic_kb_calendar, stringResource(R.string.kb_daily_calendar), tag = "dailyCalendar") { calendar = true }
        KbIconButton(R.drawable.ic_chevron_right, stringResource(R.string.kb_next_day), tag = "dailyNext") { step(1) }
    }
    if (shown != date && previewDays) {
        DayCard(repository, shown, onOpenPath)
    } else if (shown != date) {
        // `f3_md_daily_next`: a day without a note, and the way to make it.
        val day = shown.format(DateTimeFormatter.ofPattern("EEEE d MMMM", locale))
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth().then(if (knowledgeOn) Modifier.knowledgeCard() else Modifier.background(ink.surfaceSunken)).padding(horizontal = Spacing.s4, vertical = Spacing.s3).testTag("dailyEmpty"),
        ) {
            Text(stringResource(R.string.md_daily_none, day), style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
            Text(stringResource(R.string.md_daily_none_line), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            org.inkstead.inkdesign.InkButton(stringResource(R.string.md_daily_create), { create(shown) }, modifier = Modifier.testTag("dailyCreate"))
        }
    }
    if (calendar) {
        var month by remember { mutableStateOf(YearMonth.from(date)) }
        var dates by remember { mutableStateOf<Set<LocalDate>>(emptySet()) }
        LaunchedEffect(month) {
            dates = runCatching { repository.know { dailyNoteDates(month.toString()) } }.getOrDefault(emptyList())
                .mapNotNull { runCatching { LocalDate.parse(it.take(10)) }.getOrNull() }.toSet()
        }
        InkAlertDialog(
            onDismissRequest = { calendar = false },
            title = { MonthHeader(month, locale, onMonth = { month = it }) },
            text = {
                Box(Modifier.widthIn(max = 360.dp)) {
                    MonthGrid(month, WeekFields.of(locale).firstDayOfWeek, locale, selected = date, today = LocalDate.now(), marked = dates, onPick = { d ->
                        calendar = false
                        if (previewDays) shown = d else scope.launch {
                            runCatching { repository.know { dailyNote(d.toString()) } }.onSuccess {
                                repository.changed()
                                onOpenPath(it.path)
                            }
                        }
                    })
                }
            },
            confirmButton = { InkButton(stringResource(R.string.close), { calendar = false }, style = InkButtonStyle.Quiet) },
        )
    }
    HorizontalDivider(color = ink.outline)
}

/** This week, a day per cell: the short weekday, the date, a dot under a day with a daily note; today is filled (T9). */
@Composable
private fun WeekStrip(today: LocalDate, locale: Locale, marked: Set<LocalDate>, onPick: (LocalDate) -> Unit) {
    val ink = LocalInkColors.current
    val first = today.with(java.time.temporal.TemporalAdjusters.previousOrSame(WeekFields.of(locale).firstDayOfWeek))
    val long = DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(locale)
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s1), modifier = Modifier.fillMaxWidth().widthIn(max = 720.dp).testTag("todayWeek")) {
        (0L until 7L).map { first.plusDays(it) }.forEach { day ->
            val isToday = day == today
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(InkTokens.Radius.m))
                    .background(if (isToday) ink.accent else ink.surfaceSunken)
                    .clickable(role = Role.Button, onClickLabel = long.format(day)) { onPick(day) }
                    .heightIn(min = 56.dp)
                    .padding(vertical = Spacing.s2)
                    .semantics(mergeDescendants = true) { contentDescription = long.format(day) },
            ) {
                Text(
                    day.dayOfWeek.getDisplayName(java.time.format.TextStyle.SHORT, locale),
                    style = MaterialTheme.typography.labelSmall,
                    color = if (isToday) ink.onAccent else ink.onSurfaceMuted,
                )
                Text(
                    day.dayOfMonth.toString(),
                    style = MaterialTheme.typography.titleMedium,
                    color = if (isToday) ink.onAccent else ink.onSurface,
                )
                Box(
                    Modifier
                        .padding(top = 2.dp)
                        .size(5.dp)
                        .clip(androidx.compose.foundation.shape.CircleShape)
                        .background(if (day in marked) (if (isToday) ink.onAccent else ink.accent) else androidx.compose.ui.graphics.Color.Transparent),
                )
            }
        }
    }
}
