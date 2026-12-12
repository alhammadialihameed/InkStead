// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import org.inkstead.app.ai.AiSheetsHost
import org.inkstead.app.ai.rememberAiSheets
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.inkdesign.InkButton
import org.readium.r2.shared.publication.services.isRestricted
import org.readium.r2.shared.publication.services.isProtected
import android.content.Intent
import android.net.Uri
import android.view.View
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.border
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import org.inkstead.app.document.DocBookmark
import org.inkstead.inkdesign.InkSearchField
import org.readium.r2.navigator.preferences.ColumnCount
import org.readium.r2.navigator.preferences.TextAlign
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.fragment.app.FragmentActivity
import androidx.fragment.app.FragmentContainerView
import androidx.fragment.app.commitNow
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.lumen.epub.LumenBookCover
import org.inkstead.app.lumen.epub.LumenBookProgress
import org.inkstead.app.lumen.epub.LumenBookTitle
import org.inkstead.app.lumen.epub.LumenBookTools
import org.readium.r2.shared.publication.ReadingProgression
import org.inkstead.app.core.DocumentBridge
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.document.DarkPages
import org.inkstead.app.document.DocHit
import org.inkstead.app.document.DocumentHandle
import org.inkstead.app.document.EpubBidi
import org.inkstead.app.document.EpubCfi
import org.inkstead.app.document.EpubLocation
import org.inkstead.app.document.EpubPage
import org.inkstead.app.document.EpubProgress
import org.inkstead.app.document.Highlight
import org.inkstead.app.document.HighlightColor
import org.inkstead.app.document.HighlightEdits
import org.inkstead.app.document.ReaderFont
import org.inkstead.app.document.ReaderSettings
import org.inkstead.app.document.ReaderTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkColor
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.WidthClass
import org.json.JSONObject
import org.readium.r2.navigator.Decoration
import org.readium.r2.navigator.epub.EpubNavigatorFactory
import org.readium.r2.navigator.epub.EpubNavigatorFragment
import org.readium.r2.navigator.epub.EpubPreferences
import org.readium.r2.navigator.html.HtmlDecorationTemplates
import org.readium.r2.navigator.preferences.Color as ReadiumColor
import org.readium.r2.navigator.preferences.FontFamily
import org.readium.r2.navigator.preferences.Theme
import org.readium.r2.shared.publication.Link
import org.readium.r2.shared.publication.Locator
import org.readium.r2.shared.publication.Publication
import org.readium.r2.shared.publication.services.locateProgression
import org.readium.r2.shared.publication.services.positions
import org.readium.r2.shared.publication.services.positionsByReadingOrder
import org.readium.r2.shared.publication.services.coverFitting
import org.readium.r2.shared.util.AbsoluteUrl
import org.readium.r2.shared.util.Url
import org.readium.r2.shared.util.asset.AssetRetriever
import org.readium.r2.shared.util.http.DefaultHttpClient
import org.readium.r2.streamer.PublicationOpener
import org.readium.r2.streamer.parser.DefaultPublicationParser
import java.io.File

/**
 * The EPUB reader (DOC-08, DOC-09) on the Readium Kotlin navigator. Readium reads the file in
 * the library; the reading position and the highlights go to the core, so they land in
 * `Book.epub.md` and reach the other devices. Typography stays on this device (Q-DOC-8).
 */
@Composable
fun EpubReaderScreen(repository: InkRepository, item: LibraryItem, onBack: () -> Unit) {
    val context = LocalContext.current
    var opened by remember(item.path) { mutableStateOf<OpenedBook?>(null) }
    val lumen = LocalAppSettings.current?.lumen?.epub == true
    var failure by remember(item.path) { mutableStateOf<Int?>(null) }
    var attempt by remember(item.path) { mutableStateOf(0) }
    LaunchedEffect(item.path, attempt) {
        failure = null
        val file = repository.fileOf(item.path)
        if (file == null || !file.isFile) {
            failure = R.string.book_missing
            return@LaunchedEffect
        }
        runCatching { openBook(context, repository, item, file, lumen) }
            .onSuccess { opened = it }
            .onFailure { failure = (it as? BookOpenFailure)?.reason ?: R.string.doc_open_failed }
    }
    DisposableEffect(item.path) {
        onDispose {
            opened?.let { book ->
                runCatching { book.doc.close() }
                book.publication.close()
            }
            repository.changed()
        }
    }
    val book = opened
    when {
        book != null -> EpubReader(repository, book, onBack)
        failure != null && lumen -> InkAlertDialog(
            onDismissRequest = onBack,
            title = { Text(stringResource(R.string.reader_cant_open_title, item.name)) },
            text = { Text(stringResource(failure ?: R.string.doc_open_failed), Modifier.testTag("readerOpenFailed")) },
            confirmButton = { InkButton(stringResource(R.string.book_another), onBack, Modifier.testTag("readerClose")) },
            dismissButton = { InkButton(stringResource(R.string.reader_try_again), { attempt++ }, Modifier.testTag("readerRetry")) },
        )
        failure != null -> ReaderOpenFailed(item.path, onBack) { attempt++ }
        else -> ReaderOpening(item.path, onBack)
    }
}

internal class OpenedBook(
    val item: LibraryItem,
    val publication: Publication,
    val doc: DocumentHandle,
    val start: Locator?,
    val totalPositions: Int,
    /** Positions of each reading order item, by its href without a fragment: for minutes left. */
    val chapterPositions: Map<String, Int> = emptyMap(),
    val cover: android.graphics.Bitmap? = null,
) {
    val rtl: Boolean get() = publication.metadata.readingProgression == ReadingProgression.RTL
    val author: String? get() = publication.metadata.authors.firstOrNull()?.name

    /** The first position of each reading order item, by href. */
    val chapterStarts: Map<String, Int> by lazy {
        var at = 1
        publication.readingOrder.associate { link ->
            val key = hrefKey(link.href.toString())
            val start = at
            at += chapterPositions[key] ?: 0
            key to start
        }
    }
}

/** An href without its fragment, to match TOC entries with reading order items. */
internal fun hrefKey(href: String): String = href.substringBefore('#')

private class BookOpenFailure(val reason: Int) : Exception()

internal fun restrictedBookMessage(protected: Boolean) =
    if (protected) R.string.book_protected else R.string.doc_open_failed

private suspend fun openBook(context: Context, repository: InkRepository, item: LibraryItem, file: File, lumen: Boolean): OpenedBook = withContext(Dispatchers.IO) {
    val http = DefaultHttpClient()
    val assets = AssetRetriever(context.contentResolver, http)
    val parser = DefaultPublicationParser(context, http, assets, pdfFactory = null)
    val retrieved = assets.retrieve(file)
    val asset = retrieved.getOrNull() ?: throw BookOpenFailure(
        if (retrieved.failureOrNull() is AssetRetriever.RetrieveError.FormatNotSupported) R.string.book_format
        else R.string.book_read_failed,
    )
    val result = PublicationOpener(parser).open(asset, allowUserInteraction = false)
    val publication = result.getOrNull() ?: run {
        asset.close()
        throw BookOpenFailure(if (result.failureOrNull() is PublicationOpener.OpenError.FormatNotSupported)
            R.string.book_format else R.string.book_read_failed)
    }
    if (lumen && publication.isRestricted) {
        val message = restrictedBookMessage(publication.isProtected)
        publication.close()
        throw BookOpenFailure(message)
    }
    val doc = try {
        DocumentBridge.documents.openDocument(repository.library, item.path)
    } catch (error: Exception) {
        publication.close()
        throw error
    }
    val position = runCatching { doc.epubPosition() }.getOrNull()
    val start = position?.let { locatorOf(publication, it) }
    val byChapter = runCatching { publication.positionsByReadingOrder() }.getOrDefault(emptyList())
    val total = byChapter.sumOf { it.size }.takeIf { it > 0 } ?: runCatching { publication.positions().size }.getOrDefault(0)
    val chapters = publication.readingOrder.mapIndexed { i, link -> hrefKey(link.href.toString()) to (byChapter.getOrNull(i)?.size ?: 0) }.toMap()
    val cover = runCatching { publication.coverFitting(android.util.Size(152, 216)) }.getOrNull()
    OpenedBook(item, publication, doc, start, total, chapters, cover)
}

/**
 * Where a saved position points. The `cfi` field holds a Readium Locator as JSON, the format
 * every platform writes; older or foreign values fall back to the progression, then the chapter.
 */
private suspend fun locatorOf(publication: Publication, location: EpubLocation): Locator? {
    locatorFromJson(location.cfi)?.let { return it }
    publication.locateProgression(location.progression.toDouble())?.let { return it }
    val link = linkOf(publication, location.href, location.cfi) ?: return null
    return publication.locatorFromLink(link)
}

private fun locatorFromJson(value: String?): Locator? =
    value?.takeIf { it.trimStart().startsWith("{") }?.let { runCatching { Locator.fromJSON(JSONObject(it)) }.getOrNull() }

private fun linkOf(publication: Publication, href: String?, cfi: String?): Link? {
    href?.let { h -> Url(h)?.let { publication.linkWithHref(it) }?.let { return it } }
    val index = EpubCfi.spineIndex(cfi) ?: return null
    return publication.readingOrder.getOrNull(index)
}

/** A highlight as Readium finds it: its stored Locator, else the chapter and the quote inside it. */
private fun locatorOf(publication: Publication, h: Highlight): Locator? {
    locatorFromJson(h.cfi)?.let { return it }
    val link = linkOf(publication, null, h.cfi) ?: return null
    val base = publication.locatorFromLink(link) ?: return null
    return base.copy(text = Locator.Text(highlight = h.quote))
}

/** The shared position: `cfi` carries `Locator.toJSON()`, as on iOS. */
private fun epubLocationOf(locator: Locator): EpubLocation {
    return EpubLocation(
        href = locator.href.toString(),
        cfi = locator.toJSON().toString(),
        progression = (locator.locations.totalProgression ?: 0.0).toFloat(),
    )
}

private enum class EpubPanel { Contents, Highlights, Bookmarks }

@Composable
private fun EpubReader(repository: InkRepository, book: OpenedBook, onBack: () -> Unit) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val activity = context as? FragmentActivity
    val lumen = LocalAppSettings.current?.lumen?.epub == true
    val dark = ink.surface.luminance() < 0.5f
    val darkPages = LocalAppSettings.current?.darkPages ?: DarkPages.Paper
    val prefs = remember { context.getSharedPreferences("inkstead-reader", Context.MODE_PRIVATE) }
    val docSettings = org.inkstead.app.ui.LocalAppSettings.current?.documents
    var settings by remember(book.item.path) {
        val stored = prefs.getString(book.item.path, null)
        mutableStateOf(
            if (stored != null) ReaderSettings.decode(stored)
            else ReaderSettings.forNewBook(docSettings?.bookText ?: DocumentSettings.DEFAULT_BOOK_TEXT),
        )
    }
    // The page follows the app theme and "Pages in dark theme" live, unless a theme was picked.
    val page = EpubPage.resolve(settings.theme, dark, darkPages)
    val tinted = page == EpubPage.Tinted
    var panel by rememberSaveable { mutableStateOf<EpubPanel?>(null) }
    var inkMarginOpen by rememberSaveable(book.item.path) { mutableStateOf(false) }
    val inkMargin = remember(book.item.path, repository.library) {
        EpubInkMarginController(repository.library, book.item.path, PrefsEpubMarginPageStore(context))
    }
    var showType by remember { mutableStateOf(false) }
    var overflow by remember { mutableStateOf(false) }
    var navigator by remember { mutableStateOf<EpubNavigatorFragment?>(null) }
    var locator by remember { mutableStateOf(book.start) }
    var highlights by remember { mutableStateOf<List<Highlight>>(emptyList()) }
    var bookmarks by remember { mutableStateOf<List<DocBookmark>>(emptyList()) }
    // Nav A1: "Your outline", by chapter href.
    var ownOutline by remember { mutableStateOf<List<org.inkstead.app.document.OwnOutlineEntry>>(emptyList()) }
    var editing by remember { mutableStateOf<Highlight?>(null) }
    var lookUpWords by remember { mutableStateOf<String?>(null) }
    var webAsk by remember { mutableStateOf<String?>(null) }
    var hits by remember { mutableStateOf<List<DocHit>>(emptyList()) }
    var footnote by remember { mutableStateOf<Footnote?>(null) }
    var searchFirst by remember { mutableStateOf(false) }
    // ePub A2: a tap in the middle of the page hides the bars and leaves a running head.
    var chromeHidden by rememberSaveable { mutableStateOf(false) }
    var controlsHint by remember { mutableStateOf(false) }
    LaunchedEffect(controlsHint) {
        if (controlsHint) {
            kotlinx.coroutines.delay(3_000)
            controlsHint = false
        }
    }
    val containerId = remember { View.generateViewId() }

    LaunchedEffect(book) {
        highlights = withContext(Dispatchers.IO) { runCatching { book.doc.highlights() }.getOrDefault(emptyList()) }
        bookmarks = withContext(Dispatchers.IO) { runCatching { book.doc.bookmarks() }.getOrDefault(emptyList()) }
        ownOutline = withContext(Dispatchers.IO) { runCatching { book.doc.ownOutline() }.getOrDefault(emptyList()) }
    }

    // Save the place when the app goes to the background.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, book) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE) scope.launch(Dispatchers.IO) {
                runCatching { book.doc.save() }
                inkMargin.saveNow()
            }
        }
        lifecycle.addObserver(observer)
        onDispose {
            lifecycle.removeObserver(observer)
            inkMargin.saveNow()
        }
    }

    BackHandler {
        when {
            footnote != null -> footnote = null
            chromeHidden -> chromeHidden = false
            showType -> showType = false
            panel != null -> panel = null
            else -> onBack()
        }
    }

    // The navigator follows the typography settings.
    LaunchedEffect(navigator, settings, page) {
        navigator?.submitPreferences(settings.toReadium(page))
    }
    // Stored only when the reader changes something, so an untouched book keeps following the app.
    var touched by remember(book.item.path) { mutableStateOf(false) }
    LaunchedEffect(settings, touched) {
        if (touched) prefs.edit().putString(book.item.path, settings.encode()).apply()
    }
    // Highlights are Readium decorations, found again through their quote (DOC-09).
    LaunchedEffect(navigator, highlights) {
        val nav = navigator ?: return@LaunchedEffect
        val decorations = highlights.filter { it.cfi != null }.mapNotNull { h ->
            locatorOf(book.publication, h)?.let { loc ->
                Decoration(id = h.id, locator = loc, style = Decoration.Style.Highlight(tint = InkColor.toArgb(h.color)))
            }
        }
        nav.applyDecorations(decorations, "highlights")
    }
    // The reading position goes to the core, so the other devices open at the same place.
    LaunchedEffect(navigator) {
        val nav = navigator ?: return@LaunchedEffect
        nav.currentLocator.collectLatest { loc ->
            locator = loc
            val location = epubLocationOf(loc)
            withContext(Dispatchers.IO) { runCatching { book.doc.setEpubPosition(location) } }
        }
    }

    val sheets = if (lumen) rememberAiSheets(repository.library) else null
    var listening by remember(book) { mutableStateOf(false) }
    suspend fun highlightSelection(color: HighlightColor, note: Boolean = false) {
        val nav = navigator ?: return
        val selection = nav.currentSelection() ?: return
        val loc = selection.locator
        val location = epubLocationOf(loc)
        val quote = loc.text.highlight.orEmpty()
        val h = withContext(Dispatchers.IO) {
            runCatching { book.doc.addHighlight(null, emptyList(), location.cfi, quote, color.hex, "").also { book.doc.save() } }.getOrNull()
        }
        nav.clearSelection()
        if (h != null) {
            highlights = highlights + h
            if (note) editing = h
        } else if (lumen) android.widget.Toast.makeText(context, R.string.toast_action_failed, android.widget.Toast.LENGTH_SHORT).show()
    }

    val selection = if (sheets == null || book.publication.isProtected) null else BookSelection({ sheets.asksAboutSelections }) { action, mode ->
        scope.launch {
            val nav = navigator ?: return@launch
            when (action) {
                R.string.reader_mark_highlight, R.string.doc_note ->
                    highlightSelection(HighlightColor.Default, note = action == R.string.doc_note)
                else -> {
                    val text = nav.currentSelection()?.locator?.text?.highlight ?: return@launch
                    when (action) {
                        R.string.doc_copy -> copyText(context, text)
                        R.string.reader_look_up -> lookUpWords = text
                        R.string.ai_ask -> if (sheets.asksAboutSelections) {
                            sheets.askAboutSelection(book.item.path, text)?.let(sheets::continueAsk)
                        }
                    }
                    nav.clearSelection()
                }
            }
            mode.finish()
        }
    }
    val toc = remember(book) { flatten(book.publication.tableOfContents, 0) }
    val loc = locator
    val chapterKey = loc?.href?.toString()?.let(::hrefKey)
    val chapterIndex = toc.indexOfFirst { (link, level) -> level == 0 && hrefKey(link.href.toString()) == chapterKey }
    val chapterTitle = toc.getOrNull(chapterIndex)?.first?.title?.let { t ->
        // "7 · The pendulum clock": the chapter's number before its name, unless the name has one.
        val n = toc.take(chapterIndex + 1).count { it.second == 0 }
        if (t.firstOrNull()?.isDigit() == true) t else "$n · $t"
    }
    LaunchedEffect(inkMarginOpen, chapterKey, chapterTitle) {
        if (inkMarginOpen) {
            withContext(Dispatchers.IO) {
                inkMargin.selectChapter(chapterKey, chapterTitle ?: book.publication.metadata.title ?: book.item.name)
            }
        }
    }
    val position = loc?.locations?.position
    val minutesLeft = EpubProgress.minutesLeft(position, book.totalPositions)
    val percent = EpubProgress.percent((loc?.locations?.totalProgression ?: 0.0).toFloat())
    val bookmarkHere = loc?.let { l -> bookmarks.firstOrNull { b -> b.href != null && hrefKey(b.href) == hrefKey(l.href.toString()) && b.title == bookmarkTitle(l) } }

    fun toggleBookmark() {
        val l = locator ?: return
        val existing = bookmarkHere
        scope.launch {
            if (existing != null) {
                bookmarks = bookmarks - existing
                withContext(Dispatchers.IO) { runCatching { book.doc.removeBookmark(existing.id); book.doc.save() } }
            } else {
                val title = bookmarkTitle(l)
                val id = withContext(Dispatchers.IO) { runCatching { book.doc.addBookmark(null, l.href.toString(), title).also { book.doc.save() } }.getOrNull() }
                if (id != null) bookmarks = bookmarks + DocBookmark(id, null, l.href.toString(), title, System.currentTimeMillis())
            }
        }
    }

    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .background(ink.surface)
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .testTag("epubReader"),
    ) {
        val compact = WidthClass.of(maxWidth).isCompact
        val phoneTools = lumen && compact
        val showMarginTool = lumen && !compact
        Column(Modifier.fillMaxSize()) {
            // ePub A1: Library, the chapter over the book's title, then Contents, Search, Text and
            // display, Bookmark and More. ePub A2: the running head in its place while hidden.
            if (chromeHidden) {
                RunningHead(
                    title = book.publication.metadata.title ?: book.item.name,
                    chapter = chapterTitle,
                    onShow = { chromeHidden = false },
                    modifier = Modifier.padding(horizontal = if (compact) Spacing.s4 else 90.dp),
                )
            } else Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(2.dp),
                modifier = Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = Spacing.s2),
            ) {
                ReaderButton(R.drawable.ic_back, R.string.ws_library, tag = "epubBack", onClick = onBack)
                if (lumen) LumenBookTitle(
                    book.publication.metadata.title ?: book.item.name, toc.getOrNull(chapterIndex)?.first?.title, book.author,
                    Modifier.weight(1f).padding(horizontal = Spacing.s2),
                ) else ReaderTitleBlock(
                    context = chapterTitle,
                    title = book.publication.metadata.title ?: book.item.name,
                    modifier = Modifier.weight(1f).padding(horizontal = Spacing.s2),
                )
                if (!phoneTools) ReaderButton(R.drawable.ic_list, R.string.doc_tab_contents, pressed = panel != null && !searchFirst, tag = "epubContents") {
                    searchFirst = false
                    panel = if (panel == null) EpubPanel.Contents else null
                }
                ReaderButton(R.drawable.ic_search, R.string.search, pressed = panel != null && searchFirst, tag = "epubSearch") {
                    searchFirst = true
                    panel = EpubPanel.Contents
                }
                ReaderButton(R.drawable.ic_text_size, R.string.doc_typography, pressed = showType, tag = "epubType") { showType = !showType }
                if (!phoneTools) ReaderButton(
                    if (bookmarkHere != null) R.drawable.ic_bookmark_filled else R.drawable.ic_bookmark,
                    if (bookmarkHere != null) R.string.reader_remove_bookmark else R.string.reader_bookmark,
                    pressed = bookmarkHere != null,
                    tag = "epubBookmark",
                ) { toggleBookmark() }
                if (showMarginTool) ReaderButton(
                    R.drawable.ic_kb_pen, R.string.epub_ink_notes_beside_text, pressed = inkMarginOpen, tag = "epubInkMargin",
                ) { inkMarginOpen = !inkMarginOpen }
                Box {
                    ReaderButton(R.drawable.ic_more, R.string.more, pressed = overflow, tag = "epubMore") { overflow = true }
                    ReaderOverflowMenu(
                        expanded = overflow,
                        onDismiss = { overflow = false },
                        items = listOfNotNull(
                            if (sheets?.service != null && !book.publication.isProtected) OverflowItem(
                                R.drawable.ic_play, R.string.listen_title, enabled = loc != null,
                                checked = listening, tag = "epubListen",
                            ) { listening = !listening } else null,
                            if (showMarginTool) null else OverflowItem(R.drawable.ic_kb_pen, R.string.epub_ink_notes_beside_text, checked = inkMarginOpen, tag = "epubInkMargin") {
                                inkMarginOpen = !inkMarginOpen
                            },
                            OverflowItem(R.drawable.ic_highlighter, R.string.doc_highlight_selection, tag = "epubHighlight") {
                                scope.launch { highlightSelection(HighlightColor.Default) }
                            },
                            OverflowItem(R.drawable.ic_search, R.string.reader_look_up, tag = "epubLookUp") {
                                scope.launch {
                                    val selected = navigator?.currentSelection()?.locator?.text?.highlight?.trim()
                                    if (!selected.isNullOrEmpty()) {
                                        lookUpWords = selected
                                    } else {
                                        android.widget.Toast.makeText(context, uiResources.getString(R.string.epub_lookup_select_hint), android.widget.Toast.LENGTH_SHORT).show()
                                    }
                                }
                            },
                            OverflowItem(R.drawable.ic_link, R.string.share_copy_link_item, tag = "epubCopyLink") {
                                val link = org.inkstead.app.core.ItemLink.forPath(book.item.path)
                                if (org.inkstead.app.core.ItemLink.copy(context, link)) {
                                    android.widget.Toast.makeText(context, uiResources.getString(R.string.share_link_copied), android.widget.Toast.LENGTH_SHORT).show()
                                }
                            },
                        ),
                    )
                }
            }
            if (listening && sheets?.service != null && loc != null) {
                androidx.compose.runtime.key(book, chapterKey) {
                    ChapterPlayer(book.publication, loc, sheets.service) { listening = false }
                }
            }
            val readerContent: @Composable (Modifier) -> Unit = { contentModifier ->
            Box(contentModifier) {
                if (activity == null) {
                    Text(stringResource(R.string.doc_open_failed), modifier = Modifier.align(Alignment.Center))
                } else {
                    AndroidView(
                        factory = { ctx -> FragmentContainerView(ctx).apply { id = containerId } },
                        modifier = Modifier.fillMaxSize().padding(bottom = 52.dp).testTag("epubNavigator"),
                    )
                    // Highlight opacity is fixed when the navigator is made, so a change
                    // between a tinted and a white page makes it again, at the same place.
                    DisposableEffect(containerId, tinted) {
                        val fm = activity.supportFragmentManager
                        // A navigator Android restored after the process died is a dummy; drop it.
                        fm.findFragmentByTag(EPUB_TAG)?.let { old -> fm.commitNow(allowStateLoss = true) { remove(old) } }
                        val factory = EpubNavigatorFactory(book.publication).createFragmentFactory(
                            initialLocator = locator ?: book.start,
                            initialPreferences = settings.toReadium(page),
                            configuration = navigatorConfiguration(page, selection),
                            listener = object : EpubNavigatorFragment.Listener {
                                override fun onExternalLinkActivated(url: AbsoluteUrl) {
                                    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url.toString()))) }
                                }

                                // ePub A2: a footnote opens in a popover instead of turning the page.
                                override fun shouldFollowInternalLink(link: Link, context: org.readium.r2.navigator.HyperlinkNavigator.LinkContext?): Boolean {
                                    val note = context as? org.readium.r2.navigator.HyperlinkNavigator.FootnoteContext ?: return true
                                    footnote = Footnote(link, androidx.core.text.HtmlCompat.fromHtml(note.noteContent, androidx.core.text.HtmlCompat.FROM_HTML_MODE_COMPACT).toString().trim())
                                    return false
                                }
                            },
                        )
                        val fragment = factory.instantiate(context.classLoader, EpubNavigatorFragment::class.java.name) as EpubNavigatorFragment
                        fm.commitNow(allowStateLoss = true) { replace(containerId, fragment, EPUB_TAG) }
                        navigator = fragment
                        // ePub A2: the middle third of the page shows and hides the bars; a tap
                        // there first closes a footnote that is open.
                        val middleTap = object : org.readium.r2.navigator.input.InputListener {
                            override fun onTap(event: org.readium.r2.navigator.input.TapEvent): Boolean {
                                val width = fragment.view?.width ?: return false
                                if (!EpubChrome.isMiddle(event.point.x, width.toFloat())) return false
                                when {
                                    footnote != null -> footnote = null
                                    showType || panel != null -> return false
                                    else -> {
                                        chromeHidden = !chromeHidden
                                        controlsHint = chromeHidden
                                        overflow = false
                                    }
                                }
                                return true
                            }
                        }
                        fragment.addInputListener(middleTap)
                        onDispose {
                            runCatching { fragment.removeInputListener(middleTap) }
                            navigator = null
                            runCatching { fm.commitNow(allowStateLoss = true) { remove(fragment) } }
                        }
                    }
                }
                // "Page 112 of 340 · 33 % · 2 h 10 min left in book" over a progress bar (ePub A1).
                if (loc != null) {
                    val p = EpubProgress.page(position, book.totalPositions)
                    val left = minutesLeft?.let { durationText(it) }
                    val line = when {
                        p != null && left != null -> stringResource(R.string.reader_epub_progress, p, book.totalPositions, percent, left)
                        p != null -> stringResource(R.string.doc_epub_progress, p, book.totalPositions, percent)
                        else -> stringResource(R.string.reader_percent, percent)
                    }
                    if (lumen) LumenBookProgress(
                        percent, line, book.rtl, Modifier.align(Alignment.BottomCenter),
                    ) else Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .align(Alignment.BottomCenter)
                            .fillMaxWidth()
                            .padding(horizontal = if (compact) Spacing.s4 else 90.dp)
                            .padding(bottom = 12.dp)
                            .semantics(mergeDescendants = true) {}
                            .testTag("epubProgress"),
                    ) {
                        Box(Modifier.fillMaxWidth().height(3.dp).clip(RoundedCornerShape(2.dp)).background(ink.outline)) {
                            Box(Modifier.fillMaxWidth(percent / 100f).height(3.dp).clip(RoundedCornerShape(2.dp)).background(ink.accent))
                        }
                        Text(line, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(top = 8.dp))
                    }
                }
                if (controlsHint && chromeHidden && footnote == null) {
                    Text(
                        stringResource(R.string.reader_controls_hint),
                        style = MaterialTheme.typography.labelMedium,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier
                            .align(Alignment.BottomCenter)
                            .padding(bottom = 64.dp)
                            .clip(RoundedCornerShape(50))
                            .background(ink.surface)
                            .border(1.dp, ink.outline, RoundedCornerShape(50))
                            .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                            .testTag("epubControlsHint"),
                    )
                }
                footnote?.let { note ->
                    FootnotePopover(
                        note = note,
                        onDismiss = { footnote = null },
                        onGo = {
                            footnote = null
                            navigator?.go(note.link)
                        },
                        onCopy = {
                            copyText(context, note.text)
                            footnote = null
                        },
                        modifier = Modifier.align(Alignment.Center),
                    )
                }
                if (showType) {
                    Box(Modifier.fillMaxSize().clickable(interactionSource = null, indication = null) { showType = false })
                    TextDisplayPanel(
                        settings = settings,
                        onChange = {
                            touched = true
                            settings = it
                        },
                        modifier = Modifier.align(Alignment.TopEnd).padding(end = Spacing.s3),
                    )
                }
            }
            }
            if (inkMarginOpen) {
                if (compact) {
                    Column(Modifier.weight(1f).fillMaxWidth()) {
                        readerContent(Modifier.weight(1f).fillMaxWidth())
                        HorizontalDivider(color = ink.outline)
                        EpubInkMarginPanel(
                            controller = inkMargin,
                            onClose = { inkMarginOpen = false },
                            modifier = Modifier.fillMaxWidth().weight(0.85f),
                        )
                    }
                } else {
                    Row(Modifier.weight(1f).fillMaxWidth()) {
                        readerContent(Modifier.weight(1f).fillMaxHeight())
                        Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                        EpubInkMarginPanel(
                            controller = inkMargin,
                            onClose = { inkMarginOpen = false },
                            modifier = Modifier.width(340.dp).fillMaxHeight(),
                        )
                    }
                }
            } else {
                readerContent(Modifier.weight(1f).fillMaxWidth())
            }
            if (phoneTools && !chromeHidden) {
                LumenBookTools(
                    bookmarked = bookmarkHere != null,
                    onContents = { searchFirst = false; panel = EpubPanel.Contents },
                    onBookmark = ::toggleBookmark,
                    onHighlights = { searchFirst = false; panel = EpubPanel.Highlights },
                    modifier = Modifier.align(Alignment.CenterHorizontally),
                )
            }
        }
        // ePub A3: the contents drawer over the page, from the leading side.
        panel?.let { p ->
            Box(Modifier.fillMaxSize().background(ink.scrim).clickable(interactionSource = null, indication = null) { panel = null })
            EpubDrawer(
                book = book,
                panel = p,
                onPanel = { panel = it },
                toc = toc,
                chapterKey = chapterKey,
                position = position,
                percent = percent,
                minutesLeft = minutesLeft,
                highlights = highlights,
                bookmarks = bookmarks,
                hits = hits,
                searchFirst = searchFirst,
                onClose = { panel = null },
                onSearch = { q ->
                    scope.launch {
                        hits = if (q.isBlank()) emptyList() else withContext(Dispatchers.IO) { runCatching { book.doc.search(q, PdfSession.SEARCH_LIMIT) }.getOrDefault(emptyList()) }
                    }
                },
                onGo = { link ->
                    navigator?.go(link)
                    panel = null
                },
                onHit = { hit ->
                    val link = linkOf(book.publication, hit.href, null)
                    val l = link?.let { book.publication.locatorFromLink(it) }
                    if (l != null) {
                        navigator?.go(l.copy(text = Locator.Text(highlight = org.inkstead.app.library.Snippets.plain(hit.snippet))))
                    }
                    panel = null
                },
                onHighlight = { h ->
                    locatorOf(book.publication, h)?.let { navigator?.go(it) }
                    panel = null
                    // The note as it is now, also when another device changed it.
                    scope.launch { editing = withContext(Dispatchers.IO) { HighlightEdits.fresh(book.doc, h) } }
                },
                onBookmark = { b ->
                    val link = b.href?.let { linkOf(book.publication, it, null) }
                    link?.let { navigator?.go(it) }
                    panel = null
                },
                ownOutline = {
                    fun saved(work: () -> Unit, message: Int?) {
                        scope.launch {
                            val ok = withContext(Dispatchers.IO) {
                                runCatching { work(); book.doc.save(); book.doc.ownOutline() }.onSuccess { ownOutline = it }.isSuccess
                            }
                            val text = if (ok) message else R.string.toast_action_failed
                            if (text != null) android.widget.Toast.makeText(context, uiResources.getString(text), android.widget.Toast.LENGTH_SHORT).show()
                        }
                    }
                    OwnOutlineSection(
                        entries = ownOutline,
                        addLabel = stringResource(R.string.reader_outline_add_chapter),
                        suggestedTitle = { toc.getOrNull(chapterIndex)?.first?.title ?: book.item.name },
                        placeLabel = { null },
                        onAdd = { title ->
                            val href = chapterKey ?: return@OwnOutlineSection
                            saved({ book.doc.setOwnOutlineEntry(null, title, 1, null, href) }, R.string.reader_outline_added)
                        },
                        onUpdate = { e, title, level -> saved({ book.doc.setOwnOutlineEntry(e.id, title, level, e.page, e.href) }, null) },
                        onRemove = { e -> saved({ book.doc.removeOwnOutlineEntry(e.id) }, R.string.reader_outline_removed) },
                        onShow = { e ->
                            e.href?.let { linkOf(book.publication, it, null) }?.let { navigator?.go(it) }
                            panel = null
                        },
                    )
                },
                modifier = (if (compact) Modifier.fillMaxWidth() else Modifier.width(400.dp)).align(Alignment.CenterStart),
            )
        }
    }

    lookUpWords?.let { words ->
        val notesCount = highlights.count { it.quote.contains(words, true) || it.note.contains(words, true) }
        val definer = remember { canDefine(context) }
        LookUpSheet(
            words = words,
            notes = notesCount,
            canDefine = definer,
            onDismiss = { lookUpWords = null },
            onBook = {
                lookUpWords = null
                searchFirst = true
                panel = EpubPanel.Contents
            },
            onNotes = {
                lookUpWords = null
                panel = EpubPanel.Highlights
            },
            onDefine = {
                lookUpWords = null
                if (!define(context, words)) {
                    android.widget.Toast.makeText(context, uiResources.getString(R.string.toast_action_failed), android.widget.Toast.LENGTH_SHORT).show()
                }
            },
            onWeb = {
                lookUpWords = null
                webAsk = words
            },
        )
    }
    webAsk?.let { words ->
        WebSearchConfirm(words, onDismiss = { webAsk = null }) {
            webAsk = null
            if (!webSearch(context, words)) {
                android.widget.Toast.makeText(context, uiResources.getString(R.string.toast_action_failed), android.widget.Toast.LENGTH_SHORT).show()
            }
        }
    }

    if (sheets != null) AiSheetsHost(sheets, onOpen = { passage ->
        if (passage.path == book.item.path) {
            searchFirst = true
            panel = EpubPanel.Contents
        }
    })
    editing?.let { h ->
        HighlightDialog(
            highlight = h,
            onDismiss = { editing = null },
            onSave = { color, note ->
                editing = null
                scope.launch {
                    // Only the fields changed here are written; the rest stay as the document has
                    // them now, so a note changed on another device is not put back.
                    val saved = withContext(Dispatchers.IO) {
                        runCatching { HighlightEdits.save(book.doc, h, color, note).also { book.doc.save() } }.getOrNull()
                    }
                    if (saved != null) highlights = highlights.map { if (it.id == h.id) saved else it }
                }
            },
            onCopy = { copyText(context, h.quote) },
            onDelete = {
                editing = null
                scope.launch {
                    withContext(Dispatchers.IO) { runCatching { book.doc.deleteHighlight(h.id); book.doc.save() } }
                    highlights = highlights.filterNot { it.id == h.id }
                }
            },
        )
    }
}

/** A bookmark's title: the place in the book as a percentage, so bookmarks in one chapter differ. */
private fun bookmarkTitle(l: Locator): String =
    (l.title ?: "") + " · " + EpubProgress.percent((l.locations.totalProgression ?: 0.0).toFloat()) + "%"

/** Where a tap shows or hides the bars (ePub A2): the middle third, away from the page edges. */
internal object EpubChrome {
    fun isMiddle(x: Float, width: Float): Boolean = width > 0f && x >= width / 3f && x <= width * 2f / 3f
}

/** The book on the leading side and the chapter on the trailing side, while the bars are hidden (ePub A2). */
@Composable
private fun RunningHead(title: String, chapter: String?, onShow: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val show = stringResource(R.string.reader_show_controls)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 60.dp)
            .semantics(mergeDescendants = true) {
                customActions = listOf(androidx.compose.ui.semantics.CustomAccessibilityAction(show) { onShow(); true })
            }
            .clickable(onClickLabel = show, onClick = onShow)
            .then(modifier)
            .testTag("epubRunningHead"),
    ) {
        Text(title, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        if (chapter != null) {
            Text(
                chapter,
                style = MaterialTheme.typography.labelMedium,
                color = ink.onSurfaceMuted,
                maxLines = 1,
                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                textAlign = androidx.compose.ui.text.style.TextAlign.End,
                modifier = Modifier.padding(start = Spacing.s4).weight(1f),
            )
        }
    }
}

/** A footnote shown in a popover (ePub A2). */
private class Footnote(val link: Link, val text: String)

/** "2 h 10 min" or "14 min". */
@Composable
private fun durationText(minutes: Int): String {
    val (h, m) = EpubProgress.hoursAndMinutes(minutes)
    return if (h > 0) stringResource(R.string.reader_hours_minutes, h, m) else stringResource(R.string.reader_minutes, m)
}

@Composable
private fun FootnotePopover(note: Footnote, onDismiss: () -> Unit, onGo: () -> Unit, onCopy: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Box(Modifier.fillMaxSize().clickable(interactionSource = null, indication = null, onClick = onDismiss))
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(16.dp),
        border = androidx.compose.foundation.BorderStroke(1.dp, ink.outline),
        shadowElevation = 8.dp,
        modifier = modifier.widthIn(max = 420.dp).padding(Spacing.s4).testTag("epubFootnote"),
    ) {
        Column(Modifier.padding(Spacing.s4)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    note.link.title ?: stringResource(R.string.reader_note),
                    style = MaterialTheme.typography.labelLarge,
                    fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
                    color = ink.accent,
                    modifier = Modifier.weight(1f).semantics { heading() },
                )
            }
            Text(
                note.text,
                style = MaterialTheme.typography.bodyLarge.copy(fontFamily = org.inkstead.app.design.ReadingFont),
                color = ink.onSurface,
                modifier = Modifier.padding(vertical = Spacing.s3),
            )
            // `f4_epub_footnote`: Copy and Close; Go to notes stays as a quiet button.
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalAlignment = Alignment.CenterVertically) {
                org.inkstead.inkdesign.InkButton(stringResource(R.string.reader_go_to_notes), onGo, style = org.inkstead.inkdesign.InkButtonStyle.Quiet, modifier = Modifier.testTag("footnoteGo"))
                Spacer(Modifier.weight(1f))
                org.inkstead.inkdesign.InkButton(stringResource(R.string.doc_copy), onCopy, style = org.inkstead.inkdesign.InkButtonStyle.Secondary, modifier = Modifier.testTag("footnoteCopy"))
                org.inkstead.inkdesign.InkButton(stringResource(R.string.close), onDismiss, modifier = Modifier.testTag("footnoteClose"))
            }
        }
    }
}

internal const val EPUB_TAG = "inkstead-epub"

/**
 * Highlights at the page's opacity, and the per-paragraph direction CSS ([EpubBidi]). Readium
 * adds every template stylesheet to each chapter it loads, so the CSS rides along with the
 * highlight template.
 */
@OptIn(org.readium.r2.shared.ExperimentalReadiumApi::class)
private fun navigatorConfiguration(page: EpubPage, selection: BookSelection?): EpubNavigatorFragment.Configuration {
    val alpha = EpubPage.highlightAlpha(page)
    val templates = HtmlDecorationTemplates.defaultTemplates(alpha = alpha)
    val highlight = templates[Decoration.Style.Highlight::class]
    if (highlight != null) {
        templates[Decoration.Style.Highlight::class] = highlight.copy(stylesheet = listOfNotNull(highlight.stylesheet, EpubBidi.css).joinToString("\n"))
    }
    return EpubNavigatorFragment.Configuration {
        decorationTemplates = templates
        if (selection != null) selectionActionModeCallback = selection
    }
}

private fun Color.luminance(): Float = 0.2126f * red + 0.7152f * green + 0.0722f * blue

/** The Arabic face: the system's Naskh, which Android also uses for Arabic text it falls back to. */
private val ARABIC_FONT = FontFamily("Noto Naskh Arabic")

private fun ReaderSettings.toReadium(page: EpubPage): EpubPreferences = EpubPreferences(
    fontSize = fontScale.toDouble(),
    theme = when (page) {
        EpubPage.Light -> Theme.LIGHT
        EpubPage.Sepia -> Theme.SEPIA
        EpubPage.Tinted, EpubPage.Black -> Theme.DARK
    },
    backgroundColor = page.background?.let { ReadiumColor(it.toInt()) },
    textColor = page.text?.let { ReadiumColor(it.toInt()) },
    fontFamily = when (font) {
        ReaderFont.Publisher -> null
        ReaderFont.Serif -> FontFamily.SERIF
        ReaderFont.Sans -> FontFamily.SANS_SERIF
        ReaderFont.Dyslexia -> FontFamily.OPEN_DYSLEXIC
        ReaderFont.Arabic -> ARABIC_FONT
    },
    // The reader's own settings (alignment, hyphenation, margins) apply over the book's styles.
    publisherStyles = false,
    lineHeight = lineHeight?.toDouble(),
    pageMargins = when (margins) {
        0 -> 0.5
        2 -> 1.75
        else -> 1.0
    },
    textAlign = if (justify) TextAlign.JUSTIFY else TextAlign.START,
    hyphens = hyphenate,
    columnCount = if (twoColumns) ColumnCount.AUTO else ColumnCount.ONE,
    scroll = scroll,
)

/**
 * The contents drawer (ePub A3): the cover, title, author and progress, the tabs Contents,
 * Highlights and Bookmarks, "Search in this book", and the chapters with their numbers and the
 * minutes they take.
 */
@Composable
private fun EpubDrawer(
    book: OpenedBook,
    panel: EpubPanel,
    onPanel: (EpubPanel) -> Unit,
    toc: List<Pair<Link, Int>>,
    chapterKey: String?,
    position: Int?,
    percent: Int,
    minutesLeft: Int?,
    highlights: List<Highlight>,
    bookmarks: List<DocBookmark>,
    hits: List<DocHit>,
    searchFirst: Boolean,
    onClose: () -> Unit,
    onSearch: (String) -> Unit,
    onGo: (Link) -> Unit,
    onHit: (DocHit) -> Unit,
    onHighlight: (Highlight) -> Unit,
    onBookmark: (DocBookmark) -> Unit,
    modifier: Modifier = Modifier,
    /** Nav A1: "Your outline" under the chapters. */
    ownOutline: @Composable () -> Unit = {},
) {
    val ink = LocalInkColors.current
    var query by rememberSaveable { mutableStateOf("") }
    val focus = remember { androidx.compose.ui.focus.FocusRequester() }
    LaunchedEffect(searchFirst) { if (searchFirst) runCatching { focus.requestFocus() } }
    Surface(
        color = ink.surface,
        shadowElevation = 12.dp,
        modifier = modifier.fillMaxHeight().clickable(interactionSource = null, indication = null) {}.testTag("epubSidebar"),
    ) {
        Column {
            Row(Modifier.padding(start = 20.dp, end = 12.dp, top = 20.dp, bottom = 14.dp)) {
                if (LocalAppSettings.current?.lumen?.epub == true) {
                    LumenBookCover(book.cover?.asImageBitmap(), book.publication.metadata.title ?: book.item.name, book.rtl)
                } else Box(
                    Modifier
                        .size(width = 76.dp, height = 108.dp)
                        .clip(RoundedCornerShape(topStart = 4.dp, bottomStart = 4.dp, topEnd = 8.dp, bottomEnd = 8.dp))
                        .background(ink.accent),
                ) {
                    book.cover?.let {
                        androidx.compose.foundation.Image(it.asImageBitmap(), contentDescription = null, contentScale = androidx.compose.ui.layout.ContentScale.Crop, modifier = Modifier.fillMaxSize())
                    } ?: Text(
                        book.publication.metadata.title.orEmpty(),
                        style = MaterialTheme.typography.labelMedium.copy(fontFamily = org.inkstead.app.design.ReadingFont),
                        color = ink.onAccent,
                        modifier = Modifier.padding(8.dp),
                    )
                }
                Column(Modifier.weight(1f).padding(start = 14.dp)) {
                    Text(
                        book.publication.metadata.title ?: book.item.name,
                        style = MaterialTheme.typography.titleMedium.copy(fontFamily = org.inkstead.app.design.ReadingFont),
                        fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
                        color = ink.onSurface,
                    )
                    book.author?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(top = 2.dp)) }
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 10.dp)) {
                        Text(
                            stringResource(R.string.reader_percent_read, percent),
                            style = MaterialTheme.typography.labelLarge,
                            color = ink.onAccentContainer,
                            modifier = Modifier.clip(RoundedCornerShape(7.dp)).background(ink.accentContainer).padding(horizontal = 9.dp, vertical = 3.dp),
                        )
                        minutesLeft?.let {
                            Text(stringResource(R.string.reader_left, durationText(it)), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.padding(start = 8.dp))
                        }
                    }
                }
                org.inkstead.inkdesign.InkIconButton(
                    androidx.compose.ui.res.painterResource(R.drawable.ic_close),
                    stringResource(R.string.close),
                    onClose,
                    modifier = Modifier.testTag("epubDrawerClose"),
                    tint = ink.onSurface,
                )
            }
            UnderlineTabs(
                tabs = EpubPanel.entries,
                selected = panel,
                label = {
                    stringResource(
                        when (it) {
                            EpubPanel.Contents -> R.string.doc_tab_contents
                            EpubPanel.Highlights -> R.string.reader_tab_highlights
                            EpubPanel.Bookmarks -> R.string.doc_tab_bookmarks
                        },
                    )
                },
                onSelect = onPanel,
                modifier = Modifier.padding(horizontal = 20.dp),
            )
            when (panel) {
                EpubPanel.Contents -> {
                    InkSearchField(
                        query,
                        {
                            query = it
                            if (it.isBlank()) onSearch("")
                        },
                        stringResource(R.string.reader_search_book),
                        stringResource(R.string.clear_search),
                        modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 12.dp, bottom = 8.dp),
                        onSearch = { onSearch(query) },
                        fieldModifier = Modifier.focusRequester(focus).testTag("epubSearchField"),
                    )
                    if (query.isNotBlank() && hits.isNotEmpty()) {
                        LazyColumn(Modifier.fillMaxSize().testTag("epubSearchResults")) {
                            items(hits) { hit ->
                                Text(
                                    snippetText(hit.snippet),
                                    style = MaterialTheme.typography.bodyMedium.copy(fontFamily = org.inkstead.app.design.ReadingFont),
                                    color = ink.onSurface,
                                    maxLines = 3,
                                    modifier = Modifier.fillMaxWidth().clickable { onHit(hit) }.padding(horizontal = 20.dp, vertical = Spacing.s2),
                                )
                            }
                        }
                    } else {
                        val chapters = toc.filter { it.second == 0 }
                        LazyColumn(Modifier.fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 8.dp)) {
                            items(chapters.size) { i ->
                                val (link, _) = chapters[i]
                                val key = hrefKey(link.href.toString())
                                val here = key == chapterKey
                                val count = book.chapterPositions[key] ?: 0
                                val start = book.chapterStarts[key] ?: 0
                                val minutes = if (here && position != null) EpubProgress.minutesFor(start + count - position) else EpubProgress.minutesFor(count)
                                val done = position != null && start + count <= position
                                Row(
                                    verticalAlignment = Alignment.Top,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(if (here) ink.surfaceRaised else Color.Transparent)
                                        .clickable { onGo(link) }
                                        .padding(horizontal = 12.dp, vertical = 9.dp),
                                ) {
                                    Text(
                                        (i + 1).toString(),
                                        style = MaterialTheme.typography.labelLarge,
                                        fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
                                        color = if (here) ink.accent else ink.onSurfaceMuted,
                                        modifier = Modifier.width(22.dp),
                                    )
                                    Text(
                                        // The number has its own column; a title that starts with it ("7 · The pendulum clock") loses it here.
                                        (link.title ?: link.href.toString()).replace(Regex("^\\d+\\s*[·.:]\\s*"), ""),
                                        style = MaterialTheme.typography.bodyLarge,
                                        fontWeight = if (here) androidx.compose.ui.text.font.FontWeight.SemiBold else androidx.compose.ui.text.font.FontWeight.Normal,
                                        color = if (here) ink.accent else ink.onSurface,
                                        maxLines = 2,
                                        modifier = Modifier.weight(1f).padding(start = 12.dp),
                                    )
                                    if (!done && count > 0) {
                                        val d = durationText(minutes)
                                        Text(
                                            if (here) stringResource(R.string.reader_left, d) else d,
                                            style = MaterialTheme.typography.bodySmall,
                                            color = ink.onSurfaceMuted,
                                            modifier = Modifier.padding(start = 8.dp, top = 2.dp),
                                        )
                                    }
                                }
                            }
                            item(key = "own") { ownOutline() }
                        }
                    }
                }
                EpubPanel.Highlights -> if (highlights.isEmpty()) {
                    EmptyPanel(stringResource(R.string.doc_no_annotations))
                } else {
                    LazyColumn(Modifier.fillMaxSize()) {
                        items(highlights, key = { it.id }) { h ->
                            Row(Modifier.fillMaxWidth().clickable { onHighlight(h) }.padding(horizontal = 20.dp, vertical = Spacing.s2)) {
                                Box(Modifier.width(4.dp).heightIn(min = 36.dp).background(Color(InkColor.toArgb(h.color))))
                                Column(Modifier.padding(start = Spacing.s3)) {
                                    Text(h.quote, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, maxLines = 3, overflow = TextOverflow.Ellipsis)
                                    if (h.note.isNotBlank()) Text(h.note, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 2)
                                }
                            }
                        }
                    }
                }
                EpubPanel.Bookmarks -> if (bookmarks.isEmpty()) {
                    EmptyPanel(stringResource(R.string.reader_no_bookmarks))
                } else {
                    LazyColumn(Modifier.fillMaxSize()) {
                        items(bookmarks, key = { it.id }) { b ->
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp).clickable { onBookmark(b) }.padding(horizontal = 20.dp),
                            ) {
                                androidx.compose.material3.Icon(androidx.compose.ui.res.painterResource(R.drawable.ic_bookmark_filled), contentDescription = null, tint = ink.danger, modifier = Modifier.size(18.dp))
                                Text(b.title, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(start = Spacing.s3))
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun EmptyPanel(text: String) {
    Box(Modifier.fillMaxSize().padding(Spacing.s6), contentAlignment = Alignment.Center) {
        Text(text, style = MaterialTheme.typography.bodyMedium, color = LocalInkColors.current.onSurfaceMuted)
    }
}

private fun flatten(links: List<Link>, level: Int): List<Pair<Link, Int>> =
    links.flatMap { listOf(it to level) + flatten(it.children, level + 1) }

/**
 * Text and display (ePub A1): text size on a slider, the font as five tiles, line spacing and
 * margins on sunken tracks, the switches for justified text, hyphenation and two columns, scroll,
 * and the page themes.
 */
@Composable
private fun TextDisplayPanel(settings: ReaderSettings, onChange: (ReaderSettings) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val lumen = LocalAppSettings.current?.lumen?.epub == true
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(if (lumen) 28.dp else 16.dp),
        border = androidx.compose.foundation.BorderStroke(1.dp, ink.outline),
        shadowElevation = if (lumen && org.inkstead.app.design.LocalEink.current) 0.dp else 8.dp,
        modifier = modifier.width(360.dp).testTag("typographySheet"),
    ) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp)) {
            if (lumen) Text(
                stringResource(R.string.doc_typography), style = MaterialTheme.typography.titleLarge,
                color = ink.onSurface, modifier = Modifier.padding(bottom = 16.dp),
            )
            // Text size on InkSlider, with its percent (epub-reader-settings).
            org.inkstead.inkdesign.InkSlider(
                label = stringResource(R.string.doc_font_size),
                value = settings.fontScale,
                onValue = { onChange(settings.copy(fontScale = (Math.round(it * 10) / 10f).coerceIn(ReaderSettings.MIN_TENTHS / 10f, ReaderSettings.MAX_TENTHS / 10f))) },
                valueText = stringResource(R.string.reader_percent, settings.fontPercent),
                valueRange = ReaderSettings.MIN_TENTHS / 10f..ReaderSettings.MAX_TENTHS / 10f,
                modifier = Modifier.padding(bottom = 12.dp).testTag("fontSlider"),
            )
            PanelLabel(stringResource(R.string.reader_font))
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.padding(top = 8.dp, bottom = 16.dp)) {
                ReaderFont.entries.forEach { f ->
                    val on = settings.font == f
                    val sample = when (f) {
                        ReaderFont.Arabic -> "أب"
                        else -> "Ag"
                    }
                    val family = when (f) {
                        ReaderFont.Publisher -> org.inkstead.app.design.ReadingFont
                        ReaderFont.Serif -> androidx.compose.ui.text.font.FontFamily.Serif
                        ReaderFont.Sans -> androidx.compose.ui.text.font.FontFamily.SansSerif
                        ReaderFont.Dyslexia -> androidx.compose.ui.text.font.FontFamily.SansSerif
                        ReaderFont.Arabic -> androidx.compose.ui.text.font.FontFamily.Serif
                    }
                    val name = stringResource(
                        when (f) {
                            ReaderFont.Publisher -> R.string.doc_font_publisher
                            ReaderFont.Serif -> R.string.doc_font_serif
                            ReaderFont.Sans -> R.string.doc_font_sans
                            ReaderFont.Dyslexia -> R.string.reader_font_dyslexia
                            ReaderFont.Arabic -> R.string.reader_font_arabic
                        },
                    )
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(12.dp))
                            .background(if (on) ink.accentContainer else ink.surfaceRaised)
                            .border(if (on) 2.dp else 1.dp, if (on) ink.accent else ink.outline, RoundedCornerShape(12.dp))
                            .clickable { onChange(settings.copy(font = f)) }
                            .semantics(mergeDescendants = true) { role = Role.RadioButton; selected = on; contentDescription = name }
                            .padding(top = 8.dp, bottom = 6.dp)
                            .testTag("font-$f"),
                    ) {
                        Text(sample, style = MaterialTheme.typography.titleLarge.copy(fontFamily = family), color = ink.onSurface, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                        Text(
                            name,
                            style = MaterialTheme.typography.labelSmall,
                            fontWeight = if (on) androidx.compose.ui.text.font.FontWeight.SemiBold else androidx.compose.ui.text.font.FontWeight.Normal,
                            color = if (on) ink.accent else ink.onSurfaceMuted,
                            maxLines = 1,
                        )
                    }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(14.dp), modifier = Modifier.padding(bottom = 12.dp)) {
                Column(Modifier.weight(1f)) {
                    PanelLabel(stringResource(R.string.reader_line_spacing))
                    SegmentedTrack(
                        options = listOf(stringResource(R.string.reader_spacing_tight), stringResource(R.string.reader_spacing_normal), stringResource(R.string.reader_spacing_loose)),
                        icons = listOf(R.drawable.ic_spacing_tight, R.drawable.ic_spacing_normal, R.drawable.ic_spacing_loose),
                        selected = ReaderSettings.lineHeights.indexOf(settings.lineHeight),
                        onSelect = { onChange(settings.copy(lineHeight = ReaderSettings.lineHeights[it])) },
                        modifier = Modifier.padding(top = 8.dp),
                    )
                }
                Column(Modifier.weight(1f)) {
                    PanelLabel(stringResource(R.string.reader_margins))
                    SegmentedTrack(
                        options = listOf(stringResource(R.string.reader_margins_narrow), stringResource(R.string.reader_spacing_normal), stringResource(R.string.reader_margins_wide)),
                        icons = listOf(R.drawable.ic_margins_narrow, R.drawable.ic_margins_normal, R.drawable.ic_margins_wide),
                        selected = settings.margins,
                        onSelect = { onChange(settings.copy(margins = it)) },
                        modifier = Modifier.padding(top = 8.dp),
                    )
                }
            }
            SwitchRow(stringResource(R.string.reader_justify), settings.justify) { onChange(settings.copy(justify = it)) }
            SwitchRow(stringResource(R.string.reader_hyphenation), settings.hyphenate) { onChange(settings.copy(hyphenate = it)) }
            SwitchRow(stringResource(R.string.reader_two_columns), settings.twoColumns) { onChange(settings.copy(twoColumns = it)) }
            SwitchRow(stringResource(R.string.reader_scroll), settings.scroll) { onChange(settings.copy(scroll = it)) }
            PanelLabel(stringResource(R.string.reader_theme), Modifier.padding(top = 12.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.padding(top = 8.dp)) {
                ReaderTheme.entries.forEach { t ->
                    val on = settings.theme == t
                    // ink-content-begin: the ePub reading themes show the page's own colors, as the reader draws them
                    val (bg, fg) = when (t) {
                        ReaderTheme.Auto -> ink.surface to ink.onSurface
                        ReaderTheme.Light -> Color.White to Color(0xFF152022)
                        ReaderTheme.Sepia -> Color(0xFFF4ECD8) to Color(0xFF5B4636)
                        ReaderTheme.Dark -> Color(0xFF25292A) to Color(0xFFECECEC)
                        ReaderTheme.Black -> Color.Black to Color(0xFFFEFEFE)
                    }
                    // ink-content-end
                    val name = stringResource(
                        when (t) {
                            ReaderTheme.Auto -> R.string.doc_theme_auto
                            ReaderTheme.Light -> R.string.doc_theme_light
                            ReaderTheme.Sepia -> R.string.doc_theme_sepia
                            ReaderTheme.Dark -> R.string.doc_theme_dark
                            ReaderTheme.Black -> R.string.doc_theme_black
                        },
                    )
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .weight(1f)
                            .clickable { onChange(settings.copy(theme = t)) }
                            .semantics(mergeDescendants = true) { role = Role.RadioButton; selected = on; contentDescription = name }
                            .testTag("theme-$t"),
                    ) {
                        val swatch = if (lumen) androidx.compose.foundation.shape.CircleShape else RoundedCornerShape(12.dp)
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = (if (lumen) Modifier.size(48.dp) else Modifier.fillMaxWidth().height(44.dp))
                                .clip(swatch)
                                .background(bg)
                                .border(if (on) 2.dp else 1.dp, if (on) ink.accent else ink.outline, swatch),
                        ) {
                            Text("Aa", style = MaterialTheme.typography.titleMedium.copy(fontFamily = org.inkstead.app.design.ReadingFont), color = fg)
                        }
                        Text(
                            name,
                            style = MaterialTheme.typography.labelSmall,
                            color = if (on) ink.accent else ink.onSurfaceMuted,
                            maxLines = 2,
                            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                            modifier = Modifier.padding(top = 4.dp),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SwitchRow(label: String, on: Boolean, onChange: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .toggleable(value = on, role = Role.Switch, onValueChange = onChange),
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        org.inkstead.inkdesign.InkSwitch(checked = on, onCheckedChange = null)
    }
}
