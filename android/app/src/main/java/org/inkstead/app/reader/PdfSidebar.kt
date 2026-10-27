// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.graphics.Bitmap
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.document.Highlight
import org.inkstead.app.ink.InkColor
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.Snippets

/** Tabs of the PDF sidebar (DOC-04). */
enum class PdfPanel { Contents, Pages, Annotations, Search }

private fun PdfPanel.label(): Int = when (this) {
    PdfPanel.Contents -> R.string.doc_tab_contents
    PdfPanel.Pages -> R.string.doc_tab_pages
    PdfPanel.Annotations -> R.string.doc_tab_annotations
    PdfPanel.Search -> R.string.search
}

/** The sidebar: outline, page thumbnails, highlights and notes, and search in the document. */
@Composable
internal fun PdfSidebar(
    session: PdfSession,
    item: LibraryItem,
    tab: PdfPanel,
    onTab: (PdfPanel) -> Unit,
    onEditHighlight: (Highlight) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    Surface(color = ink.surface, modifier = modifier.fillMaxHeight().testTag("pdfSidebar")) {
        Column {
            ReaderTabs(
                tabs = PdfPanel.entries,
                selected = tab,
                label = { stringResource(it.label()) },
                onSelect = onTab,
                modifier = Modifier.padding(Spacing.s3),
            )
            Box(Modifier.weight(1f)) {
                when (tab) {
                    PdfPanel.Contents -> OutlineList(session)
                    PdfPanel.Pages -> PageGrid(session, item)
                    PdfPanel.Annotations -> AnnotationList(session, onEditHighlight)
                    PdfPanel.Search -> SearchPanel(session)
                }
            }
        }
    }
}

@Composable
private fun OutlineList(session: PdfSession) {
    val ink = LocalInkColors.current
    val entries = session.outline
    if (entries.isEmpty()) {
        PanelEmpty(stringResource(R.string.doc_no_outline))
        return
    }
    val page = session.currentPage
    // The current section: the last entry that starts on or before the page on screen.
    val current = entries.indexOfLast { it.page != null && it.page <= page }
    LazyColumn(Modifier.fillMaxSize().testTag("outline")) {
        items(entries.size) { i ->
            val e = entries[i]
            val target = e.page?.takeIf { it in 0 until session.pageCount }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 44.dp)
                    .background(if (i == current) ink.accentContainer else Color.Transparent)
                    .clickable(enabled = target != null) { target?.let(session::goToPage) }
                    .padding(start = Spacing.s4 + 16.dp * e.level.coerceAtMost(6), end = Spacing.s4),
            ) {
                Text(
                    e.title,
                    style = if (e.level == 0) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyMedium,
                    // Broken entries are grayed out (DOC-04).
                    color = if (target == null) ink.onSurfaceMuted else ink.onSurface,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                if (target != null) {
                    Text((target + 1).toString(), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                }
            }
        }
    }
}

@Composable
private fun PageGrid(session: PdfSession, item: LibraryItem) {
    val ink = LocalInkColors.current
    val marked = remember(session.highlights) { session.highlights.mapNotNull { it.page }.toSet() }
    LazyVerticalGrid(
        columns = GridCells.Adaptive(minSize = 104.dp),
        contentPadding = PaddingValues(Spacing.s3),
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier.fillMaxSize().testTag("pageGrid"),
    ) {
        itemsIndexed((0 until session.pageCount).toList()) { _, page ->
            val on = page == session.currentPage
            Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.clickable { session.goToPage(page) }) {
                val size = session.notebook.sizeOrGuess(page)
                Box(
                    Modifier
                        .fillMaxWidth()
                        .aspectRatio((size.width / size.height).coerceIn(0.3f, 3f))
                        .clip(RoundedCornerShape(4.dp))
                        .background(Color.White)
                        .border(BorderStroke(if (on) 2.dp else 1.dp, if (on) ink.accent else ink.outline), RoundedCornerShape(4.dp)),
                ) {
                    PageThumb(session, item, page)
                }
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
                    Text((page + 1).toString(), style = MaterialTheme.typography.labelMedium, color = if (on) ink.accent else ink.onSurfaceMuted)
                    if (page in marked) {
                        // Pages with annotations have a dot (DOC-04).
                        Spacer(Modifier.width(4.dp))
                        Box(Modifier.size(6.dp).clip(CircleShape).background(ink.accent))
                    }
                }
            }
        }
    }
}

@Composable
private fun PageThumb(session: PdfSession, item: LibraryItem, page: Int) {
    val context = LocalContext.current
    val diskItem = item.takeIf { it.kind == ItemKind.File }
    var bitmap by remember(page) { mutableStateOf<Bitmap?>(diskItem?.let { DocThumbnails.cached(context, it, page) }) }
    LaunchedEffect(page) {
        if (bitmap != null) return@LaunchedEffect
        bitmap = withContext(DocThumbnails.dispatcher) {
            session.tiles.thumbnail(page, DocThumbnails.PANEL_PX)?.also { b -> diskItem?.let { DocThumbnails.store(context, it, page, b) } }
        }
    }
    bitmap?.let { Image(it.asImageBitmap(), contentDescription = null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize()) }
}

@Composable
private fun AnnotationList(session: PdfSession, onEdit: (Highlight) -> Unit) {
    val ink = LocalInkColors.current
    val byPage = remember(session.highlights) {
        session.highlights.filter { it.page != null }
            .sortedWith(compareBy<Highlight>({ it.page }, { it.rects.minOfOrNull { r -> r.y } ?: 0f }))
            .groupBy { it.page!! }
    }
    if (byPage.isEmpty()) {
        PanelEmpty(stringResource(R.string.doc_no_annotations))
        return
    }
    LazyColumn(Modifier.fillMaxSize().testTag("annotationList")) {
        byPage.forEach { (page, list) ->
            item(key = "p$page") {
                Text(
                    stringResource(R.string.doc_page_heading, page + 1),
                    style = MaterialTheme.typography.labelLarge,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s3, bottom = Spacing.s1),
                )
            }
            items(list, key = { it.id }) { h ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { session.goToPage(page); onEdit(h) }
                        .padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                ) {
                    Box(Modifier.width(4.dp).heightIn(min = 36.dp).background(Color(InkColor.toArgb(h.color))))
                    Column(Modifier.padding(start = Spacing.s3)) {
                        Text(h.quote, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, maxLines = 3, overflow = TextOverflow.Ellipsis)
                        if (h.note.isNotBlank()) {
                            Text(h.note, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
                HorizontalDivider(color = ink.outline, modifier = Modifier.padding(start = Spacing.s4))
            }
        }
    }
}

@Composable
private fun SearchPanel(session: PdfSession) {
    val ink = LocalInkColors.current
    var query by rememberSaveable { mutableStateOf("") }
    Column(Modifier.fillMaxSize()) {
        OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            singleLine = true,
            placeholder = { Text(stringResource(R.string.doc_search_hint)) },
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = { session.search(query) }),
            modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s3).testTag("docSearchField"),
        )
        val hits = session.hits
        // A long document is searched in stages: hits show as they come, with a spinner until
        // the search is done (DOC-04).
        if (session.searching) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s2).testTag("docSearchProgress"),
            ) {
                CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp)
                Spacer(Modifier.width(Spacing.s2))
                Text(
                    stringResource(R.string.doc_searching),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                )
            }
        }
        when {
            session.searching && hits.isEmpty() -> Unit
            hits.isEmpty() && query.isNotBlank() -> PanelEmpty(stringResource(R.string.doc_no_matches))
            else -> LazyColumn(Modifier.fillMaxSize().testTag("docSearchResults")) {
                items(hits.size) { i ->
                    val hit = hits[i]
                    Column(
                        Modifier
                            .fillMaxWidth()
                            .background(if (hit == session.activeHit) ink.accentContainer else Color.Transparent)
                            .clickable { session.showHit(hit) }
                            .padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                    ) {
                        hit.page?.let { Text(pageLabel(it), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted) }
                        Text(snippetText(hit.snippet), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, maxLines = 3)
                    }
                }
            }
        }
    }
}

internal fun snippetText(snippet: String): AnnotatedString = buildAnnotatedString {
    for (part in Snippets.parts(snippet)) {
        if (part.match) {
            pushStyle(SpanStyle(fontWeight = FontWeight.Bold))
            append(part.text)
            pop()
        } else {
            append(part.text)
        }
    }
}

@Composable
private fun PanelEmpty(text: String) {
    Box(Modifier.fillMaxSize().padding(Spacing.s6), contentAlignment = Alignment.Center) {
        Text(text, style = MaterialTheme.typography.bodyMedium, color = LocalInkColors.current.onSurfaceMuted)
    }
}
