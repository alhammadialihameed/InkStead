// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.delay
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.SearchSyntax
import org.inkstead.app.library.Snippets
import org.inkstead.app.library.SwitcherRows
import org.inkstead.app.math.SearchMathBridge
import org.inkstead.app.search.HitPlace
import org.inkstead.app.search.HitSource
import org.inkstead.app.search.SearchGroup
import org.inkstead.app.search.SearchTab
import org.inkstead.app.search.SourceHit
import org.inkstead.app.search.SourceResults
import org.inkstead.app.search.placedOnPages

/** Results update while typing, after this pause (ORG-09). */
private const val DEBOUNCE_MS = 80L
private const val SEARCH_LIMIT = 200

/** A snippet with the matched words in bold on the highlighter's yellow, in dark ink in every theme. */
@Composable
fun snippetText(snippet: String): AnnotatedString {
    return buildAnnotatedString {
        for (part in Snippets.parts(snippet)) {
            if (part.match) {
                withStyle(SpanStyle(fontWeight = FontWeight.SemiBold, background = InkTokens.Ink.hlYellow, color = InkTokens.Ink.inkBlack)) {
                    append(part.text)
                }
            } else {
                append(part.text)
            }
        }
    }
}

/**
 * The search query and its last results. The app frame keeps it, so leaving Search (for another
 * place or a note opened from a hit) and coming back shows the same query, tab and results.
 */
@Stable
class SearchState(query: String = "") {
    var query by mutableStateOf(query)
    var results by mutableStateOf<SourceResults?>(null)
    var tab by mutableStateOf(SearchTab.All)

    /** Items whose hits are all shown ("N more" tapped). */
    var expanded by mutableStateOf<Set<String>>(emptySet())

    companion object {
        /** Only the query is saved; the results are searched again after process death. */
        val Saver: Saver<SearchState, String> = Saver(save = { it.query }, restore = { SearchState(it) })
    }
}

@Composable
fun rememberSearchState(): SearchState = rememberSaveable(saver = SearchState.Saver) { SearchState() }

/**
 * Search everything (ORG-09, 10, AUD-14, design flow 5): one field with query syntax, source
 * tabs with counts (All, Handwriting, Audio, PDF, Typed, Scans), kind chips that write the same
 * syntax, results grouped per item with where each hit is, and recent items for an empty query.
 * Without the M5 core it finds typed text and names only.
 */
@Composable
fun SearchScreen(
    repository: InkRepository,
    state: SearchState,
    onOpenHit: (SourceHit) -> Unit,
    onOpen: (LibraryItem) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val everywhere = SearchMathBridge.search != null
    var query by state::query
    var results by state::results
    var recent by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    val focus = remember { FocusRequester() }
    // The field keeps its own selection; coming back to Search puts the cursor at the end.
    var field by remember { mutableStateOf(TextFieldValue(query, TextRange(query.length))) }
    LaunchedEffect(query) {
        if (field.text != query) field = TextFieldValue(query, TextRange(query.length))
    }

    // Pages the background queue reads (HandwritingQueue) fill in as they finish, and the
    // "still being recognized" count goes down.
    val queue = org.inkstead.app.search.HandwritingQueue
    var searched by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(query, repository.revision, queue.finished) {
        if (query.isBlank()) {
            results = null
            searched = null
            recent = runCatching { repository.io { recent(20) } }.getOrDefault(emptyList())
            return@LaunchedEffect
        }
        delay(DEBOUNCE_MS)
        results = runCatching {
            repository.io {
                // A word on a scanned notebook page opens that page, boxed.
                SearchMathBridge.search?.search(this)?.searchAll(query, SEARCH_LIMIT)?.placedOnPages(repository::fileOf)
                    ?: SourceResults.fromTextHits(search(query, SEARCH_LIMIT))
            }
        }.getOrDefault(SourceResults.Empty)
        // A refresh for pages that finished keeps the items opened with "N more".
        if (searched != query) state.expanded = emptySet()
        searched = query
    }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }

    Column(modifier.fillMaxSize().testTag("search")) {
        OutlinedTextField(
            value = field,
            onValueChange = {
                field = it
                query = it.text
            },
            singleLine = true,
            placeholder = { Text(stringResource(if (everywhere) R.string.search_placeholder_everywhere else R.string.search_placeholder)) },
            leadingIcon = { Icon(painterResource(R.drawable.ic_search), contentDescription = null) },
            trailingIcon = {
                if (query.isNotEmpty()) {
                    IconButton(onClick = { query = "" }) {
                        Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.clear_search))
                    }
                }
            },
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = ink.accent, unfocusedBorderColor = ink.outline),
            shape = MaterialTheme.shapes.medium,
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                .focusRequester(focus)
                .testTag("searchField"),
        )
        val found = results
        if (everywhere && found != null && found.hits.isNotEmpty()) {
            SourceTabs(found.hits, state.tab) { state.tab = it }
        }
        KindChips(query) { query = it }
        repository.indexStatus?.takeIf { !it.ready }?.let { status ->
            Text(
                stringResource(R.string.search_indexing, status.percent),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s1),
            )
        }
        // The background queue reads waiting pages and pictures (Play build); without a recognizer
        // (F-Droid) they stay unread, so there is no "still being recognized" banner.
        // Pages with pictures not read yet are counted by the queue itself; the core counts handwriting.
        val waiting = (if (queue.recognizes) found?.pendingPages ?: 0 else 0) + (if (queue.readsPictures) queue.picturePages else 0)
        if (queue.runs && found != null && waiting > 0) PendingBanner(waiting, queue.pause)
        if (queue.runs && found != null && queue.closedNotebooks > 0) LockedNote()
        HorizontalDivider(color = ink.outline)
        val all = found?.hits.orEmpty()
        val shown = state.tab.filter(all)
        when {
            found == null && recent.isEmpty() -> EmptyState(stringResource(if (everywhere) R.string.search_hint_everywhere else R.string.search_hint), icon = R.drawable.ic_search)
            found == null -> LazyColumn(Modifier.fillMaxSize()) {
                item { SectionLabel(stringResource(R.string.recent)) }
                items(recent, key = { it.path }) { item ->
                    ItemRow(item, actions = null, onClick = { onOpen(item) }, showFolder = true)
                }
            }
            shown.isEmpty() -> EmptyState(
                icon = R.drawable.ic_search,
                text = if (all.isNotEmpty()) stringResource(R.string.search_nothing_in_tab) else stringResource(R.string.search_nothing_found, isolate(query.trim())),
                secondary = when {
                    all.isNotEmpty() -> stringResource(R.string.search_tab_all) to { state.tab = SearchTab.All }
                    SearchSyntax.kindOf(query) != null -> stringResource(R.string.search_clear_filters) to { query = SearchSyntax.toggleKind(query, SearchSyntax.kindOf(query)!!) }
                    else -> null
                },
            )
            else -> {
                // The items as cards in two columns on a wide screen, each filled in turn like
                // the prototype's.
                val groups = SearchGroup.group(shown)
                BoxWithConstraints(Modifier.fillMaxSize()) {
                    val columns = if (maxWidth >= 700.dp && LocalDensity.current.fontScale < 1.5f) 2 else 1
                    Column(
                        verticalArrangement = Arrangement.spacedBy(14.dp),
                        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 28.dp, vertical = Spacing.s3).testTag("searchResults"),
                    ) {
                        Text(
                            pluralStringResource(R.plurals.search_result_count, shown.size, shown.size),
                            style = MaterialTheme.typography.labelMedium,
                            color = ink.onSurfaceMuted,
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                            for (column in 0 until columns) {
                                Column(verticalArrangement = Arrangement.spacedBy(14.dp), modifier = Modifier.weight(1f)) {
                                    groups.filterIndexed { i, _ -> i % columns == column }.forEach { group ->
                                        key(group.path) {
                                            GroupCard(
                                                group,
                                                expanded = group.path in state.expanded,
                                                onMore = { state.expanded = state.expanded + group.path },
                                                onOpenHit = onOpenHit,
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** The source tabs of flow 5, each with its count; tabs without hits are dimmed. */
@Composable
private fun SourceTabs(hits: List<SourceHit>, current: SearchTab, onTab: (SearchTab) -> Unit) {
    val ink = LocalInkColors.current
    // The source tabs on one sunken track, the open one raised.
    Row(
        Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = Spacing.s4)
            .padding(bottom = Spacing.s2),
    ) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
            modifier = Modifier.background(ink.surfaceSunken, RoundedCornerShape(13.dp)).padding(Spacing.s1).testTag("sourceTabs"),
        ) {
            SearchTab.entries.forEach { tab ->
                val count = tab.count(hits)
                val selected = current == tab
                val enabled = count > 0 || tab == SearchTab.All || selected
                val shape = RoundedCornerShape(Radius.m)
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    modifier = Modifier
                        .heightIn(min = 36.dp)
                        .then(if (selected) Modifier.shadow(1.dp, shape).background(ink.surfaceRaised, shape) else Modifier)
                        .clip(shape)
                        .selectable(selected = selected, enabled = enabled, role = Role.Tab) { onTab(tab) }
                        .alpha(if (enabled) 1f else 0.5f)
                        .padding(horizontal = Spacing.s3)
                        .testTag("tab-${tab.name}"),
                ) {
                    Text(stringResource(tabLabel(tab)), style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface)
                    Text("$count", style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.Medium), color = ink.onSurfaceMuted)
                }
            }
        }
    }
}

private fun tabLabel(tab: SearchTab): Int = when (tab) {
    SearchTab.All -> R.string.search_tab_all
    SearchTab.Handwriting -> R.string.search_tab_handwriting
    SearchTab.Audio -> R.string.search_tab_audio
    SearchTab.Pdf -> R.string.search_tab_pdf
    SearchTab.Typed -> R.string.search_tab_typed
    SearchTab.Scans -> R.string.search_tab_scans
}

@Composable
private fun PendingBanner(pages: Int, pause: org.inkstead.app.search.QueuePause?) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.warningContainer,
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = Spacing.s4)
            .padding(bottom = Spacing.s2)
            .testTag("pendingBanner"),
    ) {
        val reason = pausedReason(pause)
        Text(
            pluralStringResource(R.plurals.search_pending_pages, pages, pages) + (reason?.let { " " + stringResource(it) } ?: ""),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurface,
            modifier = Modifier.padding(horizontal = Spacing.s3, vertical = 10.dp),
        )
    }
}

/** Why the count stands still, when the reason lasts. */
private fun pausedReason(pause: org.inkstead.app.search.QueuePause?): Int? = when (pause) {
    org.inkstead.app.search.QueuePause.Recording -> R.string.search_queue_paused_recording
    org.inkstead.app.search.QueuePause.BatterySaver -> R.string.search_queue_paused_battery_saver
    org.inkstead.app.search.QueuePause.Hot -> R.string.search_queue_paused_hot
    org.inkstead.app.search.QueuePause.Metered -> R.string.search_queue_paused_metered
    org.inkstead.app.search.QueuePause.WaitsForCharger -> R.string.search_queue_paused_waits_for_charger
    org.inkstead.app.search.QueuePause.Writing, org.inkstead.app.search.QueuePause.Touching,
    org.inkstead.app.search.QueuePause.Background, null -> null
}

/** Locked and encrypted notebooks are not read for search, so their handwriting is not found. */
@Composable
private fun LockedNote() {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = Spacing.s4 + Spacing.s3)
            .padding(bottom = Spacing.s2)
            .semantics(mergeDescendants = true) {}
            .testTag("searchLocked"),
    ) {
        Icon(painterResource(R.drawable.ic_lock), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
        Text(
            stringResource(R.string.search_queue_locked_note),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
        )
    }
}

@Composable
private fun KindChips(query: String, onQuery: (String) -> Unit) {
    val ink = LocalInkColors.current
    val current = SearchSyntax.kindOf(query)
    Row(
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = Spacing.s4)
            .padding(bottom = Spacing.s2),
    ) {
        listOf(
            "note" to R.string.filter_notes,
            "notebook" to R.string.filter_notebooks,
            "file" to R.string.filter_files,
        ).forEach { (kind, label) ->
            FilterChip(
                selected = current == kind,
                onClick = { onQuery(SearchSyntax.toggleKind(query, kind)) },
                label = { Text(stringResource(label)) },
                colors = FilterChipDefaults.filterChipColors(
                    selectedContainerColor = ink.accentContainer,
                    selectedLabelColor = ink.onAccentContainer,
                ),
                modifier = Modifier.testTag("chip-$kind"),
            )
        }
    }
}

/** One item as a card: its icon, name and folder and "N more", then up to three hits with where each one is. */
@Composable
private fun GroupCard(group: SearchGroup, expanded: Boolean, onMore: () -> Unit, onOpenHit: (SourceHit) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val shown = if (expanded) group.hits else group.hits.take(SearchGroup.SHOWN)
    val shape = RoundedCornerShape(Radius.l)
    Column(
        verticalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier
            .fillMaxWidth()
            .background(ink.surfaceRaised, shape)
            .border(1.dp, ink.outline.copy(alpha = 0.7f), shape)
            .padding(Spacing.s3),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            modifier = Modifier
                .fillMaxWidth()
                .clickable(role = Role.Button, onClick = { onOpenHit(group.hits[0]) })
                .padding(bottom = Spacing.s1)
                .testTag("hit-${group.title}"),
        ) {
            Box(contentAlignment = Alignment.Center, modifier = Modifier.size(34.dp).background(ink.accentContainer.copy(alpha = 0.5f), RoundedCornerShape(Radius.m))) {
                Icon(painterResource(iconFor(group.kind, group.path)), contentDescription = null, tint = ink.accent, modifier = Modifier.size(18.dp))
            }
            Column(Modifier.weight(1f)) {
                Text(group.title, style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(
                    folderLabel(context, LibraryPaths.parentOf(group.path)),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                )
            }
            val more = group.hits.size - shown.size
            if (more > 0) {
                Text(
                    pluralStringResource(R.plurals.search_more, more, more),
                    style = MaterialTheme.typography.labelLarge,
                    color = ink.accent,
                    modifier = Modifier
                        .clickable(role = Role.Button, onClick = onMore)
                        .padding(vertical = Spacing.s2, horizontal = Spacing.s1)
                        .testTag("more-${group.title}"),
                )
            }
        }
        for (hit in shown) {
            if (hit.source == HitSource.Title && hit.snippet.isBlank()) continue
            HitLine(hit) { onOpenHit(hit) }
        }
    }
}

@Composable
private fun HitLine(hit: SourceHit, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(Radius.m)
    Column(
        verticalArrangement = Arrangement.spacedBy(Spacing.s1),
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(ink.surface, shape)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 10.dp, vertical = Spacing.s2),
    ) {
        // Handwriting whose words have a place on the page shows as its ink, the words boxed
        // (flow 5, Search A1); a page read as a whole keeps the recognized words and says why.
        val handwriting = hit.source == HitSource.Handwriting && hit.kind == org.inkstead.app.library.ItemKind.Notebook
        val inkHit = if (handwriting) rememberHitInk(hit, org.inkstead.app.editor.LocalInkRepository.current) else null
        if (inkHit != null) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                HitInkStrip(inkHit, stringResource(R.string.search_hand_ink, snippetText(hit.snippet).text), Modifier.weight(1f, fill = false))
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                    Icon(painterResource(sourceIcon(hit)), contentDescription = null, tint = ink.accent, modifier = Modifier.size(14.dp))
                    Text(placeLabel(hit), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, maxLines = 1)
                }
            }
            if (hit.likely) {
                Text(stringResource(R.string.search_likely_reading), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
            }
            return@Column
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s1)) {
            Icon(painterResource(sourceIcon(hit)), contentDescription = null, tint = ink.accent, modifier = Modifier.size(14.dp))
            Text(placeLabel(hit), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, maxLines = 1)
        }
        if (handwriting && hit.boxes.isNotEmpty()) {
            Text(stringResource(R.string.search_hand_unplaced), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted, modifier = Modifier.testTag("hitUnplaced"))
        }
        if (hit.snippet.isNotBlank()) {
            Text(
                snippetText(hit.snippet),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurface,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
            )
        }
        if (hit.likely) {
            Text(stringResource(R.string.search_likely_reading), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
        }
    }
}

private fun sourceIcon(hit: SourceHit): Int = when (hit.source) {
    HitSource.Handwriting -> R.drawable.ic_kb_pen
    HitSource.Transcript -> R.drawable.ic_waveform
    HitSource.Pdf -> R.drawable.ic_pdf
    HitSource.Scan -> R.drawable.ic_camera
    HitSource.Text -> R.drawable.ic_text
    HitSource.Title -> iconFor(hit.kind, hit.path)
}

/** "Handwriting, p. 3", "Audio, 16:44", "Scan, photo", "PDF, p. 113", "Text, line 14". */
@Composable
private fun placeLabel(hit: SourceHit): String = when (val place = HitPlace.of(hit)) {
    is HitPlace.Handwriting -> place.page?.let { stringResource(R.string.search_place_handwriting_page, it) } ?: stringResource(R.string.search_tab_handwriting)
    is HitPlace.Scan -> place.page?.let { stringResource(R.string.search_place_scan_page, it) } ?: stringResource(R.string.search_place_scan_photo)
    is HitPlace.Pdf -> place.page?.let { stringResource(R.string.search_place_pdf_page, it) } ?: stringResource(R.string.search_tab_pdf)
    is HitPlace.Audio -> stringResource(R.string.search_place_audio, place.time)
    is HitPlace.Text -> stringResource(R.string.search_place_text_line, place.line)
    HitPlace.Title -> stringResource(R.string.search_place_name)
}

/**
 * The quick switcher (ORG-11): a floating panel with one field and a fuzzy match on names.
 * Empty, it lists recent items; with no note of exactly that name, "Create note" comes last.
 */
@Composable
fun QuickSwitcher(
    repository: InkRepository,
    onDismiss: () -> Unit,
    onOpen: (LibraryItem) -> Unit,
    onCreate: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    var field by remember { mutableStateOf(TextFieldValue("", TextRange.Zero)) }
    var results by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    var selected by remember { mutableStateOf(0) }
    val focus = remember { FocusRequester() }
    val query = field.text.trim()

    LaunchedEffect(query, repository.revision) {
        if (query.isNotEmpty()) delay(DEBOUNCE_MS)
        results = runCatching { repository.io { quickSwitch(query, 20) } }.getOrDefault(emptyList())
        selected = 0
    }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }

    // Rows: the matches, then "Create note" when no note has exactly that name.
    val rows = SwitcherRows.rows(query, results)
    val rowCount = rows.size
    fun activate(index: Int) {
        when (val row = rows.getOrNull(index)) {
            is SwitcherRows.Row.Open -> onOpen(row.item)
            is SwitcherRows.Row.Create -> onCreate(row.name)
            null -> Unit
        }
    }

    InkDialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = ink.surfaceRaised,
            shape = MaterialTheme.shapes.large,
            shadowElevation = 8.dp,
            modifier = Modifier
                .widthIn(max = 560.dp)
                .fillMaxWidth()
                .padding(Spacing.s4)
                .testTag("quickSwitcher"),
        ) {
            Column {
                OutlinedTextField(
                    value = field,
                    onValueChange = { field = it },
                    singleLine = true,
                    placeholder = { Text(stringResource(R.string.quick_switcher_placeholder)) },
                    leadingIcon = { Icon(painterResource(R.drawable.ic_search), contentDescription = null) },
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Go),
                    keyboardActions = KeyboardActions(onGo = { activate(selected) }),
                    colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = ink.accent, unfocusedBorderColor = ink.outline),
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(Spacing.s3)
                        .focusRequester(focus)
                        .onPreviewKeyEvent { e ->
                            if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                            when (e.key) {
                                Key.DirectionDown -> { selected = (selected + 1).coerceAtMost(rowCount - 1); true }
                                Key.DirectionUp -> { selected = (selected - 1).coerceAtLeast(0); true }
                                Key.Enter, Key.NumPadEnter -> { activate(selected); true }
                                Key.Escape -> { onDismiss(); true }
                                else -> false
                            }
                        }
                        .testTag("quickSwitcherField"),
                )
                if (query.isEmpty() && results.isNotEmpty()) SectionLabel(stringResource(R.string.recent))
                LazyColumn(Modifier.heightIn(max = 420.dp)) {
                    items(rows.size) { index ->
                        when (val row = rows[index]) {
                            is SwitcherRows.Row.Open -> SwitcherRow(
                                icon = iconFor(row.item.kind, row.item.path),
                                title = shownName(row.item),
                                detail = folderLabel(LocalContext.current, row.item.parent),
                                highlighted = selected == index,
                                onClick = { activate(index) },
                            )
                            is SwitcherRows.Row.Create -> SwitcherRow(
                                icon = R.drawable.ic_plus,
                                title = stringResource(R.string.create_note_named, isolate(row.name)),
                                detail = null,
                                highlighted = selected == index,
                                onClick = { activate(index) },
                            )
                        }
                    }
                }
                if (query.isNotEmpty() && rowCount == 0) {
                    Text(
                        stringResource(R.string.search_nothing_found, isolate(query)),
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(Spacing.s4),
                    )
                }
            }
        }
    }
}

@Composable
private fun SwitcherRow(icon: Int, title: String, detail: String?, highlighted: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        color = if (highlighted) ink.accentContainer else ink.surfaceRaised,
        contentColor = if (highlighted) ink.onAccentContainer else ink.onSurface,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .testTag("switch-$title"),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier
                .heightIn(min = 48.dp)
                .padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        ) {
            Icon(painterResource(icon), contentDescription = null)
            Text(title, style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            if (detail != null) {
                Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1)
            }
        }
    }
}
