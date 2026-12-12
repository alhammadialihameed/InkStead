// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkShelfFling
import org.inkstead.app.design.onSwatch
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.PageThumbnail
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.looks.LooksPalette
import org.inkstead.app.looks.folderTint
import org.inkstead.app.ui.ItemCoverArt
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

@Composable
internal fun LumenFolderShelf(roots: List<LibraryItem>, onFolder: (String) -> Unit, onNew: () -> Unit) {
    val ink = LocalInkColors.current
    Column(Modifier.testTag("folderShelf")) {
        LumenSectionTitle(stringResource(R.string.folders)) {
            InkButton(stringResource(R.string.new_folder), onNew, style = InkButtonStyle.Quiet,
                modifier = Modifier.testTag("shelfNewFolder"))
        }
        val shelf = rememberLazyListState()
        LazyRow(state = shelf, flingBehavior = inkShelfFling(shelf), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            items(roots, key = { it.path }) { folder ->
                Column(Modifier.width(132.dp).clickable(role = Role.Button) { onFolder(folder.path) }
                    .testTag("shelfFolder-${folder.name}")) {
                    FolderCover(folder)
                    Text(folder.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold,
                        color = ink.onSurface, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    if (folder.childCount >= 0) Text(
                        pluralStringResource(R.plurals.item_count, folder.childCount, folder.childCount),
                        style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted,
                    )
                }
            }
        }
    }
}

/** The two paper sheets and tab use the board's 120 by 90 view box. Mirror only the drawing. */
@Composable
private fun FolderCover(folder: LibraryItem) {
    val ink = LocalInkColors.current
    val mono = LocalEink.current
    val body = if (mono) ink.surfaceRaised else folderTint(folder) ?: ink.accent
    val front = if (mono) body else lerp(body, ink.surfaceRaised, .08f)
    val label = if (mono) ink.onSurface else onSwatch(front)
    Box(Modifier.fillMaxWidth().height(104.dp)) {
        Canvas(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(99.dp)) {
            val factor = size.width / 120f
            scale(if (layoutDirection == LayoutDirection.Rtl) -factor else factor, factor,
                pivot = Offset.Zero) {
                if (layoutDirection == LayoutDirection.Rtl) drawContext.transform.translate(-120f, 0f)
                for ((angle, top) in listOf(-4f to 9f, 3f to 6f)) {
                    rotate(angle, Offset(60f, 35f)) {
                        drawRoundRect(ink.surfaceRaised, Offset(14f, top), Size(94f, 65f), CornerRadius(6f))
                        drawRoundRect(ink.outline, Offset(14f, top), Size(94f, 65f), CornerRadius(6f), style = Stroke(.5f))
                    }
                }
                val tab = Path().apply {
                    moveTo(4f, 14f)
                    quadraticTo(4f, 8f, 10f, 8f)
                    lineTo(40f, 8f)
                    lineTo(49f, 17f)
                    lineTo(110f, 17f)
                    quadraticTo(116f, 17f, 116f, 23f)
                    lineTo(116f, 80f)
                    quadraticTo(116f, 86f, 110f, 86f)
                    lineTo(10f, 86f)
                    quadraticTo(4f, 86f, 4f, 80f)
                    close()
                }
                drawPath(tab, body)
                drawRoundRect(front, Offset(4f, 24f), Size(112f, 62f), CornerRadius(6f))
                if (mono) {
                    drawPath(tab, ink.outlineStrong, style = Stroke(1.5f))
                    drawLine(ink.outlineStrong, Offset(5f, 24f), Offset(115f, 24f))
                }
            }
        }
        LooksPalette.symbolIcon(folder.symbol)?.let {
            Icon(painterResource(it), null, Modifier.align(Alignment.TopEnd).padding(top = 38.dp, end = 14.dp).size(20.dp), tint = label)
        }
        if (folder.childCount >= 0) Text(
            pluralStringResource(R.plurals.item_count, folder.childCount, folder.childCount),
            Modifier.align(Alignment.BottomStart).padding(horizontal = 13.dp, vertical = 13.dp),
            color = label, style = MaterialTheme.typography.labelSmall, maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
internal fun LumenCoverArt(item: LibraryItem, locked: Boolean) {
    val repository = LocalInkRepository.current
    if (repository != null && item.kind == ItemKind.Notebook && !locked && !item.encrypted &&
        !item.titleHidden && item.cover == null && item.notebookId != null) {
        val first = repository.overview(item.path, item.modifiedMs) {
            val book = openNotebook(item.notebookId)
            book.pages().firstOrNull()?.let { it to book }
        }?.getOrNull()
        if (first != null) {
            PageThumbnail(first.first, item.modifiedMs.hashCode(), first.second::pageSvg, Modifier.fillMaxSize())
            return
        }
    }
    // Keep custom covers and the native document thumbnails. Only small plain notes need a text preview.
    if (repository == null || locked || item.encrypted || item.titleHidden || item.kind != ItemKind.Note || item.size > 256 * 1024) {
        ItemCoverArt(item, locked, sampleLabel = false)
        return
    }
    val lines = repository.overview(item.path, item.modifiedMs) {
        openNote(item.path).text().take(640).trim()
    }?.getOrNull()
    if (lines.isNullOrBlank()) {
        ItemCoverArt(item, false, sampleLabel = false)
        return
    }
    val ink = LocalInkColors.current
    Column(Modifier.fillMaxSize().background(ink.surfaceRaised).padding(10.dp)) {
        Text(lines.substringBefore('\n').trimStart('#', ' '), style = MaterialTheme.typography.labelSmall,
            color = ink.onSurface, fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis)
        Text(lines.substringAfter('\n', "").trim(), style = MaterialTheme.typography.bodySmall.copy(fontSize = 9.sp, lineHeight = 13.sp),
            color = ink.onSurfaceMuted, overflow = TextOverflow.Ellipsis)
    }
}
