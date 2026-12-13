// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.search

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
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
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.audio.AudioBridge
import org.inkstead.app.library.TagCount
import org.inkstead.app.library.CrossLibrarySearcher
import org.inkstead.app.ui.SearchFilters
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalAppLocked
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.LumenRoll
import org.inkstead.app.design.lumenStagger
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.library.CrossLibrarySearchOutcome
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.SavedSearch
import org.inkstead.app.library.SavedSearchHelper
import org.inkstead.app.library.ScopedSearchHit
import org.inkstead.app.library.SearchLibraryScope
import org.inkstead.app.library.SearchSyntax
import org.inkstead.app.math.SearchMathBridge
import org.inkstead.app.search.HitSource
import org.inkstead.app.search.SearchTab
import org.inkstead.app.search.SourceHit
import org.inkstead.app.search.SourceResults
import org.inkstead.app.ui.DEBOUNCE_MS
import org.inkstead.app.ui.EmptyState
import org.inkstead.app.ui.HitInkStrip
import org.inkstead.app.ui.ItemRow
import org.inkstead.app.ui.SaveSearchDialog
import org.inkstead.app.ui.SavedSearchRow
import org.inkstead.app.ui.SearchRequest
import org.inkstead.app.ui.SearchState
import org.inkstead.app.ui.folderLabel
import org.inkstead.app.ui.iconFor
import org.inkstead.app.ui.isolate
import org.inkstead.app.ui.placeLabel
import org.inkstead.app.ui.rememberHitInk
import org.inkstead.app.ui.searchLibraries
import org.inkstead.app.ui.snippetText
import org.inkstead.app.ui.sourceIcon
import org.inkstead.app.ui.sourceLabel
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkFilterChip
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenSettingsTile
import org.inkstead.inkdesign.LumenTileHue
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.activity.compose.LocalOnBackPressedDispatcherOwner
import org.inkstead.inkdesign.LumenTones
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.foundation.border
import org.inkstead.inkdesign.LumenCanvas
import org.inkstead.inkdesign.LumenSelectionPillRow
import org.inkstead.inkdesign.lumenCard

/** How long a fresh set of results keeps its stagger, so rows scrolled into view later simply are there. */
private const val STAGGER_WINDOW_MS = 800L

/**
 * Search in the Lumen design (lumen.search; boards Phone-Search, Tablet-Search, DS-Motion-SearchResults): the search
 * field, chips for the kinds the results hold and for All libraries, source tabs with counts, then one card per hit
 * with its match on the highlighter's yellow. The first six cards arrive one after another and the count rolls; with
 * Reduce motion they fade in together, in e-ink they are just there. An empty field shows the saved searches and the
 * recent items. It runs the same search as the screen without Lumen ([searchLibraries]) and adds nothing to it.
 */
@Composable
fun LumenSearchScreen(
    repository: InkRepository,
    state: SearchState,
    onOpenHit: (SourceHit) -> Unit,
    onOpen: (LibraryItem) -> Unit,
    modifier: Modifier = Modifier,
    onOpenScopedHit: ((ScopedSearchHit) -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val everywhere = SearchMathBridge.search != null
    val appLocked = LocalAppLocked.current
    val ownLibraryLabel = stringResource(R.string.search_own_library)
    // Speech stays out of SearchState.Saver, including subsequent filter changes.
    var spoken by remember(repository, appLocked) { mutableStateOf<SearchState?>(null) }
    val active = spoken ?: state
    var query by active::query
    var metadata by remember(repository, appLocked, active.libraryScope) { mutableStateOf(SearchMetadata()) }
    LaunchedEffect(repository, repository.revision, appLocked, active.libraryScope) {
        if (!appLocked) metadata = loadMetadata(repository, ownLibraryLabel, active.libraryScope)
    }
    LaunchedEffect(Unit) { SearchRequest.take()?.let { query = it } }

    var recent by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    var savedSearches by remember { mutableStateOf<List<SavedSearch>>(emptyList()) }
    var recentLoaded by remember { mutableStateOf(false) }
    // Whether the library holds anything at all: an empty one has nothing to search yet.
    var libraryEmpty by remember { mutableStateOf(false) }
    var savingDialog by remember(active) { mutableStateOf(false) }
    var editingSaved by remember { mutableStateOf<SavedSearch?>(null) }
    var savedMenuId by remember { mutableStateOf<String?>(null) }
    // The kind chip is this screen's own: it narrows what is shown, the query stays as typed.
    var kindName by rememberSaveable { mutableStateOf<String?>(null) }
    val kind = kindName?.let { name -> ItemKind.entries.firstOrNull { it.name == name } }
    val scope = rememberCoroutineScope()

    LaunchedEffect(repository.revision) {
        savedSearches = runCatching { repository.io { savedSearches() } }.getOrDefault(emptyList())
    }
    val focus = remember { FocusRequester() }
    var field by remember(active) { mutableStateOf(TextFieldValue(query, TextRange(query.length))) }
    LaunchedEffect(query) {
        if (field.text != query) field = TextFieldValue(query, TextRange(query.length))
    }

    val request = SearchRequestKey(query, active.libraryScope, appLocked)
    var completed by remember(repository, active, request) { mutableStateOf<SearchRequestKey?>(null) }
    val outcome = active.scopedOutcome.takeIf { completed == request }
    val hits = active.results?.hits.takeIf { outcome != null }
    LaunchedEffect(repository, active, request, repository.revision, repository.recentRevision) {
        if (query.isBlank()) {
            active.results = null
            active.scopedOutcome = null
            completed = null
            recent = runCatching { repository.io { recent(20) } }.getOrDefault(emptyList())
            libraryEmpty = recent.isEmpty() &&
                runCatching { repository.io { listFolder("", org.inkstead.app.library.SortOrder.Default) } }.getOrDefault(emptyList()).isEmpty()
            recentLoaded = true
            return@LaunchedEffect
        }
        delay(DEBOUNCE_MS)
        val result = searchLibraries(repository, request.scope, request.query, ownLibraryLabel, request.locked)
        ensureActive()
        active.scopedOutcome = result
        active.results = SourceResults(hits = result.hits.map { it.hit }, pendingPages = result.pendingPages)
        completed = request
    }
    val back = LocalOnBackPressedDispatcherOwner.current?.onBackPressedDispatcher
    val keyboard = androidx.compose.ui.platform.LocalSoftwareKeyboardController.current
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }

    LumenCanvas(modifier.fillMaxSize().testTag("search")) {
        BoxWithConstraints(Modifier.fillMaxSize().statusBarsPadding().testTag("lumenSearch")) {
            val side = if (maxWidth >= 600.dp) 28.dp else Spacing.s4
            Column(Modifier.fillMaxSize()) {
                val shape = RoundedCornerShape(50)
                val edge = if (LocalEink.current || !org.inkstead.inkdesign.LumenGlowLight.shows(ink)) {
                    Modifier.border(1.dp, ink.outlineStrong, shape)
                } else Modifier
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = side, vertical = Spacing.s2)
                        .background(LumenTones.searchSurface(ink), shape).then(edge).heightIn(min = 56.dp).padding(horizontal = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (back != null) InkIconButton(
                        painterResource(R.drawable.ic_back), stringResource(R.string.back),
                        { keyboard?.hide(); back.onBackPressed() }, Modifier.testTag("searchBack"),
                    )
                    BasicTextField(
                        value = field,
                        onValueChange = { field = it; query = it.text },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                        keyboardActions = KeyboardActions(onSearch = { keyboard?.hide() }),
                        cursorBrush = SolidColor(ink.accent),
                        textStyle = MaterialTheme.typography.bodyLarge.copy(color = ink.onSurface),
                        modifier = Modifier.weight(1f).focusRequester(focus).testTag("searchField"),
                        decorationBox = { input ->
                            Box(Modifier.fillMaxWidth().heightIn(min = 48.dp), contentAlignment = Alignment.CenterStart) {
                                if (field.text.isEmpty()) Text(
                                    stringResource(if (everywhere) R.string.search_placeholder_everywhere else R.string.search_placeholder),
                                    style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted,
                                )
                                input()
                            }
                        },
                    )
                    if (field.text.isNotEmpty()) InkIconButton(
                        painterResource(R.drawable.ic_close), stringResource(R.string.clear_search),
                        { field = TextFieldValue(""); query = "" }, Modifier.testTag("searchClear"),
                    )
                    if (!appLocked) VoiceSearch(repository, onLeave = { spoken = null }) { words ->
                        spoken = SearchState(listOf(query.trim(), words).filter { it.isNotBlank() }.joinToString(" ")).also {
                            it.libraryScope = active.libraryScope
                        }
                    }
                }
                if (spoken != null && query.isEmpty()) {
                    LaunchedEffect(active) {
                        state.query = ""
                        spoken = null
                    }
                }
                val raw = LumenSearchModel.deduplicate(outcome?.hits.orEmpty())
                var media by remember(query, active.libraryScope) { mutableStateOf<MediaFilter?>(null) }
                val available = MediaFilter.entries.filter { option -> raw.any { option.matches(it, metadata.audioPaths) } }
                val selected = media?.takeIf { it in available }
                val all = if (selected == null) raw else raw.filter { selected.matches(it, metadata.audioPaths) }
                val kinds = LumenSearchModel.kinds(all)
                val kindShown = LumenSearchModel.kindInUse(kind, all)
                SearchFilters(
                    query, { query = it }, hits, false, active.tab, { active.tab = it },
                    metadata.tags, hits?.size ?: 0, inlineMenus = true, knownFolders = metadata.folders, soft = true,
                    horizontalPadding = side,
                ) {
                    if (outcome != null) {
                        if (LumenSearchModel.needsKindChips(kinds, kindShown)) {
                            val options = listOf<ItemKind?>(null) + kinds
                            LumenSelectionPillRow(
                                options = options.map { stringResource(kindLabel(it)) },
                                selected = options.indexOf(kindShown).coerceAtLeast(0),
                                onSelect = { kindName = options[it]?.name },
                                fill = false,
                                tags = options.map { "lumenSearchKind-${it?.name ?: "All"}" },
                            )
                        }
                        available.forEach { option ->
                            val label = when (option) {
                                MediaFilter.Pdf -> R.string.lumen_lib_kind_pdfs
                                MediaFilter.Recording -> R.string.info_recordings
                                MediaFilter.HasAudio -> R.string.daily_has_audio
                            }
                            InkFilterChip(stringResource(label), selected == option, { enabled ->
                                media = if (enabled) option else null
                                kindName = null
                                active.tab = SearchTab.All
                            }, soft = true, modifier = Modifier.testTag("media-${option.name}"))
                        }
                        InkFilterChip(
                            label = stringResource(R.string.search_scope_all_libraries),
                            selected = active.libraryScope == SearchLibraryScope.AllLibraries,
                            onSelectedChange = { on -> active.libraryScope = if (on) SearchLibraryScope.AllLibraries else SearchLibraryScope.ThisLibrary },
                            modifier = Modifier.testTag("searchScopeAllLibraries"), soft = true,
                        )
                    }
                }
                when {
                    query.isBlank() -> Home(
                        everywhere = everywhere,
                        loaded = recentLoaded,
                        libraryEmpty = libraryEmpty,
                        recent = recent,
                        saved = savedSearches,
                        side = side,
                        savedMenuId = savedMenuId,
                        onSavedMenu = { savedMenuId = it },
                        onUseSaved = { query = SavedSearchHelper.toQuery(it) },
                        onRenameSaved = {
                            savedMenuId = null
                            editingSaved = it
                        },
                        onDeleteSaved = { saved ->
                            savedMenuId = null
                            scope.launch {
                                runCatching { repository.io { deleteSavedSearch(saved.id) } }.onSuccess { repository.changed() }
                            }
                        },
                        onOpen = onOpen,
                    )
                    outcome == null -> Text(
                        stringResource(R.string.doc_searching),
                        modifier = Modifier.padding(side).testTag("searchPending")
                            .semantics { liveRegion = LiveRegionMode.Polite },
                    )
                    else -> Results(
                        outcome = outcome,
                        query = query,
                        searched = request,
                        kindShown = kindShown,
                        all = all,
                        state = active,
                        side = side,
                        indexing = repository.indexStatus?.takeIf { !it.ready }?.percent,
                        onSave = if (spoken == null) ({ savingDialog = true }) else null,
                        onClearFilters = { query = SearchSyntax.withoutFilters(query) },
                        onOpenHit = { scoped ->
                            if (onOpenScopedHit != null) {
                                onOpenScopedHit(scoped)
                            } else if (scoped.isCurrentLibrary) {
                                onOpenHit(scoped.hit)
                            }
                        },
                    )
                }
            }
        }
    }

    if (savingDialog) {
        SaveSearchDialog(
            initialName = query.trim(),
            querySummary = query.trim(),
            title = stringResource(R.string.search_save_title),
            confirmLabel = stringResource(R.string.save),
            onDismiss = { savingDialog = false },
            onConfirm = { name ->
                savingDialog = false
                val draft = SavedSearchHelper.fromQuery(name = name, fullQuery = query)
                scope.launch { runCatching { repository.io { saveSearch(draft) } }.onSuccess { repository.changed() } }
            },
        )
    }
    editingSaved?.let { saved ->
        SaveSearchDialog(
            initialName = saved.name,
            querySummary = SavedSearchHelper.summary(saved),
            title = stringResource(R.string.saved_search_rename_title),
            confirmLabel = stringResource(R.string.rename),
            onDismiss = { editingSaved = null },
            onConfirm = { name ->
                editingSaved = null
                scope.launch {
                    runCatching { repository.io { saveSearch(saved.copy(name = name.trim())) } }.onSuccess { repository.changed() }
                }
            },
        )
    }
}

private data class SearchMetadata(
    val tags: List<TagCount> = emptyList(),
    val folders: Set<String> = emptySet(),
    val audioPaths: Map<String, Set<String>> = emptyMap(),
)

// Paths are relative to one library. A recording in one Physics.ink says nothing
// about a notebook of the same name in another library.
private suspend fun loadMetadata(
    repository: InkRepository, label: String, scope: SearchLibraryScope,
): SearchMetadata = repository.io {
    val targets = runCatching { CrossLibrarySearcher.registeredTargets(repository, label, unlocked = true) }
        .getOrDefault(emptyList())
    val counts = mutableListOf<TagCount>()
    val folders = mutableSetOf<String>()
    val audio = mutableMapOf<String, Set<String>>()
    for (target in targets) {
        if (target.isLocked || (!target.isCurrent && scope == SearchLibraryScope.ThisLibrary)) continue
        val handle = if (target.isCurrent) this else {
            runCatching { repository.core.openLibrary(target.path, null) }.getOrNull() ?: continue
        }
        counts += runCatching { handle.tags() }.getOrDefault(emptyList())
        val items = runCatching { handle.quickSwitch("", 500) }.getOrDefault(emptyList())
        items.filterNot { it.encrypted || it.titleHidden }.forEach {
            if (it.kind == ItemKind.Folder) folders.add(it.path)
            if (it.parent.isNotEmpty()) folders.add(it.parent)
        }
        audio[target.path] = runCatching {
            AudioBridge.support?.library(handle)?.audioUsage().orEmpty().filter { it.recordings > 0 }.map { it.path }.toSet()
        }.getOrDefault(emptySet())
    }
    val tags = counts.groupBy { it.tag }.map { (tag, grouped) -> TagCount(tag, grouped.sumOf { it.count }) }
    SearchMetadata(tags, folders, audio)
}

/** The empty field: what search finds, the saved searches and the recent items; an empty library shows the empty state. */
@Composable
private fun Home(
    everywhere: Boolean,
    loaded: Boolean,
    libraryEmpty: Boolean,
    recent: List<LibraryItem>,
    saved: List<SavedSearch>,
    side: androidx.compose.ui.unit.Dp,
    savedMenuId: String?,
    onSavedMenu: (String?) -> Unit,
    onUseSaved: (SavedSearch) -> Unit,
    onRenameSaved: (SavedSearch) -> Unit,
    onDeleteSaved: (SavedSearch) -> Unit,
    onOpen: (LibraryItem) -> Unit,
) {
    val ink = LocalInkColors.current
    // Until the library has answered, the intro shows alone: never a blank screen, never a wrong "nothing yet".
    if (loaded && libraryEmpty && saved.isEmpty()) {
        EmptyState(
            text = stringResource(R.string.lumen_search_nothing_yet),
            detail = stringResource(R.string.lumen_search_nothing_yet_detail),
            icon = R.drawable.ic_search,
            modifier = Modifier.testTag("lumenSearchNothingYet"),
        )
        return
    }
    LazyColumn(
        contentPadding = PaddingValues(start = side, end = side, bottom = Spacing.s6),
        modifier = Modifier.fillMaxSize().testTag("lumenSearchHome"),
    ) {
        item(key = "intro") {
            Text(
                stringResource(if (everywhere) R.string.search_hint_everywhere else R.string.search_hint),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(top = Spacing.s1, bottom = Spacing.s2),
            )
        }
        if (saved.isNotEmpty()) {
            item(key = "savedHeader") { SectionHeader(stringResource(R.string.saved_searches)) }
            item(key = "saved") {
                Column(Modifier.fillMaxWidth().lumenCard()) {
                    saved.forEachIndexed { i, s ->
                        if (i > 0) HorizontalDivider(color = ink.outline, modifier = Modifier.padding(start = 56.dp))
                        SavedSearchRow(
                            saved = s,
                            menuOpen = savedMenuId == s.id,
                            onMenuOpen = { onSavedMenu(s.id) },
                            onMenuDismiss = { onSavedMenu(null) },
                            onClick = { onUseSaved(s) },
                            onRename = { onRenameSaved(s) },
                            onDelete = { onDeleteSaved(s) },
                        )
                    }
                }
            }
        }
        if (recent.isNotEmpty()) {
            item(key = "recentHeader") { SectionHeader(stringResource(R.string.recent)) }
            item(key = "recent") {
                Column(Modifier.fillMaxWidth().lumenCard()) {
                    recent.forEachIndexed { i, item ->
                        if (i > 0) HorizontalDivider(color = ink.outline, modifier = Modifier.padding(start = 56.dp))
                        key(item.path) { ItemRow(item, actions = null, onClick = { onOpen(item) }, showFolder = true) }
                    }
                }
            }
        }
    }
}

@Composable
private fun SectionHeader(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
        color = LocalInkColors.current.onSurface,
        modifier = Modifier.padding(start = Spacing.s1, top = Spacing.s5, bottom = Spacing.s2).semantics { heading() },
    )
}

/** Chips, tabs, the rolling count and the cards of one search; or, with nothing to show, why and what to try. */
@Composable
private fun Results(
    outcome: CrossLibrarySearchOutcome,
    all: List<ScopedSearchHit>,
    query: String,
    searched: SearchRequestKey,
    kindShown: ItemKind?,
    state: SearchState,
    side: androidx.compose.ui.unit.Dp,
    indexing: Int?,
    onSave: (() -> Unit)?,
    onClearFilters: () -> Unit,
    onOpenHit: (ScopedSearchHit) -> Unit,
) {
    val ink = LocalInkColors.current
    val sources = LumenSearchModel.sources(all)
    val tab = LumenSearchModel.tabInUse(state.tab, all)
    val shown = LumenSearchModel.shown(all, kindShown, tab)

    SourceTabs(
        tabs = sources.filter { it == SearchTab.All || it == tab || LumenSearchModel.tabCount(all, kindShown, it) > 0 },
        selected = tab,
        count = { LumenSearchModel.tabCount(all, kindShown, it) },
        onSelect = { state.tab = it },
        side = side,
    )
    val badge = state.libraryScope == SearchLibraryScope.AllLibraries
    // A new query starts the stagger again; a refresh of the same query (an edit elsewhere) does not.
    key(searched) {
        var fresh by remember { mutableStateOf(true) }
        LaunchedEffect(Unit) {
            delay(STAGGER_WINDOW_MS)
            fresh = false
        }
        LazyColumn(
            verticalArrangement = Arrangement.spacedBy(10.dp),
            contentPadding = PaddingValues(start = side, end = side, bottom = Spacing.s6),
            modifier = Modifier.fillMaxSize().testTag("searchResults"),
        ) {
            if (shown.isNotEmpty()) item(key = "count") {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth().padding(top = Spacing.s3),
                ) {
                    LumenRoll(shown.size, modifier = Modifier.weight(1f)) { n ->
                        Text(
                            pluralStringResource(R.plurals.search_result_count, n, n),
                            style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold),
                            color = ink.onSurface,
                            modifier = Modifier.semantics { heading(); liveRegion = LiveRegionMode.Polite }.testTag("lumenSearchCount"),
                        )
                    }
                    if (onSave != null) InkButton(
                        text = stringResource(R.string.search_save_action),
                        onClick = onSave,
                        style = InkButtonStyle.Quiet,
                        icon = painterResource(R.drawable.ic_bookmark),
                        modifier = Modifier.testTag("saveSearchButton"),
                    )
                }
            }
            val coverage = SearchCoverage(indexing, outcome.skippedLockedLibraries)
            if (coverage.partial) item(key = "coverage") { CoverageNotices(coverage) }
            if (shown.isEmpty()) item(key = "empty") {
                EmptyState(
                    icon = R.drawable.ic_search,
                    text = stringResource(R.string.search_nothing_found, isolate(query.trim())),
                    detail = stringResource(R.string.search_nothing_detail),
                    secondary = when {
                        SearchSyntax.withoutFilters(query) != query.trim() -> stringResource(R.string.search_clear_filters) to onClearFilters
                        state.libraryScope == SearchLibraryScope.ThisLibrary -> stringResource(R.string.search_try_all_libraries) to { state.libraryScope = SearchLibraryScope.AllLibraries }
                        else -> null
                    },
                    modifier = Modifier.testTag("lumenSearchNoResults").semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
                )
            }
            itemsIndexed(shown, key = { _, it -> it.key }) { index, scoped ->
                ResultCard(
                    scoped = scoped,
                    libraryBadge = if (badge) scoped.libraryName else null,
                    onClick = { onOpenHit(scoped) },
                    modifier = if (fresh) Modifier.lumenStagger(index) else Modifier,
                )
            }
        }
    }
}

internal data class SearchRequestKey(val query: String, val scope: SearchLibraryScope, val locked: Boolean)

internal data class SearchCoverage(val indexing: Int?, val locked: Int) {
    val partial get() = indexing != null || locked > 0
}

@Composable
internal fun CoverageNotices(coverage: SearchCoverage) {
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        coverage.indexing?.let {
            Notice(R.drawable.ic_search, stringResource(R.string.search_indexing, it), Modifier.testTag("searchIndexing"))
        }
        if (coverage.locked > 0) {
            Notice(
                R.drawable.ic_lock,
                pluralStringResource(R.plurals.search_locked_libraries_skipped, coverage.locked, coverage.locked),
                Modifier.testTag("searchLockedLibrariesNotice"),
            )
        }
    }
}

private fun kindLabel(kind: ItemKind?): Int = when (kind) {
    null -> R.string.search_tab_all
    ItemKind.Notebook -> R.string.filter_notebooks
    ItemKind.Note -> R.string.filter_notes
    ItemKind.File -> R.string.filter_files
    ItemKind.Folder -> R.string.folders
}

/** The source tabs (board `se-tabs`): label and count, the chosen one underlined in the accent. */
@Composable
private fun SourceTabs(
    tabs: List<SearchTab>,
    selected: SearchTab,
    count: (SearchTab) -> Int,
    onSelect: (SearchTab) -> Unit,
    side: androidx.compose.ui.unit.Dp,
) {
    val ink = LocalInkColors.current
    Column(Modifier.fillMaxWidth()) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
            modifier = Modifier
                .fillMaxWidth()
                .horizontalScroll(rememberScrollState())
                .padding(horizontal = side)
                .testTag("lumenSearchTabs"),
        ) {
            Row(Modifier.selectableGroup()) {
                for (tab in tabs) {
                    val on = tab == selected
                    val bar = ink.accent
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .heightIn(min = 48.dp)
                            .selectable(selected = on, role = Role.Tab, onClick = { onSelect(tab) })
                            .drawBehind {
                                if (!on) return@drawBehind
                                val inset = 10.dp.toPx()
                                val h = 3.dp.toPx()
                                drawRoundRect(bar, Offset(inset, size.height - h), Size(size.width - inset * 2, h), CornerRadius(h, h))
                            }
                            .padding(horizontal = 14.dp)
                            .testTag("lumenSearchTab-${tab.name}"),
                    ) {
                        val label = stringResource(if (tab == SearchTab.All) R.string.search_tab_all else sourceLabel(tab))
                        Text(
                            buildAnnotatedString {
                                withStyle(SpanStyle(fontWeight = FontWeight.SemiBold)) { append(label) }
                                append(" ")
                                append(count(tab).toString())
                            },
                            style = MaterialTheme.typography.labelLarge,
                            color = if (on) ink.accent else ink.onSurfaceMuted,
                            maxLines = 1,
                        )
                    }
                }
            }
        }
        HorizontalDivider(color = ink.outline)
    }
}

/** A quiet line above the results (board `sc-ban mute`): indexing, libraries left out while locked. */
@Composable
private fun Notice(icon: Int, text: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(ink.surfaceSunken)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .semantics(mergeDescendants = true) {},
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
        Text(text, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
    }
}

/**
 * One hit as a card (board `se-res`): the item's icon, name and where the hit is, the source in small capitals, then
 * the line with the match on the highlighter's yellow, or the handwriting itself when its words have a place.
 */
@Composable
private fun ResultCard(scoped: ScopedSearchHit, libraryBadge: String?, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val hit = scoped.hit
    Column(
        verticalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = modifier
            .fillMaxWidth()
            .lumenCard()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.s4, vertical = 14.dp)
            .testTag("hit-${hit.title}"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            LumenSettingsTile(
                painterResource(if (hit.source == HitSource.Transcript) sourceIcon(hit) else iconFor(hit.kind, hit.path)),
                when {
                    hit.source == HitSource.Transcript -> LumenTileHue.Red
                    hit.kind == ItemKind.Note -> LumenTileHue.Cobalt
                    hit.kind == ItemKind.Folder -> LumenTileHue.Slate
                    else -> LumenTileHue.Orange
                },
            )
            Text(
                hit.title,
                style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold, textDirection = TextDirection.Content),
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            Text(
                if (LumenSearchModel.nameOnly(scoped)) folderLabel(context, LibraryPaths.parentOf(hit.path)) else placeLabel(hit),
                modifier = Modifier.widthIn(max = 128.dp),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Text(
                stringResource(sourceName(hit.source)).uppercase(),
                style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold, letterSpacing = 0.4.sp),
                color = ink.accent,
                maxLines = 1,
            )
            if (!libraryBadge.isNullOrBlank()) {
                Text(
                    libraryBadge,
                    style = MaterialTheme.typography.labelSmall,
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.widthIn(max = 200.dp).testTag("searchLibraryBadge"),
                )
            }
        }
        val handwriting = hit.source == HitSource.Handwriting && hit.kind == ItemKind.Notebook
        val inkHit = if (handwriting) rememberHitInk(hit, LocalInkRepository.current) else null
        when {
            inkHit != null -> HitInkStrip(inkHit, stringResource(R.string.search_hand_ink, snippetText(hit.snippet).text))
            hit.snippet.isNotBlank() -> Text(
                snippetText(hit.snippet),
                // A Latin line in an Arabic app (and the other way round) reads in its own direction.
                style = MaterialTheme.typography.bodyMedium.copy(textDirection = TextDirection.Content, lineHeight = 21.sp),
                color = ink.onSurface,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
            )
        }
        if (hit.likely) {
            Text(stringResource(R.string.search_likely_reading), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
}

/** The source's name on a card: the tab it belongs to, or Title for name-only hits. */
internal fun sourceName(source: HitSource): Int = when (source) {
    HitSource.Handwriting -> sourceLabel(SearchTab.Handwriting)
    HitSource.Transcript -> sourceLabel(SearchTab.Audio)
    HitSource.Pdf -> sourceLabel(SearchTab.Pdf)
    HitSource.Scan -> sourceLabel(SearchTab.Scans)
    HitSource.Text -> sourceLabel(SearchTab.Typed)
    HitSource.Title -> R.string.lumen_search_source_title
}
