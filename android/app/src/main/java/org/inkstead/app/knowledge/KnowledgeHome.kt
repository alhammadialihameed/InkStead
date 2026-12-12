// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.temporal.WeekFields
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.graph.GraphNodeKind
import org.inkstead.app.graph.GraphPanel
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.DatabaseList
import org.inkstead.app.library.DatabaseSource
import org.inkstead.app.lumen.library.overview
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.tasks.TaskDates
import org.inkstead.inkdesign.LumenGlow
import org.inkstead.inkdesign.LumenSurfaces
import org.inkstead.app.ui.Place
import org.inkstead.app.ui.currentWidthClass
import org.inkstead.app.ui.WidthClass
import org.inkstead.inkdesign.LumenCanvas
import org.inkstead.inkdesign.lumenCard

private enum class Section(val title: Int, val icon: Int) {
    Graph(R.string.graph, R.drawable.ic_graph),
    Mentions(R.string.lk_mentions, R.drawable.ic_link),
    Daily(R.string.graph_show_daily_notes, R.drawable.ic_kb_calendar),
    Bases(R.string.lk_bases, R.drawable.ic_kb_table),
}

@Composable
internal fun KnowledgeHome(repository: InkRepository, open: (String, Int?) -> Unit) {
    if (org.inkstead.app.design.LocalAppLocked.current) return
    key(repository, repository.librarySwitches, repository.encryptionRevision) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            KnowledgeContent(repository, open, WidthClass.of(maxWidth).hasSidePanels)
        }
    }
}

internal enum class LinkLayout { Graph, Mentions, Both }

internal fun linkLayout(wide: Boolean, mentions: Boolean) = when {
    wide -> LinkLayout.Both
    mentions -> LinkLayout.Mentions
    else -> LinkLayout.Graph
}

@Composable
private fun KnowledgeContent(repository: InkRepository, open: (String, Int?) -> Unit, wide: Boolean) {
    var choice by rememberSaveable { mutableStateOf<Section?>(null) }
    var focus by remember { mutableStateOf<String?>(null) }
    var selectedBase by remember(repository, repository.librarySwitches, repository.encryptionRevision) {
        mutableStateOf<Pair<DatabaseSource, String?>?>(null)
    }
    selectedBase?.let { (base, view) ->
        val back = { selectedBase = null }
        BackHandler(onBack = back)
        if (view == null) DatabaseText(repository, base.path, back)
        else BaseScreen(repository, base.source, onBack = back, onOpen = { open(it, null) }, initialView = view)
        return
    }
    val phone = currentWidthClass().isCompact
    val section = if (wide && choice == Section.Mentions) Section.Graph else choice ?: if (phone) null else Section.Graph
    val bases = if (section == null || section == Section.Bases) repository.overview { baseSources() } else null
    val notes = if (section == Section.Graph || section == Section.Mentions) {
        val recent = repository.overview(repository.recentRevision) { recent(100) } ?: return
        if (recent.isFailure) {
            KbNotice(stringResource(R.string.kb_action_failed), warning = true)
            return
        }
        recent.getOrThrow().filter { it.kind == ItemKind.Note && !it.titleHidden }
    } else emptyList()
    val path = focus ?: notes.firstOrNull()?.path
    val scope = rememberCoroutineScope()
    var failed by remember { mutableStateOf(false) }
    fun openItem(load: suspend () -> String) {
        scope.launch {
            failed = false
            runCatching { load() }.onSuccess {
                repository.changed()
                open(it, null)
            }.onFailure { failed = true }
        }
    }
    BackHandler(phone && section != null) { choice = null }
    LumenCanvas(Modifier.fillMaxSize().testTag("knowledgeHome")) {
        Column(Modifier.align(Alignment.TopCenter).widthIn(max = 1080.dp).fillMaxSize()) {
            if (failed) KbNotice(stringResource(R.string.kb_action_failed), warning = true)
            if (section == null) {
                LazyColumn(
                    modifier = Modifier.testTag(if (bases == null) "loadingDatabases" else "databaseList"),
                    contentPadding = PaddingValues(16.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    item { TodayCard { choice = Section.Daily } }
                    items(Section.entries.filter { it != Section.Bases }) { tab ->
                        HomeLink(tab.icon, stringResource(tab.title), "knowledge${tab.name}", Modifier.fillMaxWidth()) { choice = tab }
                    }
                    item { TagsLink(Modifier.fillMaxWidth()) }
                    item { DatabaseHeading(stringResource(R.string.lk_bases)) }
                    databaseRows(bases) { source, view -> selectedBase = source to view }
                }
                return@Column
            }
            Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(8.dp),
                horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                if (phone) {
                    KbIconButton(R.drawable.ic_chevron_left, stringResource(R.string.back)) { choice = null }
                    Text(stringResource(section.title), style = MaterialTheme.typography.titleMedium, color = LocalInkColors.current.onSurface)
                } else {
                    Section.entries.filterNot { wide && it == Section.Mentions }.forEach { tab ->
                        HomeLink(tab.icon, stringResource(tab.title), "knowledge${tab.name}", active = tab == section) { choice = tab }
                    }
                    TagsLink()
                }
            }
            when (section) {
                Section.Daily -> DailyCalendar(repository) { open(it, null) }
                Section.Bases -> LazyColumn(
                    modifier = Modifier.testTag(if (bases == null) "loadingDatabases" else "databaseList"),
                    contentPadding = PaddingValues(16.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    databaseRows(bases) { source, view -> selectedBase = source to view }
                }
                Section.Graph, Section.Mentions -> if (path == null) {
                    KbNotice(stringResource(R.string.lk_no_notes), Modifier.padding(16.dp))
                    TodayCard { choice = Section.Daily }
                } else {
                    var picking by remember(section) { mutableStateOf(false) }
                    HomeLink(R.drawable.ic_note, isolate(path), "knowledgeCentre", Modifier.fillMaxWidth().padding(horizontal = 12.dp)) { picking = !picking }
                    if (picking) {
                        LazyColumn(Modifier.heightIn(max = 240.dp), contentPadding = PaddingValues(12.dp)) {
                            items(notes, key = { it.path }) { note ->
                                HomeLink(R.drawable.ic_note, isolate(note.path), "centre-${note.path}", Modifier.fillMaxWidth()) {
                                    focus = note.path
                                    picking = false
                                }
                            }
                        }
                    } else key(path, repository.revision) {
                        @Composable
                        fun Graph(modifier: Modifier) {
                            GraphPanel(repository, path, modifier = modifier, onCentre = { focus = it }, onOpen = { node ->
                                if (node.kind == GraphNodeKind.Missing) {
                                    openItem {
                                        repository.io {
                                            resolveLink(node.path, path) ?: createNote(
                                                LibraryPaths.parentOf(path), requireNotNull(LibraryPaths.cleanName(node.path)),
                                            ).path
                                        }
                                    }
                                } else open(node.path, null)
                            })
                        }
                        when (linkLayout(wide, section == Section.Mentions)) {
                            LinkLayout.Graph -> Graph(Modifier.weight(1f))
                            LinkLayout.Mentions -> Mentions(repository, path, open)
                            LinkLayout.Both -> Row(Modifier.fillMaxWidth().weight(1f).testTag("knowledgeSplit")) {
                                Graph(Modifier.weight(3f).fillMaxHeight())
                                Column(Modifier.weight(2f).fillMaxHeight()) {
                                    KbSectionHeader(stringResource(R.string.lk_mentions))
                                    Mentions(repository, path, open)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun TagsLink(modifier: Modifier = Modifier) {
    HomeLink(R.drawable.ic_tag, stringResource(R.string.tags), "knowledgeTags", modifier) { KnowledgeNav.go(Place.Tags) }
}

@Composable
private fun DatabaseHeading(label: String) {
    Text(
        label,
        Modifier.padding(start = 4.dp, top = 12.dp, bottom = 4.dp).semantics { heading() },
        style = MaterialTheme.typography.titleSmall,
        color = LocalInkColors.current.onSurface,
    )
}

private fun androidx.compose.foundation.lazy.LazyListScope.databaseRows(
    result: Result<DatabaseList>?,
    select: (DatabaseSource, String?) -> Unit,
) {
    if (result == null) {
        item { KbNotice(stringResource(R.string.lk_working)) }
        return
    }
    val bases = result.getOrElse {
        item { KbNotice(stringResource(R.string.kb_action_failed), warning = true) }
        return
    }
    if (bases.hasSkipped) item { KbNotice(stringResource(R.string.lk_skipped, bases.locked, bases.unreadable)) }
    if (bases.sources.isEmpty()) item { KbNotice(stringResource(R.string.lk_no_bases)) }
    bases.sources.groupBy { it.path }.forEach { (path, sources) ->
        item { DatabaseHeading(isolate(LibraryPaths.stem(path))) }
        for (base in sources) {
            items(base.views) { view ->
                HomeLink(R.drawable.ic_kb_table, isolate(view), "database-${base.source}-$view", Modifier.fillMaxWidth()) {
                    select(base, view)
                }
            }
        }
        // Unsupported blocks in the same note share one text destination.
        sources.firstOrNull { it.views.isEmpty() }?.let { base ->
            item {
                HomeLink(R.drawable.ic_note, stringResource(R.string.lk_text), "databaseText-${base.source}", Modifier.fillMaxWidth()) {
                    select(base, null)
                }
            }
        }
    }
}

@Composable
private fun DatabaseText(repository: InkRepository, path: String, back: () -> Unit) {
    val read = repository.overview(path) { openNote(path).text().lines() }
    Column(Modifier.fillMaxSize()) {
        KbTopBar(isolate(path), onBack = back)
        when {
            read == null -> KbNotice(stringResource(R.string.lk_working))
            read.isFailure -> KbNotice(stringResource(R.string.kb_action_failed), warning = true)
            else -> SelectionContainer {
                LazyColumn(contentPadding = PaddingValues(16.dp)) {
                    items(read.getOrThrow()) { Text(it, color = LocalInkColors.current.onSurface) }
                }
            }
        }
    }
}

@Composable
private fun HomeLink(icon: Int, label: String, tag: String, modifier: Modifier = Modifier, active: Boolean? = null, action: () -> Unit) {
    val ink = LocalInkColors.current
    val edge = androidx.compose.foundation.shape.RoundedCornerShape(LumenSurfaces.cardRadius)
    val selectedStyle = if (active == true) Modifier.background(ink.accentContainer).border(1.dp, ink.accent, edge) else Modifier
    Row(modifier.lumenCard().then(selectedStyle)
        .heightIn(min = 48.dp).clickable(role = if (active == null) Role.Button else Role.Tab, onClick = action)
        .semantics { if (active != null) selected = active }.testTag(tag).padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(icon), null, tint = ink.accent)
        Text(label, color = if (active == true) ink.onAccentContainer else ink.onSurface, style = MaterialTheme.typography.titleSmall)
    }
}

@Composable
private fun TodayCard(pick: (LocalDate) -> Unit) {
    val locale = LocalConfiguration.current.locales[0]
    val date = LocalDate.now()
    val label = date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(locale))
    val ink = LocalInkColors.current
    LumenGlow(live = false, modifier = Modifier.fillMaxWidth().clickable(role = Role.Button) { pick(date) }.testTag("knowledgeToday")) {
        Icon(painterResource(R.drawable.ic_today), null, tint = ink.accent)
        Text(stringResource(R.string.kb_daily_note), style = MaterialTheme.typography.headlineSmall, color = ink.onSurface)
        Text(label, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
    }
}

@Composable
private fun DailyCalendar(repository: InkRepository, open: (String) -> Unit) {
    val locale = LocalConfiguration.current.locales[0]
    var month by rememberSaveable { mutableStateOf(YearMonth.now()) }
    var selectedDay by rememberSaveable { mutableStateOf(LocalDate.now()) }
    fun select(date: LocalDate) {
        selectedDay = date
        month = YearMonth.from(date)
    }
    var dates by remember(month, repository.librarySwitches, repository.encryptionRevision) { mutableStateOf(emptySet<LocalDate>()) }
    var failed by remember(month) { mutableStateOf(false) }
    LaunchedEffect(month, repository.librarySwitches, repository.encryptionRevision, repository.revision) {
        runCatching { repository.know { dailyNoteDates(month.toString()) }.map { LocalDate.parse(it.take(10)) }.toSet() }
            .onSuccess { dates = it; failed = false }.onFailure { failed = true }
    }
    LazyColumn(Modifier.widthIn(max = 560.dp).testTag("dayList"), contentPadding = PaddingValues(12.dp)) {
        item { TodayCard(::select) }
        item {
            Row(verticalAlignment = Alignment.CenterVertically) {
                KbIconButton(R.drawable.ic_chevron_left, stringResource(R.string.kb_previous_month)) { select(selectedDay.minusMonths(1)) }
                Text(month.format(DateTimeFormatter.ofPattern("LLLL yyyy", locale)), Modifier.weight(1f), color = LocalInkColors.current.onSurface)
                KbIconButton(R.drawable.ic_chevron_right, stringResource(R.string.kb_next_month)) { select(selectedDay.plusMonths(1)) }
            }
            if (failed) KbNotice(stringResource(R.string.kb_action_failed), warning = true)
            val first = WeekFields.of(locale).firstDayOfWeek
            val ink = LocalInkColors.current
            val format = DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(locale)
            val numbers = java.text.NumberFormat.getIntegerInstance(locale)
            val hasNote = stringResource(R.string.lk_has_note)
            BoxWithConstraints(Modifier.fillMaxWidth()) {
                val calendarWidth = maxOf(maxWidth, 336.dp)
                Column(Modifier.horizontalScroll(rememberScrollState()).width(calendarWidth).testTag("knowledgeMonth")) {
                    Row {
                        repeat(7) { i ->
                            Text(first.plus(i.toLong()).getDisplayName(java.time.format.TextStyle.NARROW, locale),
                                Modifier.weight(1f), textAlign = TextAlign.Center, color = ink.onSurfaceMuted)
                        }
                    }
                    TaskDates.monthGrid(month, first).forEach { week ->
                        Row {
                            week.forEach { date ->
                                if (date == null) Spacer(Modifier.weight(1f)) else {
                                    val today = date == LocalDate.now()
                                    val marked = date in dates
                                    val description = date.format(format) + if (marked) ", $hasNote" else ""
                                    Column(
                                        Modifier.weight(1f).heightIn(min = 48.dp)
                                            .then(if (today) Modifier.border(1.dp, ink.accent, CircleShape) else Modifier)
                                            .then(if (date == selectedDay) Modifier.background(ink.accentContainer, CircleShape) else Modifier)
                                            .clickable(role = Role.Button) { select(date) }
                                            .semantics { contentDescription = description; selected = date == selectedDay }
                                            .testTag("day-$date"),
                                        horizontalAlignment = Alignment.CenterHorizontally,
                                        verticalArrangement = Arrangement.Center,
                                    ) {
                                        Text(numbers.format(date.dayOfMonth), color = ink.onSurface)
                                        if (marked) Box(Modifier.size(5.dp).background(ink.accent, CircleShape))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        item { DayCard(repository, selectedDay, open, ::select) }
    }
}

@Composable
private fun Mentions(repository: InkRepository, path: String, open: (String, Int?) -> Unit) {
    val loaded = repository.overview(path) {
        listOf(R.string.backlinks to backlinks(path), R.string.unlinked_mentions to unlinkedMentions(path))
    }?.getOrDefault(emptyList()) ?: return
    LazyColumn(Modifier.testTag("knowledgeMentionsList"), contentPadding = PaddingValues(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        if (loaded.isEmpty()) item { KbNotice(stringResource(R.string.kb_action_failed), warning = true) }
        loaded.forEach { (title, refs) ->
            item { KbSectionHeader(stringResource(title), refs.size) }
            if (refs.isEmpty()) item { KbNotice(stringResource(if (title == R.string.backlinks) R.string.empty_backlinks else R.string.unlinked_mentions_empty)) }
            items(refs) { ref ->
                HomeLink(R.drawable.ic_link, isolate(ref.sourceTitle) + "\n" + isolate(ref.context), "knowledgeReference", Modifier.fillMaxWidth()) {
                    open(ref.sourcePath, ref.line)
                }
            }
        }
    }
}
