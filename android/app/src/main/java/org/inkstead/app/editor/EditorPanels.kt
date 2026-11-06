// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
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
import org.inkstead.app.search.SourceHit
import org.inkstead.app.search.SourceResults
import org.inkstead.app.study.studying

/** Notebook info (flow 2, Writing): what the app knows about the notebook, beside the page. */
@Composable
fun NotebookInfoPanel(facts: NotebookFacts, paper: String, onClose: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val title = stringResource(R.string.notebook_info)
    Surface(color = ink.surface, modifier = modifier.fillMaxHeight().testTag("notebookInfoPanel")) {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 18.dp, vertical = 14.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = MaterialTheme.typography.titleMedium, color = ink.onSurface, modifier = Modifier.weight(1f).semantics { heading() })
                IconButton(onClick = onClose, modifier = Modifier.testTag("notebookInfoClose")) {
                    Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.close), tint = ink.onSurface)
                }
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
 * Find in notebook (flow 2, Writing More): the flow 5 search of typed text and recognized
 * handwriting, in this notebook only. A hit opens its page and marks the words found there.
 */
@Composable
fun FindInNotebookPanel(controller: EditorController, onClose: () -> Unit, onOpened: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val repository = LocalInkRepository.current
    var query by remember { mutableStateOf("") }
    var results by remember { mutableStateOf<SourceResults?>(null) }
    val focus = remember { FocusRequester() }
    LaunchedEffect(query) {
        if (query.isBlank()) {
            results = null
            return@LaunchedEffect
        }
        delay(120)
        results = runCatching {
            repository?.io {
                org.inkstead.app.math.SearchMathBridge.search?.search(this)?.searchIn(controller.notebookPath, query, 100)
            }
        }.getOrNull() ?: SourceResults.Empty
    }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
    Surface(color = ink.surface, modifier = modifier.fillMaxHeight().testTag("findInNotebookPanel")) {
        Column(Modifier.padding(horizontal = 14.dp, vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    stringResource(R.string.find_in_notebook),
                    style = MaterialTheme.typography.titleMedium,
                    color = ink.onSurface,
                    modifier = Modifier.weight(1f).semantics { heading() },
                )
                IconButton(onClick = onClose) {
                    Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.close), tint = ink.onSurface)
                }
            }
            OutlinedTextField(
                value = query,
                onValueChange = { query = it },
                singleLine = true,
                placeholder = { Text(stringResource(R.string.find_placeholder)) },
                leadingIcon = { Icon(painterResource(R.drawable.ic_search), contentDescription = null) },
                modifier = Modifier.fillMaxWidth().focusRequester(focus).testTag("findField"),
            )
            val hits = results?.hits?.filter { it.pageId != null || it.page != null }
            when {
                results == null -> Unit
                hits.isNullOrEmpty() -> Text(
                    stringResource(R.string.find_none),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(Spacing.s2).semantics { liveRegion = LiveRegionMode.Polite },
                )
                else -> LazyColumn {
                    items(hits) { hit -> FindRow(hit, controller, onOpened) }
                }
            }
        }
    }
}

@Composable
private fun FindRow(hit: SourceHit, controller: EditorController, onOpened: () -> Unit) {
    val ink = LocalInkColors.current
    val index = hit.pageId?.let { id -> controller.state.pages.indexOfFirst { it.id == id } }?.takeIf { it >= 0 } ?: hit.page
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .clickable {
                val id = hit.pageId ?: index?.let { controller.state.pages.getOrNull(it)?.id }
                if (id != null) {
                    if (hit.boxes.isNotEmpty()) org.inkstead.app.search.SearchMarks.set(id, hit.boxes)
                    controller.goToPageId(id)
                    onOpened()
                }
            }
            .padding(horizontal = Spacing.s2, vertical = Spacing.s2),
    ) {
        index?.let {
            Text(stringResource(R.string.page_number, it + 1), style = MaterialTheme.typography.labelMedium, color = ink.accent)
        }
        Text(org.inkstead.app.ui.snippetText(hit.snippet), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, maxLines = 3)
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
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        modifier = modifier
            .clip(RoundedCornerShape(14.dp))
            .background(Color(0xFF152022))
            .clickable(onClick = onDone)
            .semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }
            .padding(start = 12.dp, end = 16.dp, top = 9.dp, bottom = 9.dp)
            .testTag("writeHint"),
    ) {
        Box(Modifier.size(6.dp).clip(CircleShape).background(Color(0xFF7FD0DC)))
        Text(stringResource(R.string.tip_write_hint), style = MaterialTheme.typography.bodyMedium, color = Color(0xFFF6F8F8))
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
    val cx = transform.toScreenX(bounds.x + bounds.width / 2)
    val top = transform.toScreenY(bounds.y)
    val bottom = transform.toScreenY(bounds.y + bounds.height)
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
    NotebookInfoPanel(facts, paper, onClose, modifier)
}
