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
import androidx.compose.foundation.layout.offset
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
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.heading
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
    /** The file of a picture on a page (`assets/…`), so thumbnails show it; null leaves pictures out. */
    val assetFile: ((String) -> java.io.File?)? = null,
    /** The page menu's canvas rows (lock, read mode, live math) for the page at an index; they get a function that closes the menu. */
    val extra: (@Composable (index: Int, close: () -> Unit) -> Unit)? = null,
    /** Restore for a page in Deleted pages (PAG-08); null hides Deleted pages. */
    val onRestore: ((String) -> Unit)? = null,
    /** Opens the page overview, every page full screen (PAG-08, `e2-overview`). */
    val onOverview: (() -> Unit)? = null,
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
    /** The notebook's outline: its top-level headings group the pages (flow 2, Pages A1). */
    headings: List<org.inkstead.app.ink.OutlineItem> = emptyList(),
) {
    val ink = LocalInkColors.current
    val groups = remember(state.pages, headings) { PageGroups.group(state.pages, headings) }
    var asList by rememberSaveable { mutableStateOf(false) }
    val pages = PanelExtra(R.string.tab_pages) {
        Column {
            PagesHeader(state.pages.size, grouped = groups != null, asList = asList, onToggle = { asList = !asList }, onOverview = actions.onOverview)
            Box(Modifier.weight(1f)) {
                if (asList) PageList(state, actions, state.pages, headings) else PageGrid(state, actions, groups)
            }
            // Deleted pages wait at the end of the overview for 30 days (PAG-08).
            val restore = actions.onRestore
            if (restore != null && state.deletedPages.isNotEmpty()) {
                var showsDeleted by rememberSaveable { mutableStateOf(false) }
                DeletedPagesRow(
                    state.deletedPages.size,
                    onClick = { showsDeleted = true },
                    modifier = Modifier.padding(horizontal = 14.dp, vertical = Spacing.s2),
                )
                if (showsDeleted) {
                    DeletedPagesSheet(
                        pages = state.deletedPages,
                        loadSvg = actions.loadSvg,
                        assetFile = actions.assetFile,
                        onRestore = { id ->
                            restore(id)
                            if (state.deletedPages.size <= 1) showsDeleted = false
                        },
                        onDismiss = { showsDeleted = false },
                    )
                }
            }
        }
    }
    val bookmarks = PanelExtra(R.string.tab_bookmarks) { BookmarkList(state, actions, headings) }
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
 * panel is closed, the open page ringed in the accent, and a dashed Add page at the end. While
 * find is open, a page with matches carries their count (flow 5, Search A3).
 */
@Composable
fun PageStrip(state: EditorState, actions: PageActions, modifier: Modifier = Modifier, hitCounts: Map<String, Int> = emptyMap()) {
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
            val hits = hitCounts[page.id] ?: 0
            val label = if (hits > 0) {
                androidx.compose.ui.res.pluralStringResource(R.plurals.find_page_matches, hits, index + 1, hits)
            } else {
                stringResource(R.string.page_number, index + 1)
            }
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier
                    .clickable { actions.onOpen(index) }
                    .semantics(mergeDescendants = true) { contentDescription = label; selected = current }
                    .testTag("stripPage-$index"),
            ) {
                Box {
                    PageThumbnail(
                        page = page,
                        version = state.savedVersions[page.id] ?: 0,
                        paperColor = state.papers[page.id]?.color.orEmpty(),
                        loadSvg = actions.loadSvg,
                        assetFile = actions.assetFile,
                        modifier = Modifier
                            .width(84.dp)
                            .aspectRatio(page.turn.width / page.turn.height)
                            .shadow(2.dp, RoundedCornerShape(4.dp))
                            .clip(RoundedCornerShape(4.dp))
                            .border(if (current) 2.5.dp else 1.dp, if (current) ink.accent else ink.outline, RoundedCornerShape(4.dp)),
                    )
                    if (hits > 0) PageHitBadge(index + 1, hits, Modifier.align(Alignment.TopEnd).offset(x = 7.dp, y = (-7).dp))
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

/** "48 pages, grouped by your headings" (or "4 pages") and the grid or list button (flow 2, Pages A1). */
@Composable
private fun PagesHeader(count: Int, grouped: Boolean, asList: Boolean, onToggle: () -> Unit, onOverview: (() -> Unit)? = null) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 6.dp),
    ) {
        Text(
            androidx.compose.ui.res.pluralStringResource(if (grouped) R.plurals.pages_grouped else R.plurals.pages_count, count, count),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.weight(1f).testTag("pagesSummary"),
        )
        androidx.compose.material3.IconButton(onClick = onToggle, modifier = Modifier.testTag("pagesViewToggle")) {
            Icon(
                painterResource(if (asList) R.drawable.ic_grid else R.drawable.ic_list),
                contentDescription = stringResource(if (asList) R.string.view_as_grid else R.string.view_as_list),
                tint = ink.onSurface,
                modifier = Modifier.size(20.dp),
            )
        }
        if (onOverview != null) {
            androidx.compose.material3.IconButton(onClick = onOverview, modifier = Modifier.testTag("pagesOverview")) {
                Icon(
                    painterResource(R.drawable.ic_expand),
                    contentDescription = stringResource(R.string.more_page_overview),
                    tint = ink.onSurface,
                    modifier = Modifier.size(20.dp),
                )
            }
        }
    }
}

/** A heading over its pages, in the hand's face, with its first page ("p. 47"). */
@Composable
private fun GroupHeading(title: String, firstIndex: Int) {
    val ink = LocalInkColors.current
    val first = stringResource(R.string.pages_first_page, firstIndex + 1)
    Row(
        verticalAlignment = Alignment.Bottom,
        modifier = Modifier.fillMaxWidth().padding(top = Spacing.s2).semantics(mergeDescendants = true) { heading() },
    ) {
        Text(
            title,
            style = MaterialTheme.typography.titleMedium.copy(fontFamily = androidx.compose.ui.text.font.FontFamily(androidx.compose.ui.text.font.Font(R.font.caveat))),
            color = ink.onSurface,
            maxLines = 1,
            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        Text(first, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(start = Spacing.s2))
    }
}

@Composable
private fun PageGrid(state: EditorState, actions: PageActions, groups: List<PageGroup>?) {
    LazyVerticalGrid(
        columns = GridCells.Adaptive(minSize = 112.dp),
        contentPadding = PaddingValues(horizontal = Spacing.s3, vertical = Spacing.s2),
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        verticalArrangement = Arrangement.spacedBy(Spacing.s4),
    ) {
        if (groups == null) {
            itemsIndexed(state.pages, key = { _, p -> p.id }) { index, page ->
                PageTile(index, page, state, actions)
            }
        } else {
            groups.forEach { group ->
                if (group.title != null) {
                    item(key = "h-${group.firstIndex}", span = { androidx.compose.foundation.lazy.grid.GridItemSpan(maxLineSpan) }) {
                        GroupHeading(group.title, group.firstIndex)
                    }
                }
                group.indices.forEach { index ->
                    val page = state.pages[index]
                    item(key = page.id) { PageTile(index, page, state, actions) }
                }
            }
        }
    }
}

/** The list view: a small page, its number and the heading it sits under. */
@Composable
private fun PageList(state: EditorState, actions: PageActions, pages: List<PageSummary>, headings: List<org.inkstead.app.ink.OutlineItem>) {
    val ink = LocalInkColors.current
    LazyColumn(contentPadding = PaddingValues(horizontal = Spacing.s3, vertical = Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        itemsIndexed(pages, key = { _, p -> p.id }) { index, page ->
            val current = index == state.currentIndex
            val label = stringResource(R.string.page_number, index + 1)
            val heading = remember(pages, headings, index) { PageGroups.headingOf(index, pages, headings) }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (current) ink.surfaceRaised else ink.surface)
                    .clickable { actions.onOpen(index) }
                    .semantics(mergeDescendants = true) { selected = current }
                    .padding(Spacing.s2)
                    .testTag("pageRow-$index"),
            ) {
                Box {
                    PageThumbnail(
                        page = page,
                        version = state.savedVersions[page.id] ?: 0,
                        paperColor = state.papers[page.id]?.color.orEmpty(),
                        loadSvg = actions.loadSvg,
                        assetFile = actions.assetFile,
                        modifier = Modifier
                            .width(44.dp)
                            .aspectRatio(page.turn.width / page.turn.height)
                            .clip(RoundedCornerShape(3.dp))
                            .border(if (current) 2.dp else 1.dp, if (current) ink.accent else ink.outline, RoundedCornerShape(3.dp)),
                    )
                    if (page.bookmarked) Ribbon(Modifier.align(Alignment.TopEnd).padding(end = 3.dp), small = true)
                }
                Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
                    Text(label, style = MaterialTheme.typography.bodyLarge, color = if (current) ink.accent else ink.onSurface)
                    heading?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1) }
                }
            }
        }
    }
}

/** The bookmark ribbon over a page's top edge (flow 2, Pages A1); bookmarks have one color, red. */
@Composable
internal fun Ribbon(modifier: Modifier, small: Boolean = false) {
    val ink = LocalInkColors.current
    val w = if (small) 8.dp else 12.dp
    val h = if (small) 12.dp else 18.dp
    androidx.compose.foundation.Canvas(modifier.size(width = w, height = h)) {
        val path = androidx.compose.ui.graphics.Path().apply {
            moveTo(0f, 0f)
            lineTo(size.width, 0f)
            lineTo(size.width, size.height)
            lineTo(size.width / 2, size.height * 0.72f)
            lineTo(0f, size.height)
            close()
        }
        drawPath(path, ink.danger)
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
                paperColor = state.papers[page.id]?.color.orEmpty(),
                loadSvg = actions.loadSvg,
                        assetFile = actions.assetFile,
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(page.turn.width / page.turn.height)
                    .clip(RoundedCornerShape(4.dp))
                    .border(if (current) 2.5.dp else 1.dp, if (current) ink.accent else ink.outline, RoundedCornerShape(4.dp))
                    .combinedClickable(onClick = { actions.onOpen(index) }, onLongClick = { menu = true })
                    .semantics { contentDescription = label; selected = current }
                    .testTag("pageThumb-$index"),
            )
            if (page.bookmarked) {
                val marked = stringResource(R.string.bookmarked)
                Ribbon(Modifier.align(Alignment.TopEnd).padding(end = 8.dp).semantics { contentDescription = marked })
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

/** Delete page is dimmed on the only page (note menu T5). */
internal fun canDeletePage(pages: Int): Boolean = pages > 1

/**
 * The page menu (flow 2 `e2-page-menu`, flow 12 `f12-toggle`), Delete page last. A menu at the page
 * on a tablet; a bottom sheet on a phone (`e2-phone-page-menu`, Material 3: a bottom sheet instead of
 * a menu on compact screens), closed by a swipe down or Back.
 */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
internal fun PageMenu(index: Int, page: PageSummary, count: Int, expanded: Boolean, onDismiss: () -> Unit, actions: PageActions) {
    if (androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp < 600) {
        if (!expanded) return
        org.inkstead.app.design.InkBottomSheet(
            onDismissRequest = onDismiss,
            sheetState = androidx.compose.material3.rememberModalBottomSheetState(skipPartiallyExpanded = true),
        ) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .verticalScroll(androidx.compose.foundation.rememberScrollState())
                    .padding(bottom = Spacing.s4)
                    .testTag("pageMenuSheet"),
            ) {
                Text(
                    stringResource(R.string.page_number, index + 1),
                    style = MaterialTheme.typography.titleMedium,
                    color = LocalInkColors.current.onSurface,
                    modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2).semantics { heading() },
                )
                PageMenuItems(index, page, count, onDismiss, actions)
            }
        }
        return
    }
    InkDropdownMenu(expanded = expanded, onDismissRequest = onDismiss) {
        PageMenuItems(index, page, count, onDismiss, actions)
    }
}

@Composable
private fun PageMenuItems(index: Int, page: PageSummary, count: Int, onDismiss: () -> Unit, actions: PageActions) {
    val items = listOf(
        Triple(R.string.duplicate_page, true) { actions.onDuplicate(index) },
        Triple(R.string.more_change_paper, true) { actions.onChangePaper(index) },
        Triple(R.string.move_earlier, index > 0) { actions.onMove(index, index - 1) },
        Triple(R.string.move_later, index < count - 1) { actions.onMove(index, index + 1) },
        Triple(if (page.bookmarked) R.string.remove_bookmark else R.string.bookmark_page, true) { actions.onToggleBookmark(index) },
    )
    val tags = listOf("pageMenuDuplicate", "pageMenuPaper", "pageMenuUp", "pageMenuDown", "pageMenuBookmark")
    for ((k, item) in items.withIndex()) {
        val (label, enabled, action) = item
        DropdownMenuItem(
            text = { Text(stringResource(label)) },
            enabled = enabled,
            onClick = {
                onDismiss()
                action()
            },
            modifier = Modifier.testTag(tags[k]),
        )
    }
    actions.extra?.invoke(index, onDismiss)
    androidx.compose.material3.HorizontalDivider()
    val canDelete = canDeletePage(count)
    DropdownMenuItem(
        text = { Text(stringResource(R.string.delete_page), color = LocalInkColors.current.danger) },
        enabled = canDelete,
        onClick = {
            onDismiss()
            actions.onDelete(index)
        },
        // The danger color doesn't dim by itself (Material 3: disabled at 38 %).
        modifier = Modifier.testTag("pageMenuDelete").then(if (canDelete) Modifier else Modifier.alpha(DIMMED)),
    )
}

@Composable
private fun BookmarkList(state: EditorState, actions: PageActions, headings: List<org.inkstead.app.ink.OutlineItem>) {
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
                Ribbon(Modifier)
                // By the heading the page sits under where the outline has one, with its page.
                val heading = remember(state.pages, headings, index) { PageGroups.headingOf(index, state.pages, headings) }
                Text(
                    heading ?: stringResource(R.string.page_number, index + 1),
                    style = MaterialTheme.typography.bodyLarge,
                    color = if (on) ink.accent else ink.onSurface,
                    maxLines = 1,
                    modifier = Modifier
                        .weight(1f)
                        .padding(start = Spacing.s3),
                )
                if (heading != null) {
                    Text(stringResource(R.string.pages_first_page, index + 1), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                }
            }
        }
    }
}
