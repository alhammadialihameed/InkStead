// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.animation.AnimatedVisibility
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
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkEdge
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.inkSlideIn
import org.inkstead.app.design.inkSlideOut
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.EditorState
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/** What the overview's selection bar does with the chosen pages (ids in page order). */
class OverviewActions(
    /** Rotate left (-1) and Rotate right (1), PAG-28. */
    val onRotate: (List<String>, Int) -> Unit = { _, _ -> },
    val onDuplicate: (List<String>) -> Unit,
    val onPaper: (List<Int>) -> Unit,
    val onBookmark: (List<String>, Boolean) -> Unit,
    /** Null when the notebook can't export a PDF. */
    val onExport: ((List<String>) -> Unit)?,
    val onDelete: (List<String>) -> Unit,
    /** Move to (PAG-08): the other notebooks, moving to one by id and title, and to a new one by name. */
    val notebooks: () -> List<org.inkstead.app.ink.NotebookInfo> = { emptyList() },
    val onMoveTo: ((List<String>, String, String) -> Unit)? = null,
    val onMoveToNew: ((List<String>, String) -> Unit)? = null,
)

/**
 * The page overview (PAG-08; flow 2 `e2-overview`, `e2-overview-select`, `e2-phone-overview`): every
 * page full screen, the current one ringed, bookmarks with their ribbon. Tap a page to go there, hold
 * one for its page menu; Select picks several for the bar at the bottom. Deleted pages wait at the
 * end for 30 days.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun PageOverview(
    state: EditorState,
    title: String,
    actions: PageActions,
    overview: OverviewActions,
    onDismiss: () -> Unit,
    /** The editor's toast, shown over the overview too (Undo after Delete or Move to). */
    toast: String? = null,
    toastAction: Pair<String, () -> Unit>? = null,
) {
    val ink = LocalInkColors.current
    var askNewNotebook by remember { mutableStateOf(false) }
    var selecting by rememberSaveable { mutableStateOf(false) }
    var selected by remember { mutableStateOf(setOf<String>()) }
    val chosen = state.pages.map { it.id }.filter { it in selected }
    val phone = LocalConfiguration.current.screenWidthDp < 600
    InkDialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Surface(color = ink.surfaceSunken, modifier = Modifier.fillMaxSize().testTag("overview")) {
            Box {
                Column(Modifier.statusBarsPadding()) {
                    Header(
                        count = state.pages.size,
                        title = if (selecting) stringResource(R.string.ov_selected, selected.size) else title,
                        selecting = selecting,
                        allSelected = selected.size == state.pages.size,
                        onSelectAll = { selected = if (selected.size == state.pages.size) emptySet() else state.pages.map { it.id }.toSet() },
                        onSelect = { selecting = true },
                        onDone = {
                            if (selecting) {
                                selecting = false
                                selected = emptySet()
                            } else {
                                onDismiss()
                            }
                        },
                    )
                    LazyVerticalGrid(
                        columns = GridCells.Adaptive(minSize = if (phone) 100.dp else 140.dp),
                        contentPadding = PaddingValues(start = Spacing.s4, end = Spacing.s4, top = Spacing.s4, bottom = if (selecting) (if (phone) 200.dp else 120.dp) else Spacing.s6),
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
                        verticalArrangement = Arrangement.spacedBy(Spacing.s4),
                        modifier = Modifier.weight(1f).navigationBarsPadding().testTag("overviewGrid"),
                    ) {
                        itemsIndexed(state.pages, key = { _, p -> p.id }) { index, page ->
                            val current = index == state.currentIndex
                            val isSelected = page.id in selected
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
                                            .border(
                                                if (current || isSelected) 2.5.dp else 1.dp,
                                                if (current || isSelected) ink.accent else ink.outline,
                                                RoundedCornerShape(4.dp),
                                            )
                                            .combinedClickable(
                                                onClick = {
                                                    if (selecting) {
                                                        selected = if (isSelected) selected - page.id else selected + page.id
                                                    } else {
                                                        actions.onOpen(index)
                                                        onDismiss()
                                                    }
                                                },
                                                onLongClick = { if (!selecting) menu = true },
                                            )
                                            .semantics {
                                                contentDescription = label
                                                if (selecting) {
                                                    role = Role.Checkbox
                                                    toggleableState = ToggleableState(isSelected)
                                                } else {
                                                    this.selected = current
                                                }
                                            }
                                            .testTag("overviewPage-$index"),
                                    )
                                    if (page.bookmarked) {
                                        val marked = stringResource(R.string.bookmarked)
                                        Ribbon(Modifier.align(Alignment.TopEnd).padding(end = 8.dp).semantics { contentDescription = marked })
                                    }
                                    if (selecting) {
                                        Box(
                                            contentAlignment = Alignment.Center,
                                            modifier = Modifier
                                                .align(Alignment.TopStart)
                                                .padding(Spacing.s2)
                                                .size(24.dp)
                                                .clip(CircleShape)
                                                .background(if (isSelected) ink.accent else ink.surface)
                                                .border(1.5.dp, if (isSelected) ink.accent else ink.onSurfaceMuted, CircleShape),
                                        ) {
                                            if (isSelected) Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.onAccent, modifier = Modifier.size(16.dp))
                                        }
                                    }
                                    PageMenu(index, page, state.pages.size, menu, onDismiss = { menu = false }, actions = actions)
                                }
                                Text(
                                    "${index + 1}",
                                    style = MaterialTheme.typography.labelMedium,
                                    fontWeight = if (current) FontWeight.SemiBold else FontWeight.Normal,
                                    color = if (current) ink.accent else ink.onSurfaceMuted,
                                    modifier = Modifier.padding(top = Spacing.s1),
                                )
                            }
                        }
                        val restore = actions.onRestore
                        // Deleted pages inline at the end of the overview, each with Restore (Ali 2026-11-26, A3).
                        if (!selecting && restore != null && state.deletedPages.isNotEmpty()) {
                            item(key = "deletedHeader", span = { GridItemSpan(maxLineSpan) }) {
                                Column(Modifier.padding(top = Spacing.s4).testTag("overviewDeleted")) {
                                    Text(
                                        stringResource(R.string.deleted_pages),
                                        style = MaterialTheme.typography.titleMedium,
                                        color = ink.onSurface,
                                        modifier = Modifier.semantics { heading() },
                                    )
                                    Text(stringResource(R.string.deleted_pages_note), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                                }
                            }
                            items(state.deletedPages.size, key = { "deleted-" + state.deletedPages[it].id }) { i ->
                                DeletedPageTile(state.deletedPages[i], actions.loadSvg, actions.assetFile, restore)
                            }
                        }
                    }
                }
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = Spacing.s4),
                ) {
                AnimatedVisibility(
                    visible = toast != null,
                    enter = inkSlideIn(InkEdge.Bottom, Motion.toast),
                    exit = inkSlideOut(InkEdge.Bottom, Motion.toast),
                ) {
                    Toast(toast.orEmpty(), toastAction, actionTag = "overviewToastAction")
                }
                AnimatedVisibility(
                    visible = selecting,
                    enter = inkSlideIn(InkEdge.Bottom, Motion.bar),
                    exit = inkSlideOut(InkEdge.Bottom, Motion.bar),
                ) {
                    SelectionBar(
                        enabled = chosen.isNotEmpty(),
                        allMarked = chosen.isNotEmpty() && chosen.all { id -> state.pages.firstOrNull { it.id == id }?.bookmarked == true },
                        overview = overview,
                        onRotate = { quarters -> overview.onRotate(chosen, quarters) },
                        onDuplicate = {
                            overview.onDuplicate(chosen)
                            selected = emptySet()
                        },
                        onPaper = { overview.onPaper(state.pages.withIndex().filter { it.value.id in selected }.map { it.index }) },
                        onBookmark = { on -> overview.onBookmark(chosen, on) },
                        onExport = { overview.onExport?.invoke(chosen) },
                        onDelete = {
                            overview.onDelete(chosen)
                            selected = emptySet()
                            selecting = false
                        },
                        onMoveTo = overview.onMoveTo?.let { move ->
                            { to: String, title: String ->
                                move(chosen, to, title)
                                selected = emptySet()
                                selecting = false
                            }
                        },
                        onMoveToNew = if (overview.onMoveToNew != null) ({ askNewNotebook = true }) else null,
                    )
                }
                }
            }
        }
        val moveNew = overview.onMoveToNew
        if (askNewNotebook && moveNew != null) {
            var name by remember { mutableStateOf("") }
            org.inkstead.app.design.InkAlertDialog(
                onDismissRequest = { askNewNotebook = false },
                title = { Text(stringResource(R.string.new_notebook)) },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        Text(stringResource(R.string.ov_new_notebook_hint))
                        androidx.compose.material3.OutlinedTextField(
                            value = name,
                            onValueChange = { name = it },
                            label = { Text(stringResource(R.string.ov_name)) },
                            singleLine = true,
                            modifier = Modifier.testTag("overviewNewNotebookName"),
                        )
                    }
                },
                confirmButton = {
                    InkButton(stringResource(R.string.ov_move), {
                        askNewNotebook = false
                        moveNew(chosen, name)
                        selected = emptySet()
                        selecting = false
                    }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("overviewNewNotebookMove"))
                },
                dismissButton = { InkButton(stringResource(R.string.cancel), { askNewNotebook = false }, style = InkButtonStyle.Quiet) },
            )
        }
    }
}

@Composable
private fun Header(
    count: Int,
    title: String,
    selecting: Boolean,
    allSelected: Boolean,
    onSelectAll: () -> Unit,
    onSelect: () -> Unit,
    onDone: () -> Unit,
) {
    val ink = LocalInkColors.current
    Surface(color = ink.surface) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = Spacing.s2),
        ) {
            Box(Modifier.widthIn(min = 96.dp)) {
                if (selecting) {
                    InkButton(stringResource(if (allSelected) R.string.ov_select_none else R.string.ov_select_all), onSelectAll, style = InkButtonStyle.Quiet, modifier = Modifier.heightIn(min = Size.hitTarget).testTag("overviewSelectAll"))
                }
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.weight(1f).semantics(mergeDescendants = true) { heading() }) {
                Text(pluralStringResource(R.plurals.pages_count, count, count), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                Text(
                    title,
                    style = MaterialTheme.typography.titleMedium,
                    color = ink.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.testTag("overviewTitle"),
                )
            }
            Row(Modifier.widthIn(min = 96.dp), horizontalArrangement = Arrangement.End) {
                if (!selecting) {
                    InkButton(stringResource(R.string.ov_select), onSelect, style = InkButtonStyle.Quiet, modifier = Modifier.heightIn(min = Size.hitTarget).testTag("overviewSelect"))
                }
                InkButton(stringResource(R.string.done), onDone, style = InkButtonStyle.Quiet, modifier = Modifier.heightIn(min = Size.hitTarget).testTag("overviewDone"))
            }
        }
    }
}

/** The bar at the bottom while selecting (`e2-overview-select`): icon over label, Delete last in red. */
@Composable
private fun SelectionBar(
    enabled: Boolean,
    allMarked: Boolean,
    overview: OverviewActions,
    onRotate: (Int) -> Unit,
    onDuplicate: () -> Unit,
    onPaper: () -> Unit,
    onBookmark: (Boolean) -> Unit,
    onExport: () -> Unit,
    onDelete: () -> Unit,
    onMoveTo: ((String, String) -> Unit)? = null,
    onMoveToNew: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    var moveMenu by remember { mutableStateOf(false) }
    var moreMenu by remember { mutableStateOf(false) }
    // A phone (Ali 2026-11-26, A4): one Rotate on the bar, Paper, Bookmark and Export under More.
    val phone = androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp < 600
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(28.dp),
        shadowElevation = 6.dp,
        modifier = Modifier.testTag("overviewBar"),
    ) {
        // On a phone the eight actions (64 dp each at least) don't fit one row: they go on to a second row instead
        // of running off the screen, where Move to and Delete couldn't be reached.
        androidx.compose.foundation.layout.FlowRow(
            horizontalArrangement = Arrangement.Center,
            modifier = Modifier.padding(horizontal = Spacing.s2),
        ) {
            if (phone) {
                // One Rotate, a quarter turn to the right each tap.
                BarAction(R.drawable.ic_rotate_right, R.string.m12_rotate, "overviewRotate", enabled) { onRotate(1) }
                BarAction(R.drawable.ic_duplicate, R.string.ov_duplicate, "overviewDuplicate", enabled, onClick = onDuplicate)
            } else {
            // PAG-28 (`Pages: rotate`): Rotate left and Rotate right come first.
            BarAction(R.drawable.ic_rotate, R.string.m12_rotate_left, "overviewRotateLeft", enabled) { onRotate(-1) }
            BarAction(R.drawable.ic_rotate_right, R.string.m12_rotate_right, "overviewRotateRight", enabled) { onRotate(1) }
            BarAction(R.drawable.ic_duplicate, R.string.ov_duplicate, "overviewDuplicate", enabled, onClick = onDuplicate)
            BarAction(R.drawable.ic_paper, R.string.paper, "overviewPaper", enabled, onClick = onPaper)
            BarAction(
                if (allMarked) R.drawable.ic_bookmark_filled else R.drawable.ic_bookmark,
                if (allMarked) R.string.remove_bookmark else R.string.ov_bookmark,
                "overviewBookmark",
                enabled,
            ) { onBookmark(!allMarked) }
            if (overview.onExport != null) BarAction(R.drawable.ic_share, R.string.ov_export, "overviewExport", enabled, onClick = onExport)
            }
            if (onMoveTo != null) {
                Box {
                    BarAction(R.drawable.ic_folder, R.string.ov_move_to, "overviewMoveTo", enabled) { moveMenu = true }
                    // Move to (`e2-overview-select`): the other notebooks, then New notebook….
                    org.inkstead.app.design.InkDropdownMenu(expanded = moveMenu, onDismissRequest = { moveMenu = false }) {
                        overview.notebooks().forEach { nb ->
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text(nb.title) },
                                onClick = {
                                    moveMenu = false
                                    onMoveTo(nb.id, nb.title)
                                },
                                modifier = Modifier.heightIn(min = 48.dp),
                            )
                        }
                        androidx.compose.material3.HorizontalDivider()
                        androidx.compose.material3.DropdownMenuItem(
                            text = { Text(stringResource(R.string.ov_new_notebook)) },
                            onClick = {
                                moveMenu = false
                                onMoveToNew?.invoke()
                            },
                            modifier = Modifier.heightIn(min = 48.dp).testTag("overviewNewNotebook"),
                        )
                    }
                }
            }
            BarAction(R.drawable.ic_trash, R.string.delete, "overviewDelete", enabled, danger = true, onClick = onDelete)
            if (phone) {
                Box {
                    BarAction(R.drawable.ic_more, R.string.more, "overviewMore", enabled) { moreMenu = true }
                    org.inkstead.app.design.InkDropdownMenu(expanded = moreMenu, onDismissRequest = { moreMenu = false }) {
                        @Composable fun item(label: Int, tag: String, action: () -> Unit) = androidx.compose.material3.DropdownMenuItem(
                            text = { Text(stringResource(label)) },
                            onClick = { moreMenu = false; action() },
                            modifier = Modifier.heightIn(min = 48.dp).testTag(tag),
                        )
                        item(R.string.paper, "overviewPaper", onPaper)
                        item(if (allMarked) R.string.remove_bookmark else R.string.ov_bookmark, "overviewBookmark") { onBookmark(!allMarked) }
                        if (overview.onExport != null) item(R.string.ov_export, "overviewExport", onExport)
                    }
                }
            }
        }
    }
}

@Composable
private fun BarAction(icon: Int, label: Int, tag: String, enabled: Boolean, danger: Boolean = false, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val color = if (danger) ink.danger else ink.onSurface
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = Modifier
            .widthIn(min = 64.dp)
            .heightIn(min = 56.dp)
            .clip(RoundedCornerShape(16.dp))
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .alpha(if (enabled) 1f else 0.4f)
            .padding(horizontal = Spacing.s2)
            .testTag(tag),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = color)
        Text(stringResource(label), style = MaterialTheme.typography.labelSmall, color = color, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
    }
}
