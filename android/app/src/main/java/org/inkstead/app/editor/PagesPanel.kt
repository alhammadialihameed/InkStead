// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.PageSummary

/** What a page's long-press menu can do. */
class PageActions(
    val onOpen: (Int) -> Unit,
    val onDuplicate: (Int) -> Unit,
    val onDelete: (Int) -> Unit,
    val onMove: (from: Int, to: Int) -> Unit,
    val onToggleBookmark: (Int) -> Unit,
    val onChangePaper: (Int) -> Unit,
    val onAddPage: () -> Unit,
    val loadSvg: (String) -> String,
)

private enum class PanelTab(val label: Int) { Pages(R.string.tab_pages), Bookmarks(R.string.tab_bookmarks) }

/**
 * The document panel on the leading side (PAG-08, PAG-10): page thumbnails with numbers and
 * bookmark markers, and a Bookmarks tab. Long press a page for its actions.
 */
@Composable
fun PagesPanel(state: EditorState, actions: PageActions, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    var tab by rememberSaveable { mutableStateOf(PanelTab.Pages) }
    Surface(color = ink.surface, modifier = modifier.fillMaxHeight().testTag("pagesPanel")) {
        Column {
            Row(
                modifier = Modifier
                    .padding(Spacing.s3)
                    .clip(RoundedCornerShape(12.dp))
                    .background(ink.surfaceSunken)
                    .padding(3.dp),
            ) {
                PanelTab.entries.forEach { t ->
                    val on = t == tab
                    Text(
                        text = stringResource(t.label),
                        style = MaterialTheme.typography.labelLarge,
                        fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium,
                        color = if (on) ink.accent else ink.onSurface,
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(10.dp))
                            .background(if (on) ink.surfaceRaised else ink.surfaceSunken)
                            .clickable { tab = t }
                            .semantics { role = Role.Tab; selected = on }
                            .padding(vertical = 8.dp),
                        textAlign = TextAlign.Center,
                    )
                }
            }
            Box(Modifier.weight(1f)) {
                when (tab) {
                    PanelTab.Pages -> PageGrid(state, actions)
                    PanelTab.Bookmarks -> BookmarkList(state, actions)
                }
            }
            Surface(
                color = ink.surfaceRaised,
                shape = RoundedCornerShape(12.dp),
                border = BorderStroke(1.dp, ink.outline),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(Spacing.s3)
                    .heightIn(min = Size.hitTarget)
                    .clickable(onClick = actions.onAddPage)
                    .testTag("panelAddPage"),
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.Center,
                    modifier = Modifier.padding(Spacing.s3),
                ) {
                    Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.onSurface)
                    Text(
                        stringResource(R.string.add_page),
                        style = MaterialTheme.typography.titleSmall,
                        color = ink.onSurface,
                        modifier = Modifier.padding(start = Spacing.s2),
                    )
                }
            }
        }
    }
}

@Composable
private fun PageGrid(state: EditorState, actions: PageActions) {
    LazyVerticalGrid(
        columns = GridCells.Adaptive(minSize = 112.dp),
        contentPadding = PaddingValues(horizontal = Spacing.s3, vertical = Spacing.s2),
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        verticalArrangement = Arrangement.spacedBy(Spacing.s4),
    ) {
        itemsIndexed(state.pages, key = { _, p -> p.id }) { index, page ->
            PageTile(index, page, state, actions)
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun PageTile(index: Int, page: PageSummary, state: EditorState, actions: PageActions) {
    val ink = LocalInkColors.current
    val current = index == state.currentIndex
    var menu by remember { mutableStateOf(false) }
    val label = stringResource(R.string.page_number, index + 1)
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Box {
            PageThumbnail(
                page = page,
                version = state.savedVersions[page.id] ?: 0,
                loadSvg = actions.loadSvg,
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(page.width / page.height)
                    .clip(RoundedCornerShape(3.dp))
                    .border(if (current) 2.5.dp else 1.dp, if (current) ink.accent else ink.outline, RoundedCornerShape(3.dp))
                    .combinedClickable(onClick = { actions.onOpen(index) }, onLongClick = { menu = true })
                    .semantics { contentDescription = label; selected = current }
                    .testTag("pageThumb-$index"),
            )
            if (page.bookmarked) {
                Icon(
                    painterResource(R.drawable.ic_bookmark),
                    contentDescription = stringResource(R.string.bookmarked),
                    tint = ink.danger,
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .padding(4.dp)
                        .size(18.dp),
                )
            }
            PageMenu(index, page, state.pages.size, menu, onDismiss = { menu = false }, actions = actions)
        }
        Text(
            text = "${index + 1}",
            style = MaterialTheme.typography.labelMedium,
            fontWeight = if (current) FontWeight.SemiBold else FontWeight.Normal,
            color = if (current) ink.accent else ink.onSurfaceMuted,
            modifier = Modifier.padding(top = Spacing.s1),
        )
    }
}

@Composable
private fun PageMenu(index: Int, page: PageSummary, count: Int, expanded: Boolean, onDismiss: () -> Unit, actions: PageActions) {
    val items = listOf(
        Triple(R.string.duplicate_page, true) { actions.onDuplicate(index) },
        Triple(R.string.move_earlier, index > 0) { actions.onMove(index, index - 1) },
        Triple(R.string.move_later, index < count - 1) { actions.onMove(index, index + 1) },
        Triple(if (page.bookmarked) R.string.remove_bookmark else R.string.bookmark_page, true) { actions.onToggleBookmark(index) },
        Triple(R.string.change_paper, true) { actions.onChangePaper(index) },
        Triple(R.string.delete_page, true) { actions.onDelete(index) },
    )
    InkDropdownMenu(expanded = expanded, onDismissRequest = onDismiss) {
        for ((label, enabled, action) in items) {
            DropdownMenuItem(
                text = { Text(stringResource(label)) },
                enabled = enabled,
                onClick = {
                    onDismiss()
                    action()
                },
            )
        }
    }
}

@Composable
private fun BookmarkList(state: EditorState, actions: PageActions) {
    val ink = LocalInkColors.current
    val marked = state.pages.withIndex().filter { it.value.bookmarked }
    if (marked.isEmpty()) {
        Text(
            stringResource(R.string.no_bookmarks),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(Spacing.s4),
        )
        return
    }
    // Bookmarks always follow page order (PAG-10).
    LazyColumn(contentPadding = PaddingValues(horizontal = Spacing.s3)) {
        itemsIndexed(marked, key = { _, it -> it.value.id }) { _, (index, _) ->
            val on = index == state.currentIndex
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = Size.hitTarget)
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (on) ink.surfaceRaised else ink.surface)
                    .clickable { actions.onOpen(index) }
                    .padding(horizontal = Spacing.s3),
            ) {
                Icon(painterResource(R.drawable.ic_bookmark), contentDescription = null, tint = ink.danger, modifier = Modifier.size(18.dp))
                Text(
                    stringResource(R.string.page_number, index + 1),
                    style = MaterialTheme.typography.bodyLarge,
                    color = if (on) ink.accent else ink.onSurface,
                    modifier = Modifier
                        .weight(1f)
                        .padding(start = Spacing.s3),
                )
            }
        }
    }
}
