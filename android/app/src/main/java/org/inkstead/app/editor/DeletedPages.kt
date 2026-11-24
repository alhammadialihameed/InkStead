// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.ink.DeletedPage
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/**
 * The row at the end of the page overview that opens Deleted pages (PAG-08, `e2-overview`): full
 * width, with the number of pages in it.
 */
@Composable
internal fun DeletedPagesRow(count: Int, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surface,
        shape = RoundedCornerShape(12.dp),
        border = BorderStroke(1.dp, ink.outline),
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .clip(RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .testTag("deletedPages"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = 14.dp, vertical = Spacing.s3)) {
            Icon(painterResource(R.drawable.ic_trash), contentDescription = null, tint = ink.onSurfaceMuted)
            Text(
                stringResource(R.string.deleted_pages),
                style = MaterialTheme.typography.titleSmall,
                color = ink.onSurface,
                modifier = Modifier.weight(1f).padding(start = Spacing.s3),
            )
            Text("$count", style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Icon(
                painterResource(R.drawable.ic_chevron_right),
                contentDescription = null,
                tint = ink.onSurfaceMuted,
                modifier = Modifier.padding(start = Spacing.s1),
            )
        }
    }
}

/**
 * Deleted pages (PAG-08, `e2-deleted-pages`) in a Material 3 bottom sheet: each page faded, with its
 * number, the days it has left and Restore, which puts it back in its old place. Kept 30 days.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun DeletedPagesSheet(
    pages: List<DeletedPage>,
    loadSvg: (String) -> String,
    assetFile: ((String) -> java.io.File?)?,
    onRestore: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val ink = LocalInkColors.current
    InkBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.navigationBarsPadding().testTag("deletedPagesSheet")) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s2)) {
                Text(
                    stringResource(R.string.deleted_pages),
                    style = MaterialTheme.typography.titleLarge,
                    color = ink.onSurface,
                    modifier = Modifier.weight(1f),
                )
                InkButton(stringResource(R.string.done), onDismiss, style = InkButtonStyle.Quiet, modifier = Modifier.heightIn(min = Size.hitTarget).testTag("deletedPagesDone"))
            }
            Text(
                stringResource(R.string.deleted_pages_note),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s4),
            )
            LazyVerticalGrid(
                columns = GridCells.Adaptive(minSize = 112.dp),
                contentPadding = PaddingValues(Spacing.s4),
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                verticalArrangement = Arrangement.spacedBy(Spacing.s4),
            ) {
                items(pages, key = { it.id }) { deleted -> DeletedPageTile(deleted, loadSvg, assetFile, onRestore) }
            }
        }
    }
}

@Composable
private fun DeletedPageTile(
    deleted: DeletedPage,
    loadSvg: (String) -> String,
    assetFile: ((String) -> java.io.File?)?,
    onRestore: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    val restore = stringResource(R.string.restore_page, deleted.number)
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
        PageThumbnail(
            page = deleted.page,
            version = 0,
            loadSvg = loadSvg,
            assetFile = assetFile,
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(deleted.page.width / deleted.page.height)
                .alpha(0.45f)
                .clip(RoundedCornerShape(4.dp))
                .border(1.dp, ink.outline, RoundedCornerShape(4.dp)),
        )
        Text(
            stringResource(R.string.page_number, deleted.number),
            style = MaterialTheme.typography.labelLarge,
            color = ink.onSurface,
        )
        Text(
            pluralStringResource(R.plurals.days_left, deleted.daysLeft, deleted.daysLeft),
            style = MaterialTheme.typography.bodySmall,
            color = if (deleted.daysLeft <= 3) ink.danger else ink.onSurfaceMuted,
        )
        OutlinedButton(
            onClick = { onRestore(deleted.id) },
            modifier = Modifier
                .heightIn(min = Size.hitTarget)
                .semantics { contentDescription = restore }
                .testTag("restorePage-${deleted.number}"),
        ) {
            Icon(painterResource(R.drawable.ic_undo), contentDescription = null)
            Text(stringResource(R.string.restore), modifier = Modifier.padding(start = Spacing.s1))
        }
    }
}
