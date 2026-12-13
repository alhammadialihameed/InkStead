// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import org.inkstead.inkdesign.InkTextField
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
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.input.KeyboardType
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.document.DocFiles
import org.inkstead.app.document.HighlightColor
import org.inkstead.app.document.MarkKinds
import org.inkstead.app.document.ReaderPages
import androidx.compose.foundation.verticalScroll
import org.inkstead.app.library.LibraryPaths
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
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

/** Tabs of the PDF sidebar (DOC-04, flow 4 Nav A1 to A4). */
enum class PdfPanel { Contents, Pages, Bookmarks, Notes }

private fun PdfPanel.label(): Int = when (this) {
    PdfPanel.Contents -> R.string.doc_tab_contents
    PdfPanel.Pages -> R.string.doc_tab_pages
    PdfPanel.Bookmarks -> R.string.doc_tab_bookmarks
    PdfPanel.Notes -> R.string.doc_tab_notes
}

/** The sidebar: contents, page thumbnails, bookmarks, and the highlights and notes. */
@Composable
internal fun PdfSidebar(
    session: PdfSession,
    item: LibraryItem,
    tab: PdfPanel,
    onTab: (PdfPanel) -> Unit,
    onEditHighlight: (Highlight) -> Unit,
    onPageMenu: (page: Int, action: PageAction) -> Unit,
    modifier: Modifier = Modifier,
    /** The reader's toast, for what "Your outline" and inserted pages did. */
    onMessage: (String) -> Unit = {},
) {
    val ink = LocalInkColors.current
    val lumen = org.inkstead.app.ui.LocalAppSettings.current?.lumen?.pdf == true
    Surface(color = if (lumen) ink.surfaceGrouped else ink.surface, modifier = modifier.fillMaxHeight().testTag("pdfSidebar")) {
        Column {
            if (lumen) {
                PdfPanelTabs(tab, onTab)
            } else UnderlineTabs(
                tabs = PdfPanel.entries,
                selected = tab,
                label = { stringResource(it.label()) },
                onSelect = onTab,
                modifier = Modifier.padding(horizontal = Spacing.s3),
            )
            Box(Modifier.weight(1f)) {
                when (tab) {
                    PdfPanel.Contents -> Column {
                        GoToPageField(session)
                        // Nav A1: your own headings under the book's contents.
                        OutlineList(session) { PdfOwnOutline(session, onMessage) }
                    }
                    // Go to page sits on Contents only (`f4_pdf_pages`).
                    PdfPanel.Pages -> Column {
                        PageGrid(session, item, onPageMenu, onMessage)
                    }
                    PdfPanel.Bookmarks -> BookmarkList(session)
                    PdfPanel.Notes -> NotesList(session, item, onEditHighlight)
                }
            }
        }
    }
}

/** Bookmarks still has a dedicated list in More. The Pages filter opens the thumbnail view. */
@Composable
private fun PdfPanelTabs(selected: PdfPanel, onSelect: (PdfPanel) -> Unit) {
    val panels = PdfPanel.entries.filter { it != PdfPanel.Bookmarks || selected == it }
    UnderlineTabs(
        tabs = panels, selected = selected, label = { stringResource(it.label()) }, onSelect = onSelect,
        modifier = Modifier.background(LocalInkColors.current.surface),
    )
}

/** What the page menu of the page grid does (Nav A2). */
enum class PageAction { Bookmark, InsertAfter, CopyImage, Export }

/** The sidebar's tabs (Contents, Pages, Bookmarks, Notes) as M3 tabs (InkTabs); each keeps its tag `tab-<name>`. */
@Composable
internal fun <T> UnderlineTabs(tabs: List<T>, selected: T, label: @Composable (T) -> String, onSelect: (T) -> Unit, modifier: Modifier = Modifier) {
    val labels = tabs.map { label(it) }
    org.inkstead.inkdesign.InkTabs(
        tabs = labels,
        selected = tabs.indexOf(selected).coerceAtLeast(0),
        onSelect = { onSelect(tabs[it]) },
        modifier = modifier,
        tags = tabs.map { "tab-$it" },
    )
}

/** "Go to page" with "of 486" beside it (Nav A1, A2). */
@Composable
private fun GoToPageField(session: PdfSession) {
    val ink = LocalInkColors.current
    var text by remember { mutableStateOf("") }
    val target = text.trim().toIntOrNull()?.takeIf { it in 1..session.pageCount }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier.fillMaxWidth().padding(Spacing.s3),
    ) {
        InkTextField(
            text,
            { text = it.filter(Char::isDigit).take(6) },
            stringResource(R.string.doc_go_to_page),
            showLabel = false,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number, imeAction = ImeAction.Go),
            keyboardActions = KeyboardActions(onGo = {
                target?.let {
                    session.jumpTo(it - 1)
                    text = ""
                }
            }),
            modifier = Modifier.weight(1f).testTag("goToPageField"),
        )
        Text(
            stringResource(R.string.reader_of_pages, session.pageCount),
            style = MaterialTheme.typography.titleSmall,
            fontWeight = FontWeight.SemiBold,
            color = ink.onSurfaceMuted,
            modifier = Modifier.clip(RoundedCornerShape(12.dp)).background(ink.surfaceSunken).padding(horizontal = 14.dp, vertical = 14.dp),
        )
    }
}

@Composable
private fun OutlineList(session: PdfSession, footer: @Composable () -> Unit = {}) {
    val ink = LocalInkColors.current
    val entries = session.outline
    if (entries.isEmpty()) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
            // `f4_pdf_contents_none`: what to do, and where your own entries are kept.
            org.inkstead.inkdesign.InkEmptyState(
                title = stringResource(R.string.reader_contents_none_title),
                text = stringResource(
                    R.string.reader_contents_none_line,
                    org.inkstead.app.library.LibraryPaths.fileName(org.inkstead.app.document.DocFiles.annotationPath(session.doc.path)),
                ),
                modifier = Modifier.testTag("contentsEmpty"),
            )
            footer()
        }
        return
    }
    val page = session.currentPage
    // The current section: the last entry that starts on or before the page on screen.
    val current = entries.indexOfLast { it.page != null && it.page <= page }
    val currentChapter = entries.subList(0, (current + 1).coerceAtLeast(0)).indexOfLast { it.level == 0 }
    // Chapters fold; the one being read starts open (Nav A1).
    var open by rememberSaveable(currentChapter) { mutableStateOf(setOf(currentChapter)) }
    val visible = remember(entries, open) {
        var chapter = -1
        entries.indices.filter { i ->
            if (entries[i].level == 0) {
                chapter = i
                true
            } else {
                chapter in open
            }
        }
    }
    val hereLabel = stringResource(R.string.reader_here)
    LazyColumn(Modifier.fillMaxSize().testTag("outline")) {
        items(visible.size) { n ->
            val i = visible[n]
            val e = entries[i]
            val target = e.page?.takeIf { it in 0 until session.pageCount }
            val here = i == current
            val hasChildren = e.level == 0 && entries.getOrNull(i + 1)?.let { it.level > 0 } == true
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .padding(horizontal = Spacing.s2)
                    .clip(RoundedCornerShape(12.dp))
                    .background(if (here) ink.surfaceRaised else Color.Transparent)
                    .clickable(enabled = target != null) { target?.let(session::jumpTo) }
                    .padding(start = 4.dp + 22.dp * e.level.coerceAtMost(4), end = Spacing.s3),
            ) {
                if (e.level == 0) {
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .size(28.dp)
                            .clip(CircleShape)
                            .clickable(enabled = hasChildren) { open = if (i in open) open - i else open + i },
                    ) {
                        if (hasChildren) {
                            androidx.compose.material3.Icon(
                                painterResource(if (i in open) R.drawable.ic_chevron_down else R.drawable.ic_chevron_right),
                                contentDescription = stringResource(if (i in open) R.string.reader_fold else R.string.reader_unfold),
                                tint = ink.onSurfaceMuted,
                                modifier = Modifier.size(16.dp),
                            )
                        }
                    }
                }
                Text(
                    e.title,
                    style = if (e.level == 0) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyMedium,
                    // Broken entries are grayed out (DOC-04).
                    color = when {
                        target == null -> ink.onSurfaceMuted
                        here -> ink.accent
                        else -> ink.onSurface
                    },
                    fontWeight = if (here || e.level == 0) FontWeight.SemiBold else FontWeight.Normal,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f).padding(start = 4.dp),
                )
                if (here) {
                    Text(
                        hereLabel,
                        style = MaterialTheme.typography.labelMedium,
                        fontWeight = FontWeight.SemiBold,
                        color = ink.onAccent,
                        modifier = Modifier.padding(end = Spacing.s2).clip(RoundedCornerShape(6.dp)).background(ink.accent).padding(horizontal = 8.dp, vertical = 2.dp),
                    )
                }
                if (target != null) {
                    Text((target + 1).toString(), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                }
            }
        }
        item(key = "own") { footer() }
    }
}

internal fun annotatedIndices(indices: List<Int>, count: Int): Set<Int> =
    indices.filterTo(linkedSetOf()) { it in 0 until count }

private enum class PageFilter { All, Annotated, Bookmarked, Chapter }

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun PageGrid(session: PdfSession, item: LibraryItem, onPageMenu: (Int, PageAction) -> Unit, onMessage: (String) -> Unit) {
    val ink = LocalInkColors.current
    val lumen = org.inkstead.app.ui.LocalAppSettings.current?.lumen?.pdf == true
    var filter by rememberSaveable(session) { mutableStateOf(PageFilter.All) }
    val annotated = lumen && filter == PageFilter.Annotated
    var message: Int? = null
    val marked = if (annotated) {
        val locked = org.inkstead.app.encryption.AppLockController.of(LocalContext.current).locked
        if (locked) return
        // Each read owns its result state. A late callback cannot update a new filter or session.
        val result = remember(session, session.lookRevision, session.editorState.savedVersions) {
            mutableStateOf<Result<Set<Int>>?>(null)
        }
        LaunchedEffect(result) {
            session.run(
                { annotatedIndices(session.doc.annotatedPages(), session.pageCount) },
                failed = { result.value = Result.failure(it) },
                done = { result.value = Result.success(it) },
            )
        }
        val loaded = result.value
        message = when {
            loaded == null -> R.string.library_loading
            loaded.isFailure -> R.string.lumen_pdf_filter_error
            loaded.getOrThrow().isEmpty() -> R.string.lumen_pdf_filter_empty
            else -> null
        }
        loaded?.getOrNull()
    } else remember(session, session.highlights) { session.highlights.mapNotNull { it.page }.toSet() }
    val chapter = session.chapterOf(session.currentPage)
    val pages = remember(session, filter, marked, session.bookmarks, session.pageCount, chapter) {
        when (filter) {
            PageFilter.All -> (0 until session.pageCount).toList()
            PageFilter.Annotated -> if (lumen) marked.orEmpty().sorted() else (0 until session.pageCount).filter { it in marked.orEmpty() }
            PageFilter.Bookmarked -> session.bookmarks.mapNotNull { it.page }.distinct().sorted()
            PageFilter.Chapter -> session.chapterPages(session.currentPage).toList()
        }
    }
    var menuFor by remember { mutableStateOf<Int?>(null) }
    Column {
        if (lumen) {
            Row(
                Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 6.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                listOf(
                    PageFilter.All to R.string.reader_filter_all,
                    PageFilter.Annotated to R.string.reader_filter_annotated,
                    PageFilter.Bookmarked to R.string.reader_filter_bookmarked,
                ).forEach { (option, label) ->
                    org.inkstead.inkdesign.InkFilterChip(
                        stringResource(label), filter == option, { filter = option },
                        modifier = Modifier.testTag("pdf.filter.$option"),
                    )
                }
                if (chapter != null) org.inkstead.inkdesign.InkFilterChip(
                    chapter.title, filter == PageFilter.Chapter,
                    { filter = if (it) PageFilter.Chapter else PageFilter.All },
                )
            }
        } else Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s3).padding(bottom = Spacing.s2),
        ) {
            Row(Modifier.clip(RoundedCornerShape(12.dp)).background(ink.surfaceSunken).padding(3.dp)) {
                listOf(PageFilter.All to R.string.reader_filter_all, PageFilter.Annotated to R.string.reader_filter_annotated, PageFilter.Bookmarked to R.string.reader_filter_bookmarked)
                    .forEach { (f, label) -> FilterSegment(stringResource(label), filter == f, f) { filter = f } }
            }
            Spacer(Modifier.weight(1f))
            if (chapter != null) {
                Text(
                    chapter.title,
                    style = MaterialTheme.typography.labelLarge,
                    color = if (filter == PageFilter.Chapter) ink.accent else ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier
                        .widthIn(max = 120.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .clickable { filter = if (filter == PageFilter.Chapter) PageFilter.All else PageFilter.Chapter }
                        .semantics { role = Role.Button; selected = filter == PageFilter.Chapter }
                        .padding(horizontal = 6.dp, vertical = 8.dp),
                )
            }
        }
        message?.let {
            Text(stringResource(it), Modifier.padding(Spacing.s3).testTag("pdf.filterMessage"), color = ink.onSurfaceMuted)
        }
        val grid = rememberLazyGridState()
        if (lumen) {
            // Include inserted sheets when locating the current thumbnail in reading order.
            LaunchedEffect(session, filter, session.currentPage, session.insertedShown, pages) {
                val index = if (filter == PageFilter.All) {
                    session.pageEntries.indexOfFirst { entry ->
                        session.insertedShown?.let { entry.inserted == it } ?: (entry.pdfPage == session.currentPage)
                    }
                } else pages.indexOf(session.currentPage)
                val layout = grid.layoutInfo
                val visible = layout.visibleItemsInfo.any {
                    it.index == index && it.offset.y >= 0 && it.offset.y + it.size.height <= layout.viewportEndOffset
                }
                if (!visible) grid.scrollToItem(index.coerceAtLeast(0))
            }
        }
        LazyVerticalGrid(
            state = grid,
            columns = if (lumen) GridCells.Fixed(2) else GridCells.Adaptive(minSize = 84.dp),
            contentPadding = if (lumen) PaddingValues(horizontal = 30.dp, vertical = 6.dp) else PaddingValues(Spacing.s3),
            horizontalArrangement = Arrangement.spacedBy(if (lumen) 36.dp else Spacing.s3),
            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier.fillMaxSize().testTag("pageGrid"),
        ) {
            // All pages: in reading order, with the pages inserted after one (Nav A2).
            val entries = if (filter == PageFilter.All) session.pageEntries else pages.map { ReaderPages.Entry(it, null, null, 0) }
            items(entries.size, key = { entries[it].inserted ?: entries[it].pdfPage.toString() }) { n ->
                val entry = entries[n]
                if (entry.inserted != null) {
                    InsertedPageTile(session, entry, onMessage)
                    return@items
                }
                val page = entry.pdfPage ?: return@items
                Box {
                    PageTile(
                        session = session,
                        item = item,
                        page = page,
                        bookmarked = session.isBookmarked(page),
                        annotated = annotated,
                        modifier = Modifier.testTag("pdf.grid.$page").combinedClickable(
                            onClick = { session.jumpTo(page) },
                            onLongClick = { menuFor = page },
                            onLongClickLabel = stringResource(R.string.reader_page_menu),
                        ),
                    )
                    InkDropdownMenu(expanded = menuFor == page, onDismissRequest = { menuFor = null }) {
                        val bookmarked = session.isBookmarked(page)
                        DropdownMenuItem(
                            text = { Text(stringResource(if (bookmarked) R.string.reader_remove_bookmark else R.string.reader_bookmark_page)) },
                            leadingIcon = { androidx.compose.material3.Icon(painterResource(R.drawable.ic_bookmark), null) },
                            onClick = { menuFor = null; onPageMenu(page, PageAction.Bookmark) },
                        )
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.reader_insert_page_after)) },
                            leadingIcon = { androidx.compose.material3.Icon(painterResource(R.drawable.ic_plus), null) },
                            onClick = { menuFor = null; onPageMenu(page, PageAction.InsertAfter) },
                            modifier = Modifier.testTag("insertPageAfter"),
                        )
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.reader_copy_page_image)) },
                            leadingIcon = { androidx.compose.material3.Icon(painterResource(R.drawable.ic_copy), null) },
                            onClick = { menuFor = null; onPageMenu(page, PageAction.CopyImage) },
                        )
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.reader_export_page)) },
                            leadingIcon = { androidx.compose.material3.Icon(painterResource(R.drawable.ic_share), null) },
                            onClick = { menuFor = null; onPageMenu(page, PageAction.Export) },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun FilterSegment(label: String, on: Boolean, filter: PageFilter, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Text(
        label,
        style = MaterialTheme.typography.labelLarge,
        fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium,
        color = if (on) ink.accent else ink.onSurface,
        maxLines = 1,
        modifier = Modifier
            .testTag("pdf.filter.$filter")
            .clip(RoundedCornerShape(10.dp))
            .background(if (on) ink.surfaceRaised else Color.Transparent)
            .clickable(onClick = onClick)
            .semantics { role = Role.Tab; selected = on }
            .padding(horizontal = 10.dp, vertical = 8.dp),
    )
}

/**
 * A page as the strip and the grid show it: the thumbnail on white, ringed in the accent when it
 * is the page on screen, a ribbon when bookmarked, and its number under it.
 */
@Composable
internal fun PageTile(session: PdfSession, item: LibraryItem, page: Int, bookmarked: Boolean, modifier: Modifier = Modifier, annotated: Boolean = false) {
    val ink = LocalInkColors.current
    val on = page == session.currentPage && session.insertedShown == null
    val marked = annotated || session.highlights.any { it.page == page }
    val name = stringResource(R.string.doc_page_heading, page + 1)
    val state = listOfNotNull(
        stringResource(R.string.bookmarked).takeIf { bookmarked },
        stringResource(R.string.reader_filter_annotated).takeIf { marked },
    ).joinToString(", ")
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = modifier.semantics(mergeDescendants = true) {
            contentDescription = name
            if (state.isNotEmpty()) stateDescription = state
            selected = on
        },
    ) {
        val pageSize = session.notebook.sizeOrGuess(page)
        Box(
            Modifier
                .fillMaxWidth()
                .aspectRatio((pageSize.width / pageSize.height).coerceIn(0.3f, 3f))
                .clip(RoundedCornerShape(4.dp))
                .background(Color.White) // ink-content: page thumbnails on white paper, as the PDF draws them
                .border(BorderStroke(if (on) 2.5.dp else 1.dp, if (on) ink.accent else ink.outline), RoundedCornerShape(4.dp)),
        ) {
            PageThumb(session, item, page)
            if (bookmarked) {
                androidx.compose.foundation.Canvas(Modifier.align(Alignment.TopEnd).padding(end = 6.dp).size(width = 12.dp, height = 18.dp)) {
                    val p = androidx.compose.ui.graphics.Path().apply {
                        moveTo(0f, 0f); lineTo(size.width, 0f); lineTo(size.width, size.height)
                        lineTo(size.width / 2, size.height * 0.72f); lineTo(0f, size.height); close()
                    }
                    drawPath(p, ink.danger)
                }
            }
        }
        Text(
            (page + 1).toString(),
            style = MaterialTheme.typography.labelLarge,
            fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal,
            color = if (on) ink.accent else ink.onSurfaceMuted,
            modifier = Modifier.padding(top = 4.dp),
        )
    }
}

/**
 * The page strip on the leading side while the sidebar is closed (Read A1): 84-wide pages with
 * their number, the one on screen ringed in the accent and kept in view.
 */
@Composable
internal fun PageStrip(session: PdfSession, item: LibraryItem, modifier: Modifier = Modifier, onMessage: (String) -> Unit = {}) {
    val ink = LocalInkColors.current
    val at = session.pageEntries.indexOfFirst { e -> session.insertedShown?.let { e.inserted == it } ?: (e.pdfPage == session.currentPage) }.coerceAtLeast(0)
    val list = rememberLazyListState(initialFirstVisibleItemIndex = (at - 1).coerceAtLeast(0))
    LaunchedEffect(at) {
        val visible = list.layoutInfo.visibleItemsInfo
        if (visible.none { it.index == at && it.offset >= 0 && it.offset + it.size <= list.layoutInfo.viewportEndOffset }) {
            list.animateScrollToItem((at - 1).coerceAtLeast(0))
        }
    }
    val label = stringResource(R.string.doc_tab_pages)
    LazyColumn(
        state = list,
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
        contentPadding = PaddingValues(vertical = Spacing.s4),
        modifier = modifier
            .width(112.dp)
            .fillMaxHeight()
            .background(ink.surface)
            .semantics { contentDescription = label }
            .testTag("pageStrip"),
    ) {
        // In reading order, with the pages inserted after one ("112 +1"), and a plus at the end
        // that inserts one after the page on screen (Main).
        val entries = session.pageEntries
        items(entries.size, key = { entries[it].inserted ?: entries[it].pdfPage.toString() }) { n ->
            val entry = entries[n]
            val page = entry.pdfPage
            if (page == null) {
                InsertedPageTile(session, entry, onMessage, Modifier.width(76.dp))
            } else {
                PageTile(
                    session = session,
                    item = item,
                    page = page,
                    bookmarked = session.isBookmarked(page),
                    modifier = Modifier.width(76.dp).clickable { session.goToPage(page) },
                )
            }
        }
        item(key = "insert") { InsertPageButton(session, onMessage, Modifier.width(76.dp)) }
    }
}

@Composable
private fun BookmarkList(session: PdfSession) {
    val ink = LocalInkColors.current
    val marks = session.bookmarks.filter { it.page != null }.sortedBy { it.page }
    if (marks.isEmpty()) {
        PanelEmpty(stringResource(R.string.reader_no_bookmarks))
        return
    }
    LazyColumn(Modifier.fillMaxSize().testTag("bookmarkList")) {
        items(marks, key = { it.id }) { b ->
            val page = b.page!!
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 52.dp)
                    .clickable { session.jumpTo(page) }
                    .padding(horizontal = Spacing.s4),
            ) {
                androidx.compose.material3.Icon(painterResource(R.drawable.ic_bookmark_filled), contentDescription = null, tint = ink.danger, modifier = Modifier.size(18.dp))
                Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
                    Text(
                        session.sectionOf(page)?.title ?: b.title.ifEmpty { stringResource(R.string.doc_page_heading, page + 1) },
                        style = MaterialTheme.typography.bodyLarge,
                        color = if (page == session.currentPage) ink.accent else ink.onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                Text((page + 1).toString(), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            }
        }
    }
}

/**
 * The Notes tab (Nav A4): filter by highlight color, the highlights and notes by page as cards,
 * and at the foot the `.md` file they are kept in, with Open.
 */
@Composable
private fun NotesList(session: PdfSession, item: LibraryItem, onEdit: (Highlight) -> Unit) {
    val ink = LocalInkColors.current
    // P6 (Ali, 2026-11-26): Show All / Highlights / Notes, by kind as designed (Ink once the core lists ink regions).
    var show by rememberSaveable { mutableStateOf(0) }
    val all = session.highlights.filter { it.page != null }
    val byPage = remember(all, show) {
        all.filter {
            when (show) {
                1 -> it.note.isBlank()
                2 -> it.note.isNotBlank()
                else -> true
            }
        }
            .sortedWith(compareBy<Highlight>({ it.page }, { it.rects.minOfOrNull { r -> r.y } ?: 0f }))
            .groupBy { it.page!! }
    }
    Column(Modifier.fillMaxSize()) {
        val showLabel = stringResource(R.string.reader_notes_show)
        org.inkstead.inkdesign.InkSegmented(
            options = listOf(stringResource(R.string.reader_notes_all), stringResource(R.string.reader_notes_highlights), stringResource(R.string.reader_notes_notes)),
            selected = show,
            onSelect = { show = it },
            modifier = Modifier.fillMaxWidth().padding(Spacing.s3).semantics { contentDescription = showLabel }.testTag("notesShow"),
            tags = listOf("notesShow-all", "notesShow-highlights", "notesShow-notes"),
        )
        if (byPage.isEmpty()) {
            Box(Modifier.weight(1f)) {
                if (all.isEmpty()) {
                    // `f4_pdf_notes_empty`.
                    org.inkstead.inkdesign.InkEmptyState(
                        title = stringResource(R.string.reader_notes_none_title),
                        text = stringResource(R.string.reader_notes_none_line),
                        modifier = Modifier.testTag("notesEmpty"),
                    )
                } else {
                    PanelEmpty(stringResource(R.string.doc_no_annotations))
                }
            }
        } else {
            LazyColumn(Modifier.weight(1f).testTag("annotationList"), contentPadding = PaddingValues(horizontal = Spacing.s3)) {
                byPage.forEach { (page, list) ->
                    item(key = "p$page") {
                        Text(
                            stringResource(R.string.doc_page_heading, page + 1).uppercase(),
                            style = MaterialTheme.typography.labelLarge,
                            fontWeight = FontWeight.SemiBold,
                            color = ink.onSurfaceMuted,
                            modifier = Modifier.padding(start = 4.dp, top = Spacing.s3, bottom = Spacing.s2).semantics { heading() },
                        )
                    }
                    items(list, key = { it.id }) { h ->
                        Row(
                            modifier = Modifier
                                .padding(bottom = Spacing.s2)
                                .fillMaxWidth()
                                .height(IntrinsicSize.Min)
                                .clip(RoundedCornerShape(14.dp))
                                .background(ink.surfaceRaised)
                                .border(1.dp, ink.outline, RoundedCornerShape(14.dp))
                                .clickable { session.jumpTo(page); onEdit(h) }
                                .padding(Spacing.s3),
                        ) {
                            Box(Modifier.width(4.dp).fillMaxHeight().clip(RoundedCornerShape(2.dp)).background(Color(InkColor.toArgb(h.color))))
                            Column(Modifier.padding(start = Spacing.s3)) {
                                Text(
                                    h.quote,
                                    // Mark A1: an underline or strikethrough reads as one here too.
                                    style = MaterialTheme.typography.bodyMedium.copy(
                                        fontFamily = org.inkstead.app.design.ReadingFont,
                                        fontStyle = FontStyle.Italic,
                                        textDecoration = when (h.kind) {
                                            MarkKinds.UNDERLINE -> androidx.compose.ui.text.style.TextDecoration.Underline
                                            MarkKinds.STRIKETHROUGH -> androidx.compose.ui.text.style.TextDecoration.LineThrough
                                            else -> null
                                        },
                                    ),
                                    color = ink.onSurface,
                                    maxLines = 3,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                if (h.note.isNotBlank()) {
                                    Text(
                                        h.note,
                                        style = MaterialTheme.typography.bodyLarge.copy(fontFamily = org.inkstead.app.design.ReadingFont),
                                        color = ink.onSurface,
                                        maxLines = 3,
                                        overflow = TextOverflow.Ellipsis,
                                        modifier = Modifier.padding(top = 4.dp),
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        HorizontalDivider(color = ink.outline)
        // The file the notes live in, next to the PDF (DOC-07). The library keeps it out of the
        // note list and the editor cannot open it, so the card names it without an Open button.
        val count = all.size
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .padding(Spacing.s3)
                .fillMaxWidth()
                .clip(RoundedCornerShape(14.dp))
                .background(ink.surfaceRaised)
                .border(1.dp, ink.outline, RoundedCornerShape(14.dp))
                .padding(start = Spacing.s3, end = Spacing.s2, top = Spacing.s2, bottom = Spacing.s2)
                .testTag("notesFile"),
        ) {
            androidx.compose.material3.Icon(painterResource(R.drawable.ic_file), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
            Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
                Text(
                    LibraryPaths.fileName(DocFiles.annotationPath(item.path)),
                    style = MaterialTheme.typography.bodyMedium.copy(fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace),
                    color = ink.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    pluralStringResource(R.plurals.reader_notes_kept, count, count),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                )
            }
        }
    }
}

@Composable
internal fun PageThumb(session: PdfSession, item: LibraryItem, page: Int) {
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
