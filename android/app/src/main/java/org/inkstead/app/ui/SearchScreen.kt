// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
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
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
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
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.delay
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.SearchHit
import org.inkstead.app.library.SearchSyntax
import org.inkstead.app.library.Snippets
import org.inkstead.app.library.SwitcherRows

/** Results update while typing, after this pause (ORG-09). */
private const val DEBOUNCE_MS = 80L
private const val SEARCH_LIMIT = 200

/** A snippet with the matched words in bold on the accent container. */
@Composable
fun snippetText(snippet: String): AnnotatedString {
    val ink = LocalInkColors.current
    return buildAnnotatedString {
        for (part in Snippets.parts(snippet)) {
            if (part.match) {
                withStyle(SpanStyle(fontWeight = FontWeight.SemiBold, background = ink.accentContainer, color = ink.onAccentContainer)) {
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
 * place or a note opened from a hit) and coming back shows the same query and results.
 */
@Stable
class SearchState(query: String = "") {
    var query by mutableStateOf(query)
    var hits by mutableStateOf<List<SearchHit>?>(null)

    companion object {
        /** Only the query is saved; the results are searched again after process death. */
        val Saver: Saver<SearchState, String> = Saver(save = { it.query }, restore = { SearchState(it) })
    }
}

@Composable
fun rememberSearchState(): SearchState = rememberSaveable(saver = SearchState.Saver) { SearchState() }

/**
 * Search everything (ORG-09, 10): one field with query syntax, kind chips that write the same
 * syntax, results with highlighted snippets, and recent items for an empty query.
 */
@Composable
fun SearchScreen(
    repository: InkRepository,
    state: SearchState,
    onOpenHit: (SearchHit) -> Unit,
    onOpen: (LibraryItem) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    var query by state::query
    var hits by state::hits
    var recent by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    val focus = remember { FocusRequester() }
    // The field keeps its own selection; coming back to Search puts the cursor at the end.
    var field by remember { mutableStateOf(TextFieldValue(query, TextRange(query.length))) }
    LaunchedEffect(query) {
        if (field.text != query) field = TextFieldValue(query, TextRange(query.length))
    }

    LaunchedEffect(query, repository.revision) {
        if (query.isBlank()) {
            hits = null
            recent = runCatching { repository.io { recent(20) } }.getOrDefault(emptyList())
            return@LaunchedEffect
        }
        delay(DEBOUNCE_MS)
        hits = runCatching { repository.io { search(query, SEARCH_LIMIT) } }.getOrDefault(emptyList())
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
            placeholder = { Text(stringResource(R.string.search_placeholder)) },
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
        KindChips(query) { query = it }
        repository.indexStatus?.takeIf { !it.ready }?.let { status ->
            Text(
                stringResource(R.string.search_indexing, status.percent),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s1),
            )
        }
        HorizontalDivider(color = ink.outline)
        val results = hits
        when {
            results == null && recent.isEmpty() -> EmptyState(stringResource(R.string.search_hint))
            results == null -> LazyColumn(Modifier.fillMaxSize()) {
                item { SectionLabel(stringResource(R.string.recent)) }
                items(recent, key = { it.path }) { item ->
                    ItemRow(item, actions = null, onClick = { onOpen(item) }, showFolder = true)
                }
            }
            results.isEmpty() -> EmptyState(
                stringResource(R.string.search_nothing_found, isolate(query.trim())),
                secondary = if (SearchSyntax.kindOf(query) != null) {
                    stringResource(R.string.search_clear_filters) to { query = SearchSyntax.toggleKind(query, SearchSyntax.kindOf(query)!!) }
                } else {
                    null
                },
            )
            else -> LazyColumn(Modifier.fillMaxSize().testTag("searchResults")) {
                item {
                    Text(
                        pluralStringResource(R.plurals.search_result_count, results.size, results.size),
                        style = MaterialTheme.typography.labelMedium,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                    )
                }
                items(results, key = { "${it.path}:${it.line}" }) { hit ->
                    HitRow(hit, onClick = { onOpenHit(hit) })
                    HorizontalDivider(color = ink.outline, modifier = Modifier.padding(start = 56.dp))
                }
            }
        }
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

@Composable
private fun HitRow(hit: SearchHit, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    Row(
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag("hit-${hit.title}"),
    ) {
        Icon(painterResource(iconFor(hit.kind, hit.path)), contentDescription = null, tint = ink.onSurfaceMuted)
        Column(Modifier.weight(1f)) {
            Text(hit.title, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(
                folderLabel(context, LibraryPaths.parentOf(hit.path)),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                maxLines = 1,
            )
            if (hit.snippet.isNotBlank()) {
                Text(
                    snippetText(hit.snippet),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurface,
                    maxLines = 3,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = Spacing.s1),
                )
            }
        }
    }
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

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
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
                                title = row.item.name,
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
