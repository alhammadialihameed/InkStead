// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.inkdesign.ToastTokens
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.ViewTransform
import org.inkstead.app.study.studying
import org.inkstead.inkdesign.InkIconButton

/** Notebook info (flow 2, Writing): what the app knows about the notebook, beside the page. */
@Composable
fun NotebookInfoPanel(
    facts: NotebookFacts,
    paper: String,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    /** False inside the Lumen inspector (LumenArea.Notebook), which has its own title and Close. */
    withHeader: Boolean = true,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val title = stringResource(R.string.notebook_info)
    Surface(color = ink.surface, modifier = modifier.fillMaxHeight().testTag("notebookInfoPanel")) {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 18.dp, vertical = 14.dp),
        ) {
            if (withHeader) Row(verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = MaterialTheme.typography.titleMedium, color = ink.onSurface, modifier = Modifier.weight(1f).semantics { heading() })
                InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onClose, modifier = Modifier.testTag("notebookInfoClose"), tint = ink.onSurface)
            }
            InfoSection(R.string.info_properties) {
                InfoRow(R.string.info_folder, facts.folder ?: stringResource(R.string.all_notes))
                facts.createdMs?.takeIf { it > 0 }?.let { InfoRow(R.string.info_created, org.inkstead.app.ui.formatDate(context, it)) }
                InfoRow(R.string.info_paper, paper)
            }
            InfoSection(R.string.nb_info_details) {
                InfoRow(R.string.info_pages, facts.pages.toString())
                InfoRow(R.string.info_bookmarks, facts.bookmarks.toString())
                facts.recordings?.let { InfoRow(R.string.info_recordings, it.toString()) }
                facts.cards?.let { InfoRow(R.string.info_cards, it.toString()) }
                facts.sizeBytes?.let { InfoRow(R.string.info_size, org.inkstead.app.ui.formatSize(context, it)) }
                facts.modifiedMs?.let { InfoRow(R.string.info_modified, org.inkstead.app.ui.formatDate(context, it)) }
            }
            Text(facts.path, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.padding(top = Spacing.s2))
        }
    }
}

@Composable
private fun InfoSection(label: Int, rows: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    Text(
        stringResource(label),
        style = MaterialTheme.typography.labelLarge,
        color = ink.onSurfaceMuted,
        modifier = Modifier.padding(top = Spacing.s3).semantics { heading() },
    )
    Surface(color = ink.surfaceRaised, shape = RoundedCornerShape(14.dp)) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 4.dp)) { rows() }
    }
}

@Composable
private fun InfoRow(label: Int, value: String) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().heightIn(min = 40.dp).semantics(mergeDescendants = true) {},
    ) {
        Text(stringResource(label), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.weight(1f))
        Text(value, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.padding(start = Spacing.s3))
    }
}

/**
 * The first-use hint (flow 2, Writing): the prototype's dark status pill with its dot, above the pen
 * tray. It goes after a few seconds, or as soon as the page is written on.
 */
@Composable
fun WriteHintPill(onDone: () -> Unit, modifier: Modifier = Modifier) {
    LaunchedEffect(Unit) {
        delay(4200)
        onDone()
    }
    // A toast (toast.json): the inverted surface, its words and mark in the surface color.
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        modifier = modifier
            .clip(RoundedCornerShape(14.dp))
            .background(ToastTokens.container(ink))
            .clickable(onClick = onDone)
            .semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }
            .padding(start = 12.dp, end = 16.dp, top = 9.dp, bottom = 9.dp)
            .testTag("writeHint"),
    ) {
        Box(Modifier.size(6.dp).clip(CircleShape).background(ToastTokens.action(ink)))
        Text(stringResource(R.string.tip_write_hint), style = MaterialTheme.typography.bodyMedium, color = ToastTokens.text(ink))
    }
}

/**
 * The lasso's count (flow 2, Lasso A3): a dark tag over the selection's top edge, above its rotate
 * handle; under the selection when the top is too close to the page's top.
 */
@Composable
fun SelectionCountTag(strokes: Int, objects: Int, lockedSkipped: Int, bounds: InkRect, transform: ViewTransform) {
    val ink = LocalInkColors.current
    val density = LocalDensity.current
    var w by remember { mutableStateOf(0) }
    var h by remember { mutableStateOf(0) }
    val gap = with(density) { 34.dp.toPx() }
    // On screen, through a turned page's turn (PAG-28).
    val shown = transform.toScreenRect(bounds)
    val cx = shown.x + shown.width / 2
    val top = shown.y
    val bottom = shown.bottom
    val y = if (top - gap - h > 0) top - gap - h else bottom + gap / 2
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .offset { IntOffset((cx - w / 2f).toInt().coerceAtLeast(0), y.toInt()) }
            .onSizeChanged { w = it.width; h = it.height }
            .clip(RoundedCornerShape(8.dp))
            .background(ink.onSurface)
            .padding(horizontal = 10.dp, vertical = 5.dp)
            .testTag("selectionCount"),
    ) {
        Text(
            if (objects == 0) {
                androidx.compose.ui.res.pluralStringResource(R.plurals.selection_strokes, strokes, strokes)
            } else {
                stringResource(R.string.selection_count, strokes + objects)
            },
            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
            color = ink.surface,
        )
        if (lockedSkipped > 0) {
            Text(stringResource(R.string.cv_locked_skipped, lockedSkipped), style = MaterialTheme.typography.labelSmall, color = ink.surface)
        }
    }
}

/** Loads what Notebook info shows: the file from the library, the pages, recordings and cards. */
@Composable
fun NotebookInfo(
    controller: EditorController,
    state: org.inkstead.app.ink.EditorState,
    recordings: Int?,
    hasCards: Boolean,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    /** False inside the Lumen inspector, which has its own title and Close. */
    withHeader: Boolean = true,
) {
    val repository = LocalInkRepository.current
    val path = controller.notebookPath
    var item by remember(path) { mutableStateOf<org.inkstead.app.library.LibraryItem?>(null) }
    var cards by remember(path) { mutableStateOf<Int?>(null) }
    LaunchedEffect(path, state.pages.size) {
        val parent = path.substringBeforeLast('/', missingDelimiterValue = "")
        // The index may still be attaching right after the notebook opens: a few tries.
        val id = controller.notebookId
        for (attempt in 0 until 3) {
            item = runCatching {
                repository?.io {
                    listFolder(parent, org.inkstead.app.library.SortOrder.Default)
                        .firstOrNull { it.path == path || (it.notebookId != null && it.notebookId == id) }
                }
            }.getOrNull()
            if (item != null) break
            delay(300L * (attempt + 1))
        }
        if (hasCards && repository != null) {
            val notebook = controller.notebookId
            val pages = state.pages.map { it.id }
            cards = runCatching {
                repository.studying { pages.sumOf { pageCardMarks(notebook, it).size } }
            }.getOrNull()
        }
    }
    val page = state.currentPage
    val (size, _) = PaperSize.of(page.width, page.height)
    val paperName = templateName(page.template)
    val paper = if (size != null) {
        stringResource(R.string.paper_with_size, paperName, size.label)
    } else {
        paperName
    }
    val facts = NotebookFacts(
        folder = EditorContextLine.folderName(path),
        createdMs = item?.createdMs,
        modifiedMs = NotebookFacts.modified(item?.modifiedMs, state.pages),
        pages = state.pages.size,
        bookmarks = state.pages.count { it.bookmarked },
        sizeBytes = item?.size?.takeIf { it > 0 },
        recordings = recordings,
        cards = cards,
        path = path,
    )
    NotebookInfoPanel(facts, paper, onClose, modifier, withHeader)
}
