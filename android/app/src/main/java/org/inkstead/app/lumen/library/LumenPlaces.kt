// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.ui.ClearRecentButton
import org.inkstead.app.ui.ItemActions
import org.inkstead.app.ui.ItemRow
import org.inkstead.app.ui.currentWidthClass

/** The line under a place's title ("What you opened last"), muted. */
@Composable
private fun PlaceLine(text: String) {
    Text(text, style = MaterialTheme.typography.bodyMedium, color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.padding(bottom = Spacing.s2))
}

/**
 * Recent in Lumen: the last opened items as one group of rows on the grouped canvas, each with its folder; Clear at the
 * end of the line. Empty, the Lumen empty block with Go to All notes.
 */
@Composable
fun LumenRecentScreen(repository: org.inkstead.app.editor.InkRepository, items: List<LibraryItem>, onOpen: (LibraryItem) -> Unit, onClear: () -> Unit, onAllNotes: (() -> Unit)?, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    if (items.isEmpty()) {
        LumenEmptyBlock(
            stringResource(R.string.empty_recent),
            modifier.background(ink.surfaceGrouped),
            icon = R.drawable.ic_recent,
            body = stringResource(R.string.empty_recent_line),
            primary = onAllNotes?.let { stringResource(R.string.go_to_all_notes) to it },
            primaryIcon = null,
        )
        return
    }
    val margin = LumenLibraryLook.margin()
    LazyColumn(modifier.fillMaxSize().background(ink.surfaceGrouped).testTag("recentList"), contentPadding = PaddingValues(start = margin, end = margin, top = Spacing.s2, bottom = Spacing.s6)) {
        item(key = "intro") {
            LumenSectionTitle(null) { ClearRecentButton(onClear) }
            PlaceLine(stringResource(R.string.recent_intro))
        }
        itemsIndexed(items, key = { _, it -> it.path }) { i, item ->
            Box(Modifier.padding(top = if (i == 0) 0.dp else LumenLibraryLook.rowGap).lumenSegment(i, items.size)) {
                ItemRow(item, actions = null, onClick = { onOpen(item) }, showFolder = true, lumen = true,
                    trailing = { ReadingProgress(repository, item) })
            }
        }
    }
}

/** Pinned in Lumen: the pinned items as Lumen tiles on the grouped canvas, in the order they were pinned. */
@Composable
fun LumenPinnedScreen(items: List<LibraryItem>, actions: ItemActions, onOpen: (LibraryItem) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    if (items.isEmpty()) {
        LumenEmptyBlock(stringResource(R.string.empty_pinned), modifier.background(ink.surfaceGrouped), icon = R.drawable.ic_pin)
        return
    }
    val margin = LumenLibraryLook.margin()
    val compact = currentWidthClass().isCompact
    LazyVerticalGrid(
        columns = if (compact) GridCells.Fixed(if (LocalDensity.current.fontScale >= 1.3f) 2 else 3) else GridCells.Adaptive(minSize = 136.dp),
        contentPadding = PaddingValues(start = margin, end = margin, top = Spacing.s2, bottom = Spacing.s6),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
        modifier = modifier.fillMaxSize().background(ink.surfaceGrouped).testTag("pinnedGrid"),
    ) {
        item(key = "intro", span = { GridItemSpan(maxLineSpan) }) { PlaceLine(stringResource(R.string.pinned_intro)) }
        items(items, key = { it.path }) { item ->
            LumenItemTile(item, actions, onClick = { onOpen(item) }, showFolder = true)
        }
    }
}
