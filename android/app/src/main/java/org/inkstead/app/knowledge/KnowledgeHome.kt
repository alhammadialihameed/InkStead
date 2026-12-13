// SPDX-License-Identifier: GPL-3.0-or-later

@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)

package org.inkstead.app.knowledge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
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
import org.inkstead.app.graph.GraphNode
import org.inkstead.app.graph.GraphDialog
import org.inkstead.app.lumen.knowledge.GraphMark
import org.inkstead.app.lumen.knowledge.label
import org.inkstead.app.encryption.LocalEncryption
import org.inkstead.app.encryption.EncryptionStatus
import org.inkstead.app.encryption.EncryptionText
import org.inkstead.app.markdown.visibleSources
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LinkRef
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.inkdesign.LumenTonalAction
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.DatabaseList
import org.inkstead.app.library.DatabaseSource
import org.inkstead.app.lumen.library.overview
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.tasks.TaskDates
import org.inkstead.inkdesign.LumenGlow
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.LumenTileHue
import org.inkstead.inkdesign.LumenSettingsTileLook
import org.inkstead.app.design.LocalEink
import org.inkstead.app.lumen.library.LumenLargeTitle
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.clip
import org.inkstead.app.ui.Place
import org.inkstead.app.ui.currentWidthClass
import org.inkstead.app.ui.WidthClass
import org.inkstead.inkdesign.LumenCanvas
import org.inkstead.inkdesign.lumenCard

private enum class Section(val title: Int, val icon: Int) {
    Graph(R.string.graph, R.drawable.ic_graph),
    Mentions(R.string.lk_mentions, R.drawable.ic_link),
    Daily(R.string.graph_show_daily_notes, R.drawable.ic_kb_calendar),
    Bases(R.string.lk_views, R.drawable.ic_kb_table),
}

@Composable
internal fun KnowledgeHome(repository: InkRepository, open: (String, Int?) -> Unit) {
    if (org.inkstead.app.design.LocalAppLocked.current) return
    key(repository, repository.librarySwitches, repository.encryptionRevision, LocalEncryption.current?.model?.status) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            KnowledgeContent(repository, open, WidthClass.of(maxWidth).hasSidePanels, stackGraph(maxWidth.value, maxHeight.value))
        }
    }
}

internal fun stackGraph(width: Float, height: Float) = width < 840 || height > width

@Composable
private fun KnowledgeContent(repository: InkRepository, open: (String, Int?) -> Unit, wide: Boolean, stacked: Boolean) {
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
    val status = LocalEncryption.current?.model?.status ?: EncryptionStatus.NONE
    val section = if (wide && choice == Section.Mentions) Section.Graph else choice ?: if (phone) null else Section.Graph
    val bases = if (section == null || section == Section.Bases) repository.overview(index = true) { baseSources() } else null
    val notes = if (section == Section.Graph || section == Section.Mentions) {
        val recent = repository.overview(repository.recentRevision, status) { recent(100).filter { it.visibleNote(status) } } ?: return
        if (recent.isFailure) {
            KbNotice(stringResource(R.string.kb_action_failed), warning = true)
            return
        }
        recent.getOrThrow()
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
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    item {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            LumenLargeTitle(stringResource(R.string.lumen_area_knowledge), null, Modifier.weight(1f))
                            KbIconButton(R.drawable.ic_search, stringResource(R.string.search), tag = "knowledgeSearch") {
                                KnowledgeNav.go(Place.Search)
                            }
                        }
                    }
                    item { TodayActions(repository, { open(it, null) }) { choice = Section.Daily } }
                    item { DatabaseHeading(stringResource(R.string.lk_explore)) }
                    item { Explore(repository, focus) { choice = it } }
                    item { DatabaseHeading(stringResource(R.string.lk_views)) }
                    databaseRows(repository, bases) { source, view -> selectedBase = source to view }
                }
                return@Column
            }
            if (phone) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    KbIconButton(R.drawable.ic_chevron_left, stringResource(R.string.back)) { choice = null }
                    Text(stringResource(section.title), style = MaterialTheme.typography.titleMedium, color = LocalInkColors.current.onSurface)
                }
            } else {
                KnowledgeHeader(section, wide) { choice = it }
            }
            when (section) {
                Section.Daily -> DailyCalendar(repository) { open(it, null) }
                Section.Bases -> LazyColumn(
                    modifier = Modifier.testTag(if (bases == null) "loadingDatabases" else "databaseList"),
                    contentPadding = PaddingValues(16.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    databaseRows(repository, bases) { source, view -> selectedBase = source to view }
                }
                Section.Graph, Section.Mentions -> if (path == null) {
                    KbNotice(stringResource(R.string.lk_no_notes), Modifier.padding(16.dp))
                    TodayCard { choice = Section.Daily }
                } else {
                    var picking by remember(section) { mutableStateOf(false) }
                    var expanded by remember { mutableStateOf(false) }
                    if (picking) InkBottomSheet(onDismissRequest = { picking = false }) {
                        LazyColumn(contentPadding = PaddingValues(12.dp)) {
                            items(notes, key = { it.path }) { note ->
                                HomeLink(R.drawable.ic_note, isolate(note.path), "centre-${note.path}", Modifier.fillMaxWidth()) {
                                    focus = note.path
                                    picking = false
                                }
                            }
                        }
                    }
                    fun openNode(node: GraphNode) {
                        expanded = false
                        if (node.kind == GraphNodeKind.Missing) {
                            openItem {
                                repository.io {
                                    resolveLink(node.path, path) ?: createNote(
                                        LibraryPaths.parentOf(path), requireNotNull(LibraryPaths.cleanName(node.path)),
                                    ).path
                                }
                            }
                        } else open(node.path, null)
                    }
                    if (expanded) GraphDialog(repository, path, LibraryPaths.stem(path), ::openNode) { expanded = false }
                    val inline = phone || stacked
                    @Composable
                    fun Graph(modifier: Modifier) {
                        GraphPanel(repository, path, modifier = modifier, onCentre = { focus = it },
                            onOpen = ::openNode, onPickCentre = { picking = true }, onExpand = { expanded = true }, embedded = inline)
                    }
                    when {
                        section == Section.Mentions -> Mentions(repository, path, open, pick = { picking = true })
                        inline -> BoxWithConstraints(Modifier.fillMaxSize()) {
                            val extra = (LocalDensity.current.fontScale - 1f).coerceAtLeast(0f)
                            val height = (maxHeight * 0.5f).coerceIn(320.dp, 600.dp) + 108.dp + 148.dp * extra
                            Mentions(repository, path, open, graph = { Graph(Modifier.fillMaxWidth().height(height)) })
                        }
                        else -> Row(Modifier.fillMaxWidth().weight(1f).testTag("knowledgeSplit")) {
                            Graph(Modifier.weight(3f).fillMaxHeight())
                            Box(Modifier.weight(2f).fillMaxHeight()) { Mentions(repository, path, open) }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun KnowledgeHeader(section: Section, wide: Boolean, choose: (Section) -> Unit) {
    val ink = LocalInkColors.current
    Column(Modifier.fillMaxWidth().background(ink.surfaceGrouped)) {
        Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
            Text(stringResource(R.string.lumen_area_knowledge), Modifier.semantics { heading() },
                style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
            Text(stringResource(R.string.lk_subtitle), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        }
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
            val tabs = buildList {
                add(Section.Graph)
                if (!wide) add(Section.Mentions)
                add(null)
                add(Section.Daily)
                add(Section.Bases)
            }
            tabs.forEach { tab ->
                val active = tab == section
                Column(
                    Modifier.weight(1f).heightIn(min = 48.dp)
                        .clickable(role = if (tab == null) Role.Button else Role.Tab) {
                            if (tab == null) KnowledgeNav.go(Place.Tags) else choose(tab)
                        }.semantics { if (tab != null) selected = active }.testTag("knowledge${tab?.name ?: "Tags"}"),
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Bottom,
                ) {
                    Text(stringResource(tab?.title ?: R.string.tags), Modifier.padding(8.dp), textAlign = TextAlign.Center,
                        style = MaterialTheme.typography.titleSmall, color = if (active) ink.accent else ink.onSurfaceMuted)
                    Spacer(Modifier.width(48.dp).height(3.dp).background(if (active) ink.accent else Color.Transparent, CircleShape))
                }
            }
        }
        Spacer(Modifier.fillMaxWidth().height(1.dp).background(ink.outline))
    }
}

@Composable
private fun Explore(repository: InkRepository, focus: String?, choose: (Section) -> Unit) {
    val status = LocalEncryption.current?.model?.status ?: EncryptionStatus.NONE
    val path = focus ?: repository.overview(repository.recentRevision, status) {
        recent(100).firstOrNull { it.visibleNote(status) }?.path
    }?.getOrNull()
    val counts = path?.let { target ->
        repository.overview(target, status, index = true) {
            val refs = visibleSources(backlinks(target), unlinkedMentions(target), status) { item(it) }
            refs.linked.size to refs.unlinked.size
        }?.getOrNull()
    }
    val tags = repository.overview(index = true) { tags().take(3).joinToString(" ") { isolate("#" + it.tag) } }?.getOrNull()
    Column(Modifier.clip(RoundedCornerShape(20.dp)), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        ExploreRow(R.drawable.ic_lumen_knowledge_hub, stringResource(R.string.graph), "knowledgeGraph", LumenTileHue.Blue,
            path?.let { stringResource(R.string.lk_around, isolate(LibraryPaths.stem(it))) }) { choose(Section.Graph) }
        ExploreRow(R.drawable.ic_link, stringResource(R.string.lk_all_mentions), "knowledgeMentions", LumenTileHue.Purple,
            counts?.let { stringResource(R.string.lk_counts, it.first, it.second) }) { choose(Section.Mentions) }
        ExploreRow(R.drawable.ic_kb_calendar, stringResource(R.string.graph_show_daily_notes), "knowledgeDaily", LumenTileHue.Green,
            stringResource(R.string.looks_symbol_calendar)) { choose(Section.Daily) }
        ExploreRow(R.drawable.ic_tag, stringResource(R.string.tags), "knowledgeTags", LumenTileHue.Orange, tags) { KnowledgeNav.go(Place.Tags) }
    }
}

@Composable
private fun ExploreRow(icon: Int, title: String, tag: String, hue: LumenTileHue, detail: String?, action: () -> Unit) {
    val ink = LocalInkColors.current
    val plain = LumenSettingsTileLook.isPlain(ink, LocalEink.current)
    Row(Modifier.fillMaxWidth().background(ink.surfaceRaised, RoundedCornerShape(4.dp))
        .clickable(role = Role.Button, onClick = action).testTag(tag).padding(horizontal = 16.dp, vertical = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(40.dp).background(if (plain) ink.accentContainer else hue.fill, CircleShape), contentAlignment = Alignment.Center) {
            Icon(painterResource(icon), null, tint = if (plain) ink.onAccentContainer else org.inkstead.app.design.InkTokens.light.onAccent)
        }
        Column(Modifier.weight(1f)) {
            Text(title, color = ink.onSurface, style = MaterialTheme.typography.bodyLarge)
            if (!detail.isNullOrBlank()) Text(detail, color = ink.onSurfaceMuted, style = MaterialTheme.typography.bodyMedium)
        }
        Icon(painterResource(R.drawable.ic_chevron_right), null, tint = ink.onSurfaceMuted)
    }
}

@Composable
private fun TodayActions(repository: InkRepository, open: (String) -> Unit, calendar: () -> Unit) {
    val date = LocalDate.now()
    val preview = repository.overview(date) { dayPreview(date.toString()) }
    val day = preview?.getOrNull()
    val ink = LocalInkColors.current
    val locale = LocalConfiguration.current.locales[0]
    val scope = rememberCoroutineScope()
    var creating by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val library = repository.librarySwitches
    val lock = repository.encryptionRevision
    val root = repository.libraryRoot
    fun current() = library == repository.librarySwitches && lock == repository.encryptionRevision && root == repository.libraryRoot
    LumenGlow(false, Modifier.fillMaxWidth().testTag("knowledgeToday")) {
        Text(stringResource(R.string.kb_daily_note), style = MaterialTheme.typography.labelLarge, color = ink.accent)
        Text(date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(locale)), Modifier.padding(vertical = 6.dp),
            style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, color = ink.onSurface)
        when {
            preview == null -> KbNotice(stringResource(R.string.lk_working))
            day == null -> KbNotice(stringResource(R.string.kb_action_failed), warning = true)
            day.locked -> KbNotice(stringResource(R.string.lk_day_locked))
            else -> {
                Text(when {
                    day.canCreate -> stringResource(R.string.lk_today_missing)
                    day.excerpt.isNotBlank() -> isolate(day.excerpt)
                    else -> stringResource(R.string.lk_day_counts, day.tasks, day.events)
                }, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
                Spacer(Modifier.height(12.dp))
                if (failed) KbNotice(stringResource(R.string.kb_action_failed), warning = true)
                if (day.canCreate) {
                    InkButton(stringResource(R.string.lk_create_today), {
                        if (!creating) {
                            creating = true
                            scope.launch {
                                try {
                                    val made = repository.know { check(current()); dailyNote(date.toString()) }
                                    if (current()) {
                                        repository.changed()
                                        open(made.path)
                                    }
                                } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                    throw cancelled
                                } catch (_: Exception) {
                                    failed = true
                                } finally {
                                    creating = false
                                }
                            }
                        }
                    }, Modifier.testTag("knowledgeCreateToday"), enabled = !creating, icon = painterResource(R.drawable.ic_plus))
                } else day.path?.let { InkButton(stringResource(R.string.kb_open_note), { open(it) }, Modifier.testTag("knowledgeOpenToday")) }
            }
        }
        LumenTonalAction(stringResource(R.string.looks_symbol_calendar), calendar, Modifier.testTag("knowledgeCalendar"),
            icon = painterResource(R.drawable.ic_kb_calendar))
    }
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
    repository: InkRepository,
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
    if (bases.sources.isEmpty()) item {
        KbNotice(stringResource(if (repository.indexWaiting) R.string.lk_indexing else R.string.lk_no_bases))
    }
    val rows = bases.sources.flatMap { base -> base.views.map { base to it } }
    items(rows.size, key = { "view-${rows[it].first.source}-${rows[it].second}" }) { index ->
        val (base, view) = rows[index]
        val count by produceState<Int?>(null, repository, repository.revision, repository.indexRevision, base.source, view) {
            // The core returns a page, not a total. Do not report a truncated page as a count.
            value = runCatching { repository.know { baseQuery(base.source, view, 0, 200) } }.getOrNull()
                ?.takeIf { it.unsupported == null && it.rows.size < 200 }?.rows?.size
        }
        val place = LibraryPaths.parentOf(base.path).ifEmpty { LibraryPaths.stem(base.path) }
        val detail = isolate(place) + (count?.let { " · " + pluralStringResource(R.plurals.note_count, it, it) } ?: "")
        val top = if (index == 0) 20.dp else 4.dp
        val bottom = if (index == rows.lastIndex) 20.dp else 4.dp
        Box(Modifier.clip(RoundedCornerShape(top, top, bottom, bottom))) {
            ExploreRow(R.drawable.ic_kb_table, isolate(view), "database-${base.source}-$view", LumenTileHue.Cobalt, detail) {
                select(base, view)
            }
        }
    }
    val unsupported = bases.sources.filter { it.views.isEmpty() }.distinctBy { it.path }
    items(unsupported, key = { "unsupported-${it.path}" }) { base ->
        HomeLink(R.drawable.ic_note, isolate(LibraryPaths.stem(base.path)) + " · " + stringResource(R.string.lk_text),
            "databaseText-${base.source}", Modifier.fillMaxWidth()) { select(base, null) }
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
private fun HomeLink(icon: Int, label: String, tag: String, modifier: Modifier = Modifier, action: () -> Unit) {
    val ink = LocalInkColors.current
    Row(modifier.lumenCard().heightIn(min = 48.dp).clickable(role = Role.Button, onClick = action)
        .testTag(tag).padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(icon), null, tint = ink.accent)
        Text(label, color = ink.onSurface, style = MaterialTheme.typography.titleSmall)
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
    val calendarCard: @Composable () -> Unit = {
        Column(Modifier.fillMaxWidth().lumenCard().padding(vertical = 12.dp)) {
            Row(Modifier.padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(month.format(DateTimeFormatter.ofPattern("LLLL yyyy", locale)), Modifier.weight(1f),
                    style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, color = LocalInkColors.current.onSurface)
                KbIconButton(R.drawable.ic_chevron_left, stringResource(R.string.kb_previous_month)) { select(selectedDay.minusMonths(1)) }
                KbIconButton(R.drawable.ic_chevron_right, stringResource(R.string.kb_next_month)) { select(selectedDay.plusMonths(1)) }
            }
            if (failed) KbNotice(stringResource(R.string.kb_action_failed), warning = true)
            val first = WeekFields.of(locale).firstDayOfWeek
            val ink = LocalInkColors.current
            val format = DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(locale)
            val numbers = java.text.NumberFormat.getIntegerInstance(locale)
            val hasNote = stringResource(R.string.lk_has_note)
            BoxWithConstraints(Modifier.fillMaxWidth()) {
                val calendarWidth = maxOf(maxWidth, 336.dp, 236.dp * LocalDensity.current.fontScale)
                Column(Modifier.horizontalScroll(rememberScrollState()).width(calendarWidth).testTag("knowledgeMonth")) {
                    Row {
                        repeat(7) { i ->
                            Text(first.plus(i.toLong()).getDisplayName(java.time.format.TextStyle.SHORT, locale).uppercase(locale),
                                style = MaterialTheme.typography.labelSmall,
                                modifier = Modifier.weight(1f), textAlign = TextAlign.Center, color = ink.onSurfaceMuted)
                        }
                    }
                    TaskDates.monthGrid(month, first).forEach { week ->
                        Row {
                            week.forEach { date ->
                                if (date == null) Spacer(Modifier.weight(1f)) else {
                                    val today = date == LocalDate.now()
                                    val marked = date in dates
                                    val chosen = date == selectedDay
                                    val description = date.format(format) + if (marked) ", $hasNote" else ""
                                    Box(
                                        Modifier.weight(1f).heightIn(min = 48.dp)
                                            .clickable(role = Role.Button) { select(date) }
                                            .semantics { contentDescription = description; selected = chosen }
                                            .testTag("day-$date"),
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        val foreground = when {
                                            chosen -> ink.onAccentFill
                                            today -> ink.accent
                                            else -> ink.onSurface
                                        }
                                        Column(
                                            Modifier.size(44.dp)
                                                .then(if (chosen) Modifier.background(ink.accentFill, CircleShape) else Modifier),
                                            horizontalAlignment = Alignment.CenterHorizontally,
                                            verticalArrangement = Arrangement.Center,
                                        ) {
                                            Text(numbers.format(date.dayOfMonth), color = foreground, fontWeight = FontWeight.SemiBold)
                                            Box(Modifier.size(5.dp).background(if (!marked) Color.Transparent else if (chosen) ink.onAccentFill else ink.accent, CircleShape))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Row(Modifier.padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Box(Modifier.size(5.dp).background(ink.accent, CircleShape))
                Text(stringResource(R.string.lk_day_key), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
        }
    }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        if (org.inkstead.app.lumen.knowledge.splitDaily(maxWidth.value)) {
            Row(
                Modifier.fillMaxSize().padding(16.dp).testTag("dayList"),
                horizontalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) { calendarCard() }
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) { DayCard(repository, selectedDay, open, ::select) }
            }
        } else {
            LazyColumn(
                Modifier.fillMaxWidth().testTag("dayList"),
                contentPadding = PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                item { calendarCard() }
                item { DayCard(repository, selectedDay, open, ::select) }
            }
        }
    }
}

private fun LibraryItem.visibleNote(status: EncryptionStatus): Boolean =
    kind == ItemKind.Note && !titleHidden && path !in status.lockedNotebooks &&
        LibraryPaths.ancestry(parent).none { it in status.lockedNotebooks } &&
        (status.unlocked || (!EncryptionText.isEncryptedNote(status, path) && !EncryptionText.keepsTextOnDevice(status, this)))

private data class Reference(val link: LinkRef, val source: LibraryItem)

@Composable
private fun Mentions(
    repository: InkRepository, path: String, open: (String, Int?) -> Unit,
    pick: (() -> Unit)? = null, graph: (@Composable () -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val status = LocalEncryption.current?.model?.status ?: EncryptionStatus.NONE
    val context = LocalContext.current
    val folder = remember(context) { KnowledgeSettings.forApp(context) }[KnowledgeSettings.DAILY_FOLDER]
    val loaded = repository.overview(path, status, index = true) {
        val sources = mutableMapOf<String, LibraryItem>()
        val visible = visibleSources(backlinks(path), unlinkedMentions(path), status) { name ->
            item(name).also { sources[name] = it }
        }
        listOf(R.string.backlinks to visible.linked, R.string.unlinked_mentions to visible.unlinked).map { (title, refs) ->
            title to refs.map { Reference(it, sources.getValue(it.sourcePath)) }
        }
    }
    val name = LibraryPaths.stem(path)
    LazyColumn(Modifier.fillMaxSize().testTag("knowledgeMentionsList"), contentPadding = PaddingValues(12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (graph != null) item(key = "graph") { graph() }
        item(key = "focus") {
            Column(Modifier.fillMaxWidth().lumenCard().testTag("knowledgeFocus").padding(16.dp)) {
                Text(stringResource(R.string.lk_centre), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
                Text(isolate(name), Modifier.then(if (pick != null) Modifier.clickable(role = Role.Button, onClick = pick)
                    .heightIn(min = 48.dp).wrapContentHeight().testTag("knowledgeCentre") else Modifier),
                    style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold, color = ink.onSurface)
                val place = LibraryPaths.parentOf(path).ifEmpty { stringResource(R.string.graph_top_level) }
                val kind = if (dailyDateOf(path, folder) != null) R.string.lk_daily_kind else R.string.lumen_graph_note
                Text(isolate(place) + " · " + stringResource(kind), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                FlowRow(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    LumenTonalAction(stringResource(R.string.kb_open_note), { open(path, null) },
                        Modifier.testTag("knowledgeOpenFocus"), icon = painterResource(R.drawable.ic_quick_open))
                    InkButton(stringResource(R.string.search), {
                        org.inkstead.app.ui.SearchRequest.query = name
                        KnowledgeNav.go(Place.Search)
                    }, Modifier.testTag("knowledgeSearchFocus"), InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_search))
                }
            }
        }
        if (loaded?.isFailure == true) item { KbNotice(stringResource(R.string.kb_action_failed), warning = true) }
        loaded?.getOrNull().orEmpty().forEach { (title, refs) ->
            item(key = title) { DatabaseHeading(stringResource(title) + " · " + java.text.NumberFormat.getIntegerInstance(
                LocalConfiguration.current.locales[0]).format(refs.size)) }
            // While the core still fills its index an empty list says nothing yet.
            if (refs.isEmpty()) item { KbNotice(stringResource(when {
                repository.indexWaiting -> R.string.lk_indexing
                title == R.string.backlinks -> R.string.empty_backlinks
                else -> R.string.unlinked_mentions_empty
            })) }
            items(refs.size, key = { "$title-${refs[it].link.sourcePath}-${refs[it].link.line}-$it" }) { index ->
                val (ref, source) = refs[index]
                val kind = when (source.kind) {
                    ItemKind.Note -> GraphNodeKind.Note
                    ItemKind.Notebook -> GraphNodeKind.Notebook
                    else -> GraphNodeKind.File
                }
                val daily = kind == GraphNodeKind.Note && dailyDateOf(source.path, folder) != null
                val place = source.parent.ifEmpty { stringResource(R.string.graph_top_level) }
                Column(Modifier.fillMaxWidth().lumenCard().clickable(role = Role.Button) { open(ref.sourcePath, ref.line) }
                    .testTag("knowledgeReference").padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        GraphMark(kind, false, legend = true, daily = daily)
                        Text(isolate(ref.sourceTitle), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, color = ink.onSurface)
                    }
                    Text(isolate(place) + " · " + stringResource(if (daily) R.string.lk_daily_kind else kind.label()),
                        style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    if (ref.context.isNotBlank()) {
                        val match = ref.context.indexOf(name, ignoreCase = true)
                        val quote = buildAnnotatedString {
                            append("“\u2068")
                            if (match < 0 || name.isEmpty() || title != R.string.backlinks) append(ref.context)
                            else {
                                append(ref.context.take(match))
                                val link = androidx.compose.ui.text.LinkAnnotation.Clickable(
                                    tag = "focus", styles = androidx.compose.ui.text.TextLinkStyles(style = SpanStyle(color = ink.accent)),
                                ) { open(path, null) }
                                pushLink(link)
                                append(ref.context.substring(match, match + name.length))
                                pop()
                                append(ref.context.drop(match + name.length))
                            }
                            append("\u2069”")
                        }
                        Text(quote, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
                    }
                }
            }
        }
    }
}
