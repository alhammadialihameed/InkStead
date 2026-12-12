// SPDX-License-Identifier: GPL-3.0-or-later

@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)

package org.inkstead.app.graph

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.dailyDateOf
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.lumen.knowledge.GraphMark
import org.inkstead.app.lumen.knowledge.label
import org.inkstead.inkdesign.*

@Composable
internal fun LumenGraphBar(
    centre: String, graph: NoteGraph?, options: GraphOptions, change: (GraphOptions, Boolean) -> Unit,
    fit: () -> Unit, pick: (() -> Unit)?, expand: (() -> Unit)?, dailyFolder: String, tap: (GraphNode) -> Unit,
) {
    var filters by remember { mutableStateOf(false) }
    var list by remember { mutableStateOf(false) }
    val ink = LocalInkColors.current
    val nodes = graph?.nodes.orEmpty()
    FlowRow(Modifier.fillMaxWidth().padding(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        if (pick != null && nodes.any { it.depth == 0 }) {
            InkFilterChip(middleEllipsis(LibraryPaths.stem(centre), 16), false, { pick() }, Modifier.testTag("knowledgeCentre").widthIn(max = 164.dp),
                soft = true, icon = painterResource(R.drawable.ic_focus))
        }
        InkFilterChip(stringResource(R.string.lk_filters_depth, options.depth), options.hasActiveFilters,
            { filters = true }, Modifier.testTag("graphFilter"), soft = true, icon = painterResource(R.drawable.ic_sliders))
        if (graph != null) {
            Text(pluralStringResource(R.plurals.search_items, nodes.size, nodes.size),
                Modifier.heightIn(min = 48.dp).wrapContentHeight().testTag("graphCount"),
                color = ink.onSurfaceMuted, style = MaterialTheme.typography.labelMedium)
        }
    }
    if (filters) InkBottomSheet(onDismissRequest = { filters = false }) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(16.dp)) {
            Text(stringResource(R.string.graph_filter), color = ink.onSurface, style = MaterialTheme.typography.titleLarge)
            Text(stringResource(R.string.graph_depth), Modifier.padding(top = 12.dp), color = ink.onSurfaceMuted)
            InkSegmented(
                options = listOf("1", "2", "3"), selected = options.depth - 1,
                onSelect = { change(options.copy(depth = it + 1), true) },
                modifier = Modifier.fillMaxWidth().testTag("graphDepth"),
                tags = listOf("graphDepth1", "graphDepth2", "graphDepth3"),
            )
            FlowRow {
                InkButton(stringResource(R.string.view_list), { filters = false; list = true },
                    Modifier.testTag("graphList"), InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_list))
                InkButton(stringResource(R.string.graph_fit), { filters = false; fit() },
                    Modifier.testTag("graphFit"), InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_cv_fit))
                if (expand != null) InkButton(stringResource(R.string.graph_full_screen), { filters = false; expand() },
                    Modifier.testTag("graphExpand"), InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_expand))
            }
            GraphChoices(options, graph, change)
            InkButton(stringResource(R.string.close), { filters = false }, Modifier.testTag("graphFiltersClose"))
        }
    }
    if (list) InkBottomSheet(onDismissRequest = { list = false }) {
        LazyColumn(Modifier.fillMaxWidth().testTag("graphItems"), contentPadding = PaddingValues(16.dp)) {
            items(nodes, key = { it.path }) { node ->
                val daily = node.kind == GraphNodeKind.Note && dailyDateOf(node.path, dailyFolder) != null
                Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) {
                    list = false
                    tap(node)
                }.padding(10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    GraphMark(node.kind, centre = false, daily = daily)
                    Column {
                        Text(node.title, color = ink.onSurface)
                        Text(stringResource(if (daily) R.string.lk_daily_kind else node.kind.label()) + " · " +
                            pluralStringResource(R.plurals.graph_links, node.links, node.links),
                            style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                    }
                }
            }
        }
    }
}
