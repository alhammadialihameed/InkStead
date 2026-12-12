// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import java.text.NumberFormat
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.ui.isLockedNotebook

@Composable
internal fun readingLabel(repository: InkRepository, item: LibraryItem): String? {
    if (isLockedNotebook(item)) return null
    if (item.kind != ItemKind.Notebook && !item.path.endsWith(".pdf", true) && !item.path.endsWith(".epub", true)) return null
    val read = repository.overview(item.path, repository.recentRevision) { readingPosition(item.path) } ?: return null
    if (read.isFailure) return stringResource(R.string.lk_position_failed)
    val position = read.getOrNull() ?: return null
    val page = position.pageNumber
    if (page != null && position.total != null) return stringResource(R.string.doc_page_of, page, position.total)
    val percent = position.progress?.let { NumberFormat.getPercentInstance(LocalConfiguration.current.locales[0]).format(it) }
    return listOfNotNull(page?.let { stringResource(R.string.page_number, it) }, percent)
        .joinToString(" · ").ifEmpty { null }
}

@Composable
internal fun ReadingProgress(repository: InkRepository, item: LibraryItem) {
    val label = readingLabel(repository, item) ?: return
    Text(label, Modifier.testTag("progress-${item.path}"), style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.onSurfaceMuted)
}
