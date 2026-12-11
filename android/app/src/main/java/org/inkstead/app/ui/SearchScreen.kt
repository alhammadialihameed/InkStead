// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.inkstead.inkdesign.SearchResultTokens
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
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
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.CrossLibrarySearchOutcome
import org.inkstead.app.library.CrossLibrarySearcher
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.QuickSwitcherCommand
import org.inkstead.app.library.SavedSearch
import org.inkstead.app.library.SavedSearchHelper
import org.inkstead.app.library.ScopedSearchGroup
import org.inkstead.app.library.ScopedSearchHit
import org.inkstead.app.library.SearchFilterMatcher
import org.inkstead.app.library.SearchLibraryScope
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
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkListMenu
import org.inkstead.inkdesign.InkMenuItem
import org.inkstead.inkdesign.InkSearchField
import org.inkstead.inkdesign.InkSegmented
import org.inkstead.inkdesign.InkTextField

/** Results update while typing, after this pause (ORG-09). */
internal const val DEBOUNCE_MS = 80L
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
/** A search asked for from outside the app (ORG-20, Google Assistant and Gemini): read once by [SearchScreen]. */
object SearchRequest {
    @Volatile
    var query: String? = null

    fun take(): String? = query.also { query = null }
}

class SearchState(query: String = "") {
    var query by mutableStateOf(query)
    var results by mutableStateOf<SourceResults?>(null)
    var scopedOutcome by mutableStateOf<CrossLibrarySearchOutcome?>(null)
    var libraryScope by mutableStateOf(SearchLibraryScope.ThisLibrary)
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
 * Search everything (ORG-09, 10, AUD-14, design flow 5): one field with query syntax, the Source,
 * Kind, Folder and Tag filters ([SearchFilters]) that write the same syntax, results grouped per item with where each hit is, and recent items for an empty query.
 * Without the M5 core it finds typed text and names only.
 */
@Composable
fun SearchScreen(
    repository: InkRepository,
    state: SearchState,
    onOpenHit: (SourceHit) -> Unit,
    onOpen: (LibraryItem) -> Unit,
    modifier: Modifier = Modifier,
    onOpenScopedHit: ((ScopedSearchHit) -> Unit)? = null,
) {
    // Lumen (lumen.search): the same search in the Lumen design; off, this screen stays as it is.
    if (LocalAppSettings.current?.lumen?.search == true) {
        org.inkstead.app.lumen.search.LumenSearchScreen(repository, state, onOpenHit, onOpen, modifier, onOpenScopedHit)
        return
    }
    val ink = LocalInkColors.current
    val everywhere = SearchMathBridge.search != null
    val appLocked = org.inkstead.app.design.LocalAppLocked.current
    val ownLibraryLabel = stringResource(R.string.search_own_library)
    var query by state::query
    var results by state::results
    var scopedOutcome by state::scopedOutcome
    // ORG-20 Find notes: the words the assistant heard, once.
    LaunchedEffect(Unit) { SearchRequest.take()?.let { query = it } }
    var recent by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    var savedSearches by remember { mutableStateOf<List<SavedSearch>>(emptyList()) }
    var savingDialog by remember { mutableStateOf(false) }
    var editingSaved by remember { mutableStateOf<SavedSearch?>(null) }
    var savedMenuId by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    // The library's tags with their counts, for the Tag filter, plus item metadata for Date/Color filters.
    var tags by remember { mutableStateOf<List<org.inkstead.app.library.TagCount>>(emptyList()) }
    var itemMeta by remember { mutableStateOf<Map<String, LibraryItem>>(emptyMap()) }
    var folderColors by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    LaunchedEffect(repository.revision) {
        tags = runCatching { repository.io { tags() } }.getOrDefault(emptyList())
        savedSearches = runCatching { repository.io { savedSearches() } }.getOrDefault(emptyList())
        val items = runCatching { repository.io { quickSwitch("", 500) } }.getOrDefault(emptyList())
        itemMeta = items.associateBy { it.path }
        folderColors = items.filter { it.kind == org.inkstead.app.library.ItemKind.Folder && !it.color.isNullOrEmpty() }
            .associate { it.path to it.color!! }
    }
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
    LaunchedEffect(query, state.libraryScope, appLocked, repository.revision, repository.recentRevision, queue.finished) {
        if (query.isBlank()) {
            results = null
            scopedOutcome = null
            searched = null
            recent = runCatching { repository.io { recent(20) } }.getOrDefault(emptyList())
            return@LaunchedEffect
        }
        delay(DEBOUNCE_MS)
        val outcome = searchLibraries(repository, state.libraryScope, query, ownLibraryLabel, appLocked)
        scopedOutcome = outcome
        results = SourceResults(hits = outcome.hits.map { it.hit }, pendingPages = outcome.pendingPages)
        // A refresh for pages that finished keeps the items opened with "N more".
        if (searched != query) state.expanded = emptySet()
        searched = query
    }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }

    Column(modifier.fillMaxSize().testTag("search")) {
        InkSearchField(
            field,
            {
                field = it
                query = it.text
            },
            stringResource(if (everywhere) R.string.search_placeholder_everywhere else R.string.search_placeholder),
            stringResource(R.string.clear_search),
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3),
            fieldModifier = Modifier.focusRequester(focus).testTag("searchField"),
        )
        // Flow 5 (`5:search`, `5:search-none`): This library / All libraries scope toggle.
        InkSegmented(
            options = listOf(
                stringResource(R.string.search_scope_this_library),
                stringResource(R.string.search_scope_all_libraries),
            ),
            selected = state.libraryScope.ordinal,
            onSelect = { idx -> state.libraryScope = SearchLibraryScope.entries[idx] },
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = Spacing.s4)
                .padding(bottom = Spacing.s2)
                .testTag("searchLibraryScope"),
            tags = listOf("searchScopeThisLibrary", "searchScopeAllLibraries"),
        )
        val found = results
        val outcome = scopedOutcome
        val allScoped = outcome?.hits.orEmpty()
        val shownScoped = allScoped.filter { scoped -> state.tab.filter(listOf(scoped.hit)).isNotEmpty() }
        val all = allScoped.map { it.hit }
        val shown = shownScoped.map { it.hit }
        // Source, Kind, Folder and Tag (R8/R9): menu chips on a wide screen, one Filters sheet on a phone.
        SearchFilters(
            query = query,
            onQuery = { query = it },
            hits = found?.hits,
            sources = everywhere,
            tab = state.tab,
            onTab = { state.tab = it },
            tags = tags,
            shownCount = shown.size,
        )
        if (query.isNotBlank()) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.End,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = Spacing.s4)
                    .padding(bottom = Spacing.s2),
            ) {
                InkButton(
                    text = stringResource(R.string.search_save_action),
                    onClick = { savingDialog = true },
                    style = InkButtonStyle.Quiet,
                    icon = painterResource(R.drawable.ic_bookmark),
                    modifier = Modifier.testTag("saveSearchButton"),
                )
            }
        }
        repository.indexStatus?.takeIf { !it.ready }?.let { status ->
            Text(
                stringResource(R.string.search_indexing, status.percent),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s1),
            )
        }
        // The background queue reads waiting pages and pictures; without a recognizer (none until
        // the core engine, AUD-12) they stay unread, so there is no "still being recognized" banner.
        // Pages with pictures not read yet are counted by the queue itself; the core counts handwriting.
        val waiting = (if (queue.recognizes) found?.pendingPages ?: 0 else 0) + (if (queue.readsPictures) queue.picturePages else 0)
        if (queue.runs && found != null && waiting > 0) PendingBanner(waiting, queue.pause)
        if (queue.runs && found != null && queue.closedNotebooks > 0) LockedNote()
        if (outcome != null && outcome.skippedLockedLibraries > 0) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = Spacing.s4 + Spacing.s3)
                    .padding(bottom = Spacing.s2)
                    .testTag("searchLockedLibrariesNotice"),
            ) {
                Icon(painterResource(R.drawable.ic_lock), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
                Text(
                    pluralStringResource(R.plurals.search_locked_libraries_skipped, outcome.skippedLockedLibraries, outcome.skippedLockedLibraries),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                )
            }
        }
        HorizontalDivider(color = ink.outline)
        when {
            found == null && recent.isEmpty() && savedSearches.isEmpty() -> EmptyState(stringResource(if (everywhere) R.string.search_hint_everywhere else R.string.search_hint), icon = R.drawable.ic_search)
            found == null -> LazyColumn(Modifier.fillMaxSize()) {
                if (savedSearches.isNotEmpty()) {
                    item(key = "savedHeader") { SectionLabel(stringResource(R.string.saved_searches)) }
                    items(savedSearches, key = { "saved-${it.id}" }) { saved ->
                        SavedSearchRow(
                            saved = saved,
                            menuOpen = savedMenuId == saved.id,
                            onMenuOpen = { savedMenuId = saved.id },
                            onMenuDismiss = { savedMenuId = null },
                            onClick = { query = SavedSearchHelper.toQuery(saved) },
                            onRename = {
                                savedMenuId = null
                                editingSaved = saved
                            },
                            onDelete = {
                                savedMenuId = null
                                scope.launch {
                                    runCatching { repository.io { deleteSavedSearch(saved.id) } }
                                        .onSuccess { repository.changed() }
                                }
                            },
                        )
                        HorizontalDivider(color = ink.outline, modifier = Modifier.padding(start = 56.dp))
                    }
                }
                if (recent.isNotEmpty()) {
                    item(key = "recentHeader") { SectionLabel(stringResource(R.string.recent)) }
                    items(recent, key = { it.path }) { item ->
                        ItemRow(item, actions = null, onClick = { onOpen(item) }, showFolder = true)
                    }
                }
            }
            shownScoped.isEmpty() -> EmptyState(
                icon = R.drawable.ic_search,
                text = if (all.isNotEmpty()) stringResource(R.string.search_nothing_in_tab) else stringResource(R.string.search_nothing_found, isolate(query.trim())),
                // `f5_search_empty` & `5:search-none`: offer switching to All libraries when searching only This library.
                detail = if (all.isEmpty()) stringResource(R.string.search_nothing_detail) else null,
                secondary = when {
                    all.isNotEmpty() -> stringResource(R.string.search_tab_all) to { state.tab = SearchTab.All }
                    SearchSyntax.withoutFilters(query) != query.trim() -> stringResource(R.string.search_clear_filters) to { query = SearchSyntax.withoutFilters(query) }
                    state.libraryScope == SearchLibraryScope.ThisLibrary -> stringResource(R.string.search_try_all_libraries) to { state.libraryScope = SearchLibraryScope.AllLibraries }
                    else -> null
                },
            )
            else -> {
                // The items as cards in two columns on a wide screen, each filled in turn.
                val groups = ScopedSearchGroup.group(shownScoped)
                val showLibraryBadge = state.libraryScope == SearchLibraryScope.AllLibraries
                BoxWithConstraints(Modifier.fillMaxSize()) {
                    val columns = if (maxWidth >= 700.dp && LocalDensity.current.fontScale < 1.5f) 2 else 1
                    Column(
                        verticalArrangement = Arrangement.spacedBy(14.dp),
                        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 28.dp, vertical = Spacing.s3).testTag("searchResults"),
                    ) {
                        // "24 results in 9 items" (`f5_search`).
                        Text(
                            stringResource(
                                R.string.search_results_in_items,
                                pluralStringResource(R.plurals.search_result_count, shownScoped.size, shownScoped.size),
                                pluralStringResource(R.plurals.search_items, groups.size, groups.size),
                            ),
                            style = MaterialTheme.typography.labelMedium,
                            color = ink.onSurfaceMuted,
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                            for (column in 0 until columns) {
                                Column(verticalArrangement = Arrangement.spacedBy(14.dp), modifier = Modifier.weight(1f)) {
                                    groups.filterIndexed { i, _ -> i % columns == column }.forEach { scopedGroup ->
                                        key(scopedGroup.key) {
                                            val plainGroup = SearchGroup(
                                                path = scopedGroup.path,
                                                title = scopedGroup.title,
                                                kind = scopedGroup.kind,
                                                hits = scopedGroup.hits.map { it.hit },
                                            )
                                            GroupCard(
                                                group = plainGroup,
                                                expanded = scopedGroup.key in state.expanded,
                                                onMore = { state.expanded = state.expanded + scopedGroup.key },
                                                onOpenHit = { hit ->
                                                    val scopedHit = scopedGroup.hits.firstOrNull { it.hit == hit } ?: scopedGroup.hits.first()
                                                    if (onOpenScopedHit != null) {
                                                        onOpenScopedHit(scopedHit)
                                                    } else if (scopedHit.isCurrentLibrary) {
                                                        onOpenHit(scopedHit.hit)
                                                    }
                                                },
                                                libraryBadge = if (showLibraryBadge) scopedGroup.libraryName else null,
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
                scope.launch {
                    runCatching { repository.io { saveSearch(draft) } }
                        .onSuccess { repository.changed() }
                }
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
                    runCatching { repository.io { saveSearch(saved.copy(name = name.trim())) } }
                        .onSuccess { repository.changed() }
                }
            },
        )
    }
}

/**
 * One search pass of [query] over the libraries in [scope], with the libraries App Lock keeps closed left out (Flow 5).
 * Shared by this screen and the Lumen one, so both find the same things; an error finds nothing.
 */
internal suspend fun searchLibraries(
    repository: InkRepository,
    scope: SearchLibraryScope,
    query: String,
    ownLibraryLabel: String,
    appLocked: Boolean,
): CrossLibrarySearchOutcome = runCatching {
    kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
        val targets = CrossLibrarySearcher.registeredTargets(
            repository = repository,
            ownLibraryLabel = ownLibraryLabel,
            unlocked = !appLocked,
        )
        CrossLibrarySearcher.search(
            targets = targets,
            scope = scope,
            rawQuery = query,
            limitPerLibrary = SEARCH_LIMIT,
            fileResolver = { target, path ->
                if (target.isCurrent) repository.fileOf(path) else java.io.File(target.path, path)
            },
            openHandle = { target ->
                if (target.isCurrent) {
                    repository.library
                } else {
                    runCatching { repository.core.openLibrary(target.path, null) }.getOrNull()
                }
            },
        )
    }
}.getOrDefault(CrossLibrarySearchOutcome.Empty)

@Composable
internal fun SavedSearchRow(
    saved: SavedSearch,
    menuOpen: Boolean,
    onMenuOpen: () -> Unit,
    onMenuDismiss: () -> Unit,
    onClick: () -> Unit,
    onRename: () -> Unit,
    onDelete: () -> Unit,
) {
    val ink = LocalInkColors.current
    val summary = remember(saved) { SavedSearchHelper.summary(saved) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(start = Spacing.s4, end = Spacing.s2, top = Spacing.s1, bottom = Spacing.s1)
            .testTag("savedSearch-${saved.id}"),
    ) {
        Icon(painterResource(R.drawable.ic_search), contentDescription = null, tint = ink.accent, modifier = Modifier.size(20.dp))
        Column(Modifier.weight(1f).padding(horizontal = Spacing.s3)) {
            Text(saved.name, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (summary.isNotEmpty()) {
                Text(summary, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        Box {
            InkIconButton(
                painterResource(R.drawable.ic_more),
                stringResource(R.string.more_actions),
                onMenuOpen,
                modifier = Modifier.testTag("savedSearchMore-${saved.id}"),
            )
            InkListMenu(
                expanded = menuOpen,
                onDismiss = onMenuDismiss,
                items = listOf(
                    InkMenuItem.Action(stringResource(R.string.rename), onRename, icon = painterResource(R.drawable.ic_pencil)),
                    InkMenuItem.Separator,
                    InkMenuItem.Action(stringResource(R.string.delete), onDelete, icon = painterResource(R.drawable.ic_trash), danger = true),
                ),
            )
        }
    }
}

@Composable
internal fun SaveSearchDialog(
    initialName: String,
    querySummary: String,
    title: String,
    confirmLabel: String,
    onDismiss: () -> Unit,
    onConfirm: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    var name by remember(initialName) { mutableStateOf(initialName) }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                InkTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = stringResource(R.string.saved_search_name_label),
                    modifier = Modifier.fillMaxWidth().testTag("saveSearchNameField"),
                )
                if (querySummary.isNotBlank()) {
                    Text(
                        querySummary,
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        },
        confirmButton = {
            InkButton(
                confirmLabel,
                { onConfirm(name.trim()) },
                style = InkButtonStyle.Quiet,
                enabled = name.trim().isNotEmpty(),
                modifier = Modifier.testTag("saveSearchConfirm"),
            )
        },
        dismissButton = {
            InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet)
        },
    )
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
internal fun pausedReason(pause: org.inkstead.app.search.QueuePause?): Int? = when (pause) {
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


/** One item as a card: its icon, name and folder and "N more", then up to three hits with where each one is. */
@Composable
private fun GroupCard(
    group: SearchGroup,
    expanded: Boolean,
    onMore: () -> Unit,
    onOpenHit: (SourceHit) -> Unit,
    libraryBadge: String? = null,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val shown = if (expanded) group.hits else group.hits.take(SearchGroup.SHOWN)
    val shape = RoundedCornerShape(Radius.l)
    Column(
        verticalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier
            .fillMaxWidth()
            .background(SearchResultTokens.card(ink), shape)
            .border(1.dp, SearchResultTokens.cardEdge(ink), shape)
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
            Box(contentAlignment = Alignment.Center, modifier = Modifier.size(34.dp).background(SearchResultTokens.matchFill(ink), RoundedCornerShape(Radius.m))) {
                Icon(painterResource(iconFor(group.kind, group.path)), contentDescription = null, tint = SearchResultTokens.match(ink), modifier = Modifier.size(18.dp))
            }
            Column(Modifier.weight(1f)) {
                Text(group.title, style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    if (!libraryBadge.isNullOrBlank()) {
                        Text(
                            text = libraryBadge,
                            style = MaterialTheme.typography.labelSmall,
                            color = ink.accent,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier
                                .clip(RoundedCornerShape(Radius.s))
                                .background(ink.surfaceSunken)
                                .padding(horizontal = 6.dp, vertical = 2.dp)
                                .testTag("searchLibraryBadge"),
                        )
                    }
                    Text(
                        folderLabel(context, LibraryPaths.parentOf(group.path)),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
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
                    Text(placeLabel(hit), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                }
            }
            if (hit.likely) {
                Text(stringResource(R.string.search_likely_reading), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
            }
            return@Column
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s1)) {
            Icon(painterResource(sourceIcon(hit)), contentDescription = null, tint = ink.accent, modifier = Modifier.size(14.dp))
            Text(placeLabel(hit), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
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

internal fun sourceIcon(hit: SourceHit): Int = when (hit.source) {
    HitSource.Handwriting -> R.drawable.ic_kb_pen
    HitSource.Transcript -> R.drawable.ic_waveform
    HitSource.Pdf -> R.drawable.ic_pdf
    HitSource.Scan -> R.drawable.ic_camera
    HitSource.Text -> R.drawable.ic_text
    HitSource.Title -> iconFor(hit.kind, hit.path)
}

/** "Handwriting, p. 3", "Audio, 16:44", "Scan, photo", "PDF, p. 113", "Text, line 14". */
@Composable
internal fun placeLabel(hit: SourceHit): String = when (val place = HitPlace.of(hit)) {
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
    onSearchEverywhere: (String) -> Unit = {},
    onCommand: (QuickSwitcherCommand) -> Unit = {},
    aiEnabled: Boolean = false,
) {
    val ink = LocalInkColors.current
    var field by remember { mutableStateOf(TextFieldValue("", TextRange.Zero)) }
    var results by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    var selected by remember { mutableStateOf(0) }
    val focus = remember { FocusRequester() }
    val query = field.text.trim()

    LaunchedEffect(query, repository.revision, repository.recentRevision) {
        if (query.isNotEmpty()) delay(DEBOUNCE_MS)
        results = runCatching { repository.io { quickSwitch(query, 20) } }.getOrDefault(emptyList())
        selected = 0
    }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }

    val commandLabels = mapOf(
        QuickSwitcherCommand.DarkTheme to stringResource(R.string.switcher_cmd_dark_theme),
        QuickSwitcherCommand.ExportPdf to stringResource(R.string.switcher_cmd_export_pdf),
        QuickSwitcherCommand.StartRecording to stringResource(R.string.switcher_cmd_start_recording),
        QuickSwitcherCommand.SummarizeNotebook to stringResource(R.string.switcher_cmd_summarize_notebook),
    )

    // Rows: the matches, Create note, Search everywhere for "…", and matching commands.
    val rows = SwitcherRows.rows(query, results, aiEnabled = aiEnabled, commandLabels = commandLabels)
    val rowCount = rows.size
    fun activate(index: Int) {
        when (val row = rows.getOrNull(index)) {
            is SwitcherRows.Row.Open -> onOpen(row.item)
            is SwitcherRows.Row.Create -> onCreate(row.name)
            is SwitcherRows.Row.SearchEverywhere -> onSearchEverywhere(row.query)
            is SwitcherRows.Row.Command -> onCommand(row.command)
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
                InkSearchField(
                    field,
                    { field = it },
                    stringResource(R.string.quick_switcher_placeholder),
                    stringResource(R.string.clear_search),
                    modifier = Modifier.padding(Spacing.s3),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Go),
                    keyboardActions = KeyboardActions(onGo = { activate(selected) }),
                    fieldModifier = Modifier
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
                            is SwitcherRows.Row.SearchEverywhere -> SwitcherRow(
                                icon = R.drawable.ic_search,
                                title = stringResource(R.string.switcher_search_everywhere, isolate(row.query)),
                                detail = null,
                                highlighted = selected == index,
                                onClick = { activate(index) },
                                tag = "switcherSearchEverywhere",
                            )
                            is SwitcherRows.Row.Command -> SwitcherRow(
                                icon = commandIcon(row.command),
                                title = commandLabels[row.command].orEmpty(),
                                detail = if (row.command.isAi) stringResource(R.string.ai_badge_label) else stringResource(R.string.switcher_command_badge),
                                highlighted = selected == index,
                                onClick = { activate(index) },
                                tag = "switcherCmd-${row.command.name}",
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
private fun SwitcherRow(
    icon: Int,
    title: String,
    detail: String?,
    highlighted: Boolean,
    onClick: () -> Unit,
    tag: String = "switch-$title",
) {
    val ink = LocalInkColors.current
    Surface(
        color = if (highlighted) ink.accentContainer else ink.surfaceRaised,
        contentColor = if (highlighted) ink.onAccentContainer else ink.onSurface,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .testTag(tag),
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
                Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            }
        }
    }
}

private fun commandIcon(command: QuickSwitcherCommand): Int = when (command) {
    QuickSwitcherCommand.DarkTheme -> R.drawable.ic_settings
    QuickSwitcherCommand.ExportPdf -> R.drawable.ic_share
    QuickSwitcherCommand.StartRecording -> R.drawable.ic_mic
    QuickSwitcherCommand.SummarizeNotebook -> R.drawable.ic_ai
}
