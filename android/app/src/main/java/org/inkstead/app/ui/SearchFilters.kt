// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.SearchSyntax
import org.inkstead.app.library.TagCount
import org.inkstead.app.search.SearchTab
import org.inkstead.app.search.SourceHit
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkFilterChip
import org.inkstead.inkdesign.InkFilterMenuChip
import org.inkstead.inkdesign.InkFilterValue
import org.inkstead.inkdesign.InkRadio

/** One filter: its name, its values (label, count) and which one is set; index 0 is "any". */
private class SearchFilter(
    val key: String,
    val name: String,
    val values: List<Pair<String, Int?>>,
    val selected: Int,
    val onSelect: (Int) -> Unit,
) {
    val isSet: Boolean get() = selected > 0
}

/**
 * The search filters of flow 5 (Ali 2026-11-27, R8/R9): Source, Kind, Folder, Tag and, from the owner-kept rows, Titles
 * (`in:title`). Date and Color wait for the core.
 * On a wide screen each is an [InkFilterMenuChip] with its menu; on a phone one "Filters" chip opens a sheet with all of
 * them, Clear all and "Show N results". Kind, Folder and Tag write query syntax (`type:`, `path:`, `tag:#`), Source is
 * the tab of [SearchTab]; so chips and typed text are two views of the same query.
 */
@Composable
fun SearchFilters(
    query: String,
    onQuery: (String) -> Unit,
    hits: List<SourceHit>?,
    sources: Boolean,
    tab: SearchTab,
    onTab: (SearchTab) -> Unit,
    tags: List<TagCount>,
    shownCount: Int,
) {
    val all = hits.orEmpty()
    val filters = buildList {
        if (sources) {
            val tabs = SearchTab.entries
            add(
                SearchFilter(
                    "source",
                    stringResource(R.string.search_filter_source),
                    tabs.map { t -> stringResource(if (t == SearchTab.All) R.string.search_source_all else sourceLabel(t)) to (if (hits == null) null else t.count(all)) },
                    tabs.indexOf(tab),
                ) { onTab(tabs[it]) },
            )
        }
        val kinds = listOf(null) + SearchSyntax.kinds
        val kindLabels = mapOf("note" to R.string.filter_notes, "notebook" to R.string.filter_notebooks, "file" to R.string.filter_files)
        val kind = SearchSyntax.kindOf(query)
        add(
            SearchFilter(
                "kind",
                stringResource(R.string.search_filter_kind),
                kinds.map { k -> stringResource(if (k == null) R.string.search_kind_everything else kindLabels.getValue(k)) to null },
                kinds.indexOf(kind).coerceAtLeast(0),
            ) { i ->
                val now = SearchSyntax.kindOf(query)
                val k = kinds[i]
                onQuery(
                    when {
                        k == null -> now?.let { SearchSyntax.toggleKind(query, it) } ?: query
                        k == now -> query
                        else -> SearchSyntax.toggleKind(query, k)
                    },
                )
            },
        )
        // The folders of the items found, with how many items each holds; the set one stays even when nothing is found.
        val folder = SearchSyntax.folderOf(query)
        val folders = all.groupBy { it.path.substringBeforeLast('/', "") }.filterKeys { it.isNotEmpty() }
            .mapValues { (_, list) -> list.map { it.path }.distinct().size }
            .toSortedMap(String.CASE_INSENSITIVE_ORDER)
            .let { m -> if (folder != null && m.keys.none { it.equals(folder, ignoreCase = true) }) m + (folder to 0) else m }
        if (folders.isNotEmpty()) {
            val keys = listOf<String?>(null) + folders.keys
            add(
                SearchFilter(
                    "folder",
                    stringResource(R.string.search_filter_folder),
                    keys.map { f -> (f ?: stringResource(R.string.search_any_folder)) to f?.let { folders[it] } },
                    keys.indexOfFirst { it != null && it.equals(folder, ignoreCase = true) }.coerceAtLeast(0),
                ) { i -> onQuery(SearchSyntax.withFolder(query, keys[i])) },
            )
        }
        // Titles (owner-kept rows, flow 5, `5:search-filters-*`): the words in titles only.
        val titles = SearchSyntax.titlesOnly(query)
        add(
            SearchFilter(
                "titles",
                stringResource(R.string.search_filter_match),
                listOf(stringResource(R.string.search_match_anywhere) to null, stringResource(R.string.search_match_titles) to null),
                if (titles) 1 else 0,
            ) { i -> onQuery(SearchSyntax.withTitles(query, i == 1)) },
        )
        val tag = SearchSyntax.tagOf(query)
        val tagList = tags.let { t -> if (tag != null && t.none { it.tag.equals(tag, ignoreCase = true) }) t + TagCount(tag, 0) else t }
        if (tagList.isNotEmpty()) {
            val keys = listOf<String?>(null) + tagList.map { it.tag }
            add(
                SearchFilter(
                    "tag",
                    stringResource(R.string.search_filter_tag),
                    keys.mapIndexed { i, t -> (t?.let { "#$it" } ?: stringResource(R.string.search_any_tag)) to if (i == 0) null else tagList[i - 1].count },
                    keys.indexOfFirst { it != null && it.equals(tag, ignoreCase = true) }.coerceAtLeast(0),
                ) { i -> onQuery(SearchSyntax.withTag(query, keys[i])) },
            )
        }
    }

    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val row = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = Spacing.s4)
            .padding(bottom = Spacing.s2)
            .testTag("searchFilters")
        if (maxWidth >= 600.dp) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = row) {
                filters.forEach { f ->
                    InkFilterMenuChip(
                        name = f.name,
                        values = f.values.mapIndexed { i, (label, count) -> InkFilterValue(label, count?.toString(), i == f.selected) },
                        onToggle = { i -> f.onSelect(if (i == f.selected) 0 else i) },
                        onClear = { f.onSelect(0) },
                        clearLabel = stringResource(R.string.search_clear_filter),
                        shown = if (f.isSet) stringResource(R.string.search_filter_shown, f.name, f.values[f.selected].first) else null,
                        modifier = Modifier.testTag("filter-${f.key}"),
                    )
                }
            }
        } else {
            var open by remember { mutableStateOf(false) }
            val set = filters.count { it.isSet }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = row) {
                InkFilterChip(
                    stringResource(R.string.search_filters),
                    set > 0,
                    { open = true },
                    count = if (set > 0) "$set" else null,
                    modifier = Modifier.testTag("searchFiltersButton"),
                )
            }
            if (open) FiltersSheet(filters, shownCount, onClearAll = { onTab(SearchTab.All); onQuery(SearchSyntax.withoutFilters(query)) }) { open = false }
        }
    }
}

/** The phone's "Filters" sheet (R9): every filter as a radio list, then Clear all and "Show N results". */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun FiltersSheet(filters: List<SearchFilter>, shownCount: Int, onClearAll: () -> Unit, onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    InkBottomSheet(onDismissRequest = onDismiss, modifier = Modifier.testTag("filtersSheet")) {
        Text(
            stringResource(R.string.search_filters),
            style = MaterialTheme.typography.titleLarge,
            color = ink.onSurface,
            modifier = Modifier.padding(horizontal = Spacing.s6).padding(bottom = Spacing.s2),
        )
        Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState())) {
            filters.forEach { f ->
                Text(
                    f.name,
                    style = MaterialTheme.typography.titleSmall,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(horizontal = Spacing.s6).padding(top = Spacing.s4, bottom = Spacing.s1),
                )
                f.values.forEachIndexed { i, (label, count) ->
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .clickable(role = Role.RadioButton) { f.onSelect(i) }
                            .semantics(mergeDescendants = true) {}
                            .padding(horizontal = Spacing.s4)
                            .testTag("filter-${f.key}-$i"),
                    ) {
                        InkRadio(selected = i == f.selected, onClick = null)
                        Text(label, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f).padding(start = Spacing.s2))
                        if (count != null) Text("$count", style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                    }
                }
            }
        }
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s6, vertical = Spacing.s4),
        ) {
            InkButton(stringResource(R.string.search_clear_all), onClearAll, style = InkButtonStyle.Quiet, enabled = filters.any { it.isSet }, modifier = Modifier.testTag("filtersClearAll"))
            Spacer(Modifier.weight(1f))
            InkButton(pluralStringResource(R.plurals.search_show_results, shownCount, shownCount), onDismiss, modifier = Modifier.testTag("filtersShow"))
        }
    }
}

private fun sourceLabel(tab: SearchTab): Int = when (tab) {
    SearchTab.All -> R.string.search_tab_all
    SearchTab.Handwriting -> R.string.search_tab_handwriting
    SearchTab.Audio -> R.string.search_source_spoken
    SearchTab.Pdf -> R.string.search_source_pdf
    SearchTab.Typed -> R.string.search_source_typed
    SearchTab.Scans -> R.string.search_tab_scans
}
