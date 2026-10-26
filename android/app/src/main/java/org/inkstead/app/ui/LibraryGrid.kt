// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.BorderStroke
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
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors

private const val PLACEHOLDER_TILES = 8

/** The "All notes" grid. M0 shows empty placeholder tiles; the library arrives in M1. */
@Composable
fun LibraryGrid(modifier: Modifier = Modifier) {
    LazyVerticalGrid(
        columns = GridCells.Adaptive(minSize = 160.dp),
        contentPadding = PaddingValues(Spacing.s4),
        horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
        verticalArrangement = Arrangement.spacedBy(Spacing.s6),
        modifier = modifier
            .fillMaxSize()
            .testTag("libraryGrid"),
    ) {
        items(PLACEHOLDER_TILES) { PlaceholderTile() }
    }
}

@Composable
private fun PlaceholderTile() {
    val ink = LocalInkColors.current
    Column {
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
                    painterResource(R.drawable.ic_notebook),
                    contentDescription = null,
                    tint = ink.outlineStrong,
                    modifier = Modifier.padding(Spacing.s4),
                )
            }
        }
        Text(
            text = stringResource(R.string.placeholder_title),
            style = MaterialTheme.typography.titleSmall,
            color = ink.onSurface,
            modifier = Modifier.padding(top = Spacing.s2),
        )
    }
}

/** Stand-in for every place that has no screen yet. */
@Composable
fun PlaceholderScreen(modifier: Modifier = Modifier) {
    Box(contentAlignment = Alignment.Center, modifier = modifier.fillMaxSize()) {
        Text(
            text = stringResource(R.string.placeholder_empty),
            style = MaterialTheme.typography.bodyLarge,
            color = LocalInkColors.current.onSurfaceMuted,
            modifier = Modifier.padding(Size.hitTarget),
        )
    }
}
