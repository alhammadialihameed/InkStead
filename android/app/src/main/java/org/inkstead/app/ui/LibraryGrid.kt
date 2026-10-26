// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.NotebookInfo

/**
 * The "All notes" grid: one tile per notebook and a tile to make a new one. On first use, when
 * the library is empty, it makes a notebook so there is something to write in.
 */
@Composable
fun LibraryGrid(repository: InkRepository, onOpen: (String) -> Unit, modifier: Modifier = Modifier) {
    var notebooks by remember { mutableStateOf<List<NotebookInfo>?>(null) }
    var failed by remember { mutableStateOf(false) }
    val firstTitle = stringResource(R.string.first_notebook_title)
    LaunchedEffect(repository) {
        runCatching {
            repository.notebooks().ifEmpty {
                repository.createNotebook(firstTitle)
                repository.notebooks()
            }
        }.onSuccess { notebooks = it }.onFailure { failed = true }
    }
    if (failed) {
        PlaceholderScreen(text = stringResource(R.string.library_error), modifier = modifier)
        return
    }
    val newTitle = stringResource(R.string.new_notebook_title, (notebooks?.size ?: 0) + 1)
    LazyVerticalGrid(
        columns = GridCells.Adaptive(minSize = 160.dp),
        contentPadding = PaddingValues(Spacing.s4),
        horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
        verticalArrangement = Arrangement.spacedBy(Spacing.s6),
        modifier = modifier
            .fillMaxSize()
            .testTag("libraryGrid"),
    ) {
        item(key = "new") {
            Tile(
                title = stringResource(R.string.new_notebook),
                icon = R.drawable.ic_plus,
                tag = "newNotebook",
                onClick = {
                    runCatching { repository.createNotebook(newTitle) }
                        .onSuccess { created -> onOpen(created.id) }
                        .onFailure { failed = true }
                },
            )
        }
        items(notebooks.orEmpty(), key = { it.id }) { nb ->
            Tile(title = nb.title, icon = R.drawable.ic_notebook, tag = "notebook-${nb.title}", onClick = { onOpen(nb.id) })
        }
    }
}

@Composable
private fun Tile(title: String, icon: Int, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Column(
        modifier = Modifier
            .clickable(role = Role.Button, onClick = onClick)
            .testTag(tag),
    ) {
        Surface(
            color = ink.surfaceRaised,
            shape = MaterialTheme.shapes.medium,
            border = BorderStroke(1.dp, ink.outline),
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(3f / 4f),
        ) {
            Box(contentAlignment = Alignment.Center) {
                Icon(
                    painterResource(icon),
                    contentDescription = null,
                    tint = ink.outlineStrong,
                    modifier = Modifier.padding(Spacing.s4),
                )
            }
        }
        Text(
            text = title,
            style = MaterialTheme.typography.titleSmall,
            color = ink.onSurface,
            maxLines = 2,
            modifier = Modifier.padding(top = Spacing.s2),
        )
    }
}

/** Stand-in for every place that has no screen yet. */
@Composable
fun PlaceholderScreen(modifier: Modifier = Modifier, text: String = stringResource(R.string.placeholder_empty)) {
    Box(contentAlignment = Alignment.Center, modifier = modifier.fillMaxSize()) {
        Text(
            text = text,
            style = MaterialTheme.typography.bodyLarge,
            color = LocalInkColors.current.onSurfaceMuted,
            modifier = Modifier.padding(Size.hitTarget),
        )
    }
}
