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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.geometry.CornerRadius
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

/** A tab the canvas adds to the panel: Outline after Pages, Layers at the end. */
class PanelExtra(val label: Int, val onShow: () -> Unit = {}, val content: @Composable () -> Unit)

/**
 * The document panel on the leading side (PAG-08, PAG-10; flow 2, Pages A1 and A4): Pages, then the
 * canvas's Outline, Bookmarks and the canvas's Layers on a sunken track, the open one raised. Page
 * thumbnails with numbers and bookmark ribbons; long press a page for its actions. Add page at the foot.
 */
@Composable
fun PagesPanel(
    state: EditorState,
    actions: PageActions,
    modifier: Modifier = Modifier,
    outline: PanelExtra? = null,
    layers: PanelExtra? = null,
) {
    val ink = LocalInkColors.current
    val pages = PanelExtra(R.string.tab_pages) { PageGrid(state, actions) }
    val bookmarks = PanelExtra(R.string.tab_bookmarks) { BookmarkList(state, actions) }
    val tabs = listOfNotNull(pages, outline, bookmarks, layers)
    var tab by rememberSaveable { mutableStateOf(0) }
    val open = tabs.getOrElse(tab) { pages }
    Surface(color = ink.surface, modifier = modifier.fillMaxHeight().testTag("pagesPanel")) {
        Column {
            org.inkstead.app.canvas.SegmentedTabs(
                tabs = tabs.map { stringResource(it.label) },
                selected = tabs.indexOf(open),
                onSelect = { i ->
                    tab = i
                    tabs[i].onShow()
                },
                modifier = Modifier.padding(start = 14.dp, end = 14.dp, top = 14.dp, bottom = 10.dp),
            )
            Box(Modifier.weight(1f)) { open.content() }
            if (open === pages || open === bookmarks) {
                Box(Modifier.fillMaxWidth().height(1.dp).background(ink.surfaceSunken))
                Surface(
                    color = ink.surfaceRaised,
                    shape = RoundedCornerShape(14.dp),
                    border = BorderStroke(1.dp, ink.outline),
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 14.dp, vertical = Spacing.s3)
                        .heightIn(min = Size.hitTarget)
                        .clip(RoundedCornerShape(14.dp))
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
}

/**
 * The page strip (flow 2, Writing A3): the pages in a 128 dp column on the leading side while the
 * panel is closed, the open page ringed in the accent, and a dashed Add page at the end.
 */
@Composable
fun PageStrip(state: EditorState, actions: PageActions, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val list = rememberLazyListState()
    LaunchedEffect(state.currentIndex) {
        list.animateScrollToItem(maxOf(0, state.currentIndex - 1))
    }
    LazyColumn(
        state = list,
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
        contentPadding = PaddingValues(vertical = 14.dp),
        modifier = modifier
            .width(128.dp)
            .fillMaxHeight()
            .background(ink.surface)
            .testTag("pageStrip"),
    ) {
        itemsIndexed(state.pages, key = { _, p -> p.id }) { index, page ->
            val current = index == state.currentIndex
            val label = stringResource(R.string.page_number, index + 1)
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier
                    .clickable { actions.onOpen(index) }
                    .semantics(mergeDescendants = true) { contentDescription = label; selected = current }
                    .testTag("stripPage-$index"),
            ) {
                PageThumbnail(
                    page = page,
                    version = state.savedVersions[page.id] ?: 0,
                    loadSvg = actions.loadSvg,
                    modifier = Modifier
                        .width(84.dp)
                        .aspectRatio(page.width / page.height)
                        .shadow(2.dp, RoundedCornerShape(4.dp))
                        .clip(RoundedCornerShape(4.dp))
                        .border(if (current) 2.5.dp else 1.dp, if (current) ink.accent else ink.outline, RoundedCornerShape(4.dp)),
                )
                Text(
                    text = "${index + 1}",
                    style = MaterialTheme.typography.labelMedium,
                    fontWeight = if (current) FontWeight.SemiBold else FontWeight.Normal,
                    color = if (current) ink.accent else ink.onSurfaceMuted,
                    modifier = Modifier.padding(top = Spacing.s1),
                )
            }
        }
        item(key = "add") {
            val dash = PathEffect.dashPathEffect(floatArrayOf(10f, 7f))
            val label = stringResource(R.string.add_page)
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .width(84.dp)
                    .height(40.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .drawBehind {
                        drawRoundRect(
                            ink.outline,
                            cornerRadius = CornerRadius(10.dp.toPx()),
                            style = Stroke(width = 1.5.dp.toPx(), pathEffect = dash),
                        )
                    }
                    .clickable(onClick = actions.onAddPage)
                    .semantics { contentDescription = label; role = Role.Button }
                    .testTag("stripAddPage"),
            ) {
                Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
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
                    .clip(RoundedCornerShape(4.dp))
                    .border(if (current) 2.5.dp else 1.dp, if (current) ink.accent else ink.outline, RoundedCornerShape(4.dp))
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
