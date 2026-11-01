// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.View
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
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
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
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
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.core.DocumentBridge
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.document.HighlightEdits
import org.inkstead.app.document.DocHit
import org.inkstead.app.document.DocumentHandle
import org.inkstead.app.document.EpubCfi
import org.inkstead.app.document.EpubLocation
import org.inkstead.app.document.EpubProgress
import org.inkstead.app.document.Highlight
import org.inkstead.app.document.HighlightColor
import org.inkstead.app.document.ReaderFont
import org.inkstead.app.document.ReaderSettings
import org.inkstead.app.document.ReaderTheme
import org.inkstead.app.document.DarkPages
import org.inkstead.app.document.EpubBidi
import org.inkstead.app.document.EpubPage
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.WidthClass
import org.readium.r2.navigator.html.HtmlDecorationTemplates
import org.readium.r2.navigator.preferences.Color as ReadiumColor
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkColor
import org.inkstead.app.library.LibraryItem
import org.json.JSONObject
import org.readium.r2.navigator.Decoration
import org.readium.r2.navigator.epub.EpubNavigatorFactory
import org.readium.r2.navigator.epub.EpubNavigatorFragment
import org.readium.r2.navigator.epub.EpubPreferences
import org.readium.r2.navigator.preferences.FontFamily
import org.readium.r2.navigator.preferences.Theme
import org.readium.r2.shared.publication.Link
import org.readium.r2.shared.publication.Locator
import org.readium.r2.shared.publication.Publication
import org.readium.r2.shared.publication.services.locateProgression
import org.readium.r2.shared.publication.services.positions
import org.readium.r2.shared.util.AbsoluteUrl
import org.readium.r2.shared.util.Url
import org.readium.r2.shared.util.asset.AssetRetriever
import org.readium.r2.shared.util.http.DefaultHttpClient
import org.readium.r2.streamer.PublicationOpener
import org.readium.r2.streamer.parser.DefaultPublicationParser

/**
 * The EPUB reader (DOC-08, DOC-09) on the Readium Kotlin navigator. Readium reads the file in
 * the library; the reading position and the highlights go to the core, so they land in
 * `Book.epub.md` and reach the other devices. Typography stays on this device (Q-DOC-8).
 */
@Composable
fun EpubReaderScreen(repository: InkRepository, item: LibraryItem, onBack: () -> Unit) {
    val context = LocalContext.current
    var opened by remember(item.path) { mutableStateOf<OpenedBook?>(null) }
    var failed by remember(item.path) { mutableStateOf(false) }
    LaunchedEffect(item.path) {
        val file = repository.fileOf(item.path)
        if (file == null || !file.isFile) {
            failed = true
            return@LaunchedEffect
        }
        runCatching { openBook(context, repository, item, file) }
            .onSuccess { opened = it }
            .onFailure { failed = true }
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
        book != null -> EpubReader(book, onBack)
        failed -> ReaderMessage(stringResource(R.string.doc_open_failed), onBack)
        else -> ReaderMessage(null, onBack)
    }
}

internal class OpenedBook(
    val item: LibraryItem,
    val publication: Publication,
    val doc: DocumentHandle,
    val start: Locator?,
    val totalPositions: Int,
)

private suspend fun openBook(context: Context, repository: InkRepository, item: LibraryItem, file: File): OpenedBook = withContext(Dispatchers.IO) {
    val http = DefaultHttpClient()
    val assets = AssetRetriever(context.contentResolver, http)
    val parser = DefaultPublicationParser(context, http, assets, pdfFactory = null)
    val asset = assets.retrieve(file).getOrNull() ?: throw IllegalStateException("Not an EPUB")
    val publication = PublicationOpener(parser).open(asset, allowUserInteraction = false).getOrNull()
        ?: throw IllegalStateException("Cannot open the EPUB")
    val doc = DocumentBridge.documents.openDocument(repository.library, item.path)
    val position = runCatching { doc.epubPosition() }.getOrNull()
    val start = position?.let { locatorOf(publication, it) }
    val total = runCatching { publication.positions().size }.getOrDefault(0)
    OpenedBook(item, publication, doc, start, total)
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

private enum class EpubPanel { Contents, Annotations, Search }

@Composable
private fun EpubReader(book: OpenedBook, onBack: () -> Unit) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val activity = context as? FragmentActivity
    val dark = ink.surface.luminance() < 0.5f
    val darkPages = LocalAppSettings.current?.darkPages ?: DarkPages.Paper
    val prefs = remember { context.getSharedPreferences("inkstead-reader", Context.MODE_PRIVATE) }
    var settings by remember(book.item.path) { mutableStateOf(ReaderSettings.decode(prefs.getString(book.item.path, null))) }
    // The page follows the app theme and "Pages in dark theme" live, unless a theme was picked.
    val page = EpubPage.resolve(settings.theme, dark, darkPages)
    val tinted = page == EpubPage.Tinted
    var panel by rememberSaveable { mutableStateOf<EpubPanel?>(null) }
    var showType by remember { mutableStateOf(false) }
    var navigator by remember { mutableStateOf<EpubNavigatorFragment?>(null) }
    var locator by remember { mutableStateOf(book.start) }
    var highlights by remember { mutableStateOf<List<Highlight>>(emptyList()) }
    var editing by remember { mutableStateOf<Highlight?>(null) }
    var hits by remember { mutableStateOf<List<DocHit>>(emptyList()) }
    val containerId = remember { View.generateViewId() }

    LaunchedEffect(book) { highlights = withContext(Dispatchers.IO) { runCatching { book.doc.highlights() }.getOrDefault(emptyList()) } }

    // Save the place when the app goes to the background.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, book) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE) scope.launch(Dispatchers.IO) { runCatching { book.doc.save() } }
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }

    BackHandler {
        when {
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

    suspend fun highlightSelection(color: HighlightColor) {
        val nav = navigator ?: return
        val selection = nav.currentSelection() ?: return
        val loc = selection.locator
        val location = epubLocationOf(loc)
        val quote = loc.text.highlight.orEmpty()
        val h = withContext(Dispatchers.IO) {
            runCatching { book.doc.addHighlight(null, emptyList(), location.cfi, quote, color.hex, "").also { book.doc.save() } }.getOrNull()
        }
        nav.clearSelection()
        if (h != null) highlights = highlights + h
    }

    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .background(ink.surface)
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .testTag("epubReader"),
    ) {
        val compact = WidthClass.of(maxWidth).isCompact
        Column(Modifier.fillMaxSize()) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth().height(60.dp).padding(horizontal = Spacing.s2),
            ) {
                ReaderButton(R.drawable.ic_back, R.string.back, onClick = onBack)
                ReaderButton(R.drawable.ic_sidebar, R.string.open_sidebar, pressed = panel != null) {
                    panel = if (panel == null) EpubPanel.Contents else null
                }
                Text(
                    book.publication.metadata.title ?: book.item.name,
                    style = MaterialTheme.typography.titleMedium,
                    color = ink.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f).padding(horizontal = Spacing.s2),
                )
                ReaderButton(R.drawable.ic_highlighter, R.string.doc_highlight_selection, tag = "epubHighlight") {
                    scope.launch { highlightSelection(HighlightColor.Default) }
                }
                ReaderButton(R.drawable.ic_search, R.string.search) { panel = EpubPanel.Search }
                ReaderButton(R.drawable.ic_text_size, R.string.doc_typography, pressed = showType, tag = "epubType") { showType = !showType }
            }
            HorizontalDivider(color = ink.outline)
            Row(Modifier.weight(1f)) {
                panel?.let { p ->
                    EpubSidebar(
                        book = book,
                        panel = p,
                        onPanel = { panel = it },
                        highlights = highlights,
                        hits = hits,
                        onSearch = { q ->
                            scope.launch {
                                hits = withContext(Dispatchers.IO) { runCatching { book.doc.search(q, PdfSession.SEARCH_LIMIT) }.getOrDefault(emptyList()) }
                            }
                        },
                        onGo = { link ->
                            navigator?.go(link)
                            if (compact) panel = null
                        },
                        onHit = { hit ->
                            val link = linkOf(book.publication, hit.href, null)
                            val loc = link?.let { book.publication.locatorFromLink(it) }
                            if (loc != null) {
                                navigator?.go(loc.copy(text = Locator.Text(highlight = org.inkstead.app.library.Snippets.plain(hit.snippet))))
                            }
                            if (compact) panel = null
                        },
                        onHighlight = { h ->
                            locatorOf(book.publication, h)?.let { navigator?.go(it) }
                            // The note as it is now, also when another device changed it.
                            scope.launch { editing = withContext(Dispatchers.IO) { HighlightEdits.fresh(book.doc, h) } }
                        },
                        modifier = if (compact) Modifier.fillMaxWidth() else Modifier.width(320.dp),
                    )
                    if (!compact) Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                }
                if (!(compact && panel != null)) {
                    Box(Modifier.weight(1f).fillMaxHeight()) {
                        if (activity == null) {
                            Text(stringResource(R.string.doc_open_failed), modifier = Modifier.align(Alignment.Center))
                        } else {
                            AndroidView(
                                factory = { ctx -> FragmentContainerView(ctx).apply { id = containerId } },
                                modifier = Modifier.fillMaxSize().testTag("epubNavigator"),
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
                                    configuration = navigatorConfiguration(page),
                                    listener = object : EpubNavigatorFragment.Listener {
                                        override fun onExternalLinkActivated(url: AbsoluteUrl) {
                                            runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url.toString()))) }
                                        }
                                    },
                                )
                                val fragment = factory.instantiate(context.classLoader, EpubNavigatorFragment::class.java.name) as EpubNavigatorFragment
                                fm.commitNow(allowStateLoss = true) { replace(containerId, fragment, EPUB_TAG) }
                                navigator = fragment
                                onDispose {
                                    navigator = null
                                    runCatching { fm.commitNow(allowStateLoss = true) { remove(fragment) } }
                                }
                            }
                        }
                        // "Page 112 of 340 · 33%" (DOC-08).
                        val loc = locator
                        if (loc != null) {
                            val page = EpubProgress.page(loc.locations.position, book.totalPositions)
                            val percent = EpubProgress.percent((loc.locations.totalProgression ?: 0.0).toFloat())
                            Text(
                                if (page != null) stringResource(R.string.doc_epub_progress, page, book.totalPositions, percent) else stringResource(R.string.doc_percent, percent),
                                style = MaterialTheme.typography.labelMedium,
                                color = ink.onSurfaceMuted,
                                modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 6.dp).testTag("epubProgress"),
                            )
                        }
                    }
                }
            }
        }
        if (showType) {
            TypographySheet(settings, onDismiss = { showType = false }) {
                touched = true
                settings = it
            }
        }
    }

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

internal const val EPUB_TAG = "inkstead-epub"

/**
 * Highlights at the page's opacity, and the per-paragraph direction CSS ([EpubBidi]). Readium
 * adds every template stylesheet to each chapter it loads, so the CSS rides along with the
 * highlight template.
 */
private fun navigatorConfiguration(page: EpubPage): EpubNavigatorFragment.Configuration {
    val alpha = EpubPage.highlightAlpha(page)
    val templates = HtmlDecorationTemplates.defaultTemplates(alpha = alpha)
    val highlight = templates[Decoration.Style.Highlight::class]
    if (highlight != null) {
        templates[Decoration.Style.Highlight::class] = highlight.copy(stylesheet = listOfNotNull(highlight.stylesheet, EpubBidi.css).joinToString("\n"))
    }
    return EpubNavigatorFragment.Configuration { decorationTemplates = templates }
}

private fun Color.luminance(): Float = 0.2126f * red + 0.7152f * green + 0.0722f * blue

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
    },
    publisherStyles = font == ReaderFont.Publisher && lineHeight == null,
    lineHeight = lineHeight?.toDouble(),
    scroll = scroll,
)

@Composable
private fun EpubSidebar(
    book: OpenedBook,
    panel: EpubPanel,
    onPanel: (EpubPanel) -> Unit,
    highlights: List<Highlight>,
    hits: List<DocHit>,
    onSearch: (String) -> Unit,
    onGo: (Link) -> Unit,
    onHit: (DocHit) -> Unit,
    onHighlight: (Highlight) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    Surface(color = ink.surface, modifier = modifier.fillMaxHeight().testTag("epubSidebar")) {
        Column {
            ReaderTabs(
                tabs = EpubPanel.entries,
                selected = panel,
                label = {
                    stringResource(
                        when (it) {
                            EpubPanel.Contents -> R.string.doc_tab_contents
                            EpubPanel.Annotations -> R.string.doc_tab_annotations
                            EpubPanel.Search -> R.string.search
                        },
                    )
                },
                onSelect = onPanel,
                modifier = Modifier.padding(Spacing.s3),
            )
            when (panel) {
                EpubPanel.Contents -> {
                    val toc = remember(book) { flatten(book.publication.tableOfContents, 0) }
                    LazyColumn(Modifier.fillMaxSize()) {
                        items(toc) { (link, level) ->
                            Text(
                                link.title ?: link.href.toString(),
                                style = if (level == 0) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyMedium,
                                color = ink.onSurface,
                                maxLines = 2,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = 44.dp)
                                    .clickable { onGo(link) }
                                    .padding(start = Spacing.s4 + 16.dp * level.coerceAtMost(6), end = Spacing.s4, top = 10.dp, bottom = 10.dp),
                            )
                        }
                    }
                }
                EpubPanel.Annotations -> LazyColumn(Modifier.fillMaxSize()) {
                    items(highlights, key = { it.id }) { h ->
                        Row(Modifier.fillMaxWidth().clickable { onHighlight(h) }.padding(horizontal = Spacing.s4, vertical = Spacing.s2)) {
                            Box(Modifier.width(4.dp).heightIn(min = 36.dp).background(Color(InkColor.toArgb(h.color))))
                            Column(Modifier.padding(start = Spacing.s3)) {
                                Text(h.quote, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, maxLines = 3, overflow = TextOverflow.Ellipsis)
                                if (h.note.isNotBlank()) Text(h.note, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 2)
                            }
                        }
                    }
                }
                EpubPanel.Search -> {
                    var query by rememberSaveable { mutableStateOf("") }
                    OutlinedTextField(
                        value = query,
                        onValueChange = { query = it },
                        singleLine = true,
                        placeholder = { Text(stringResource(R.string.doc_search_hint)) },
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                        keyboardActions = KeyboardActions(onSearch = { onSearch(query) }),
                        modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s3),
                    )
                    LazyColumn(Modifier.fillMaxSize()) {
                        items(hits) { hit ->
                            Text(
                                snippetText(hit.snippet),
                                style = MaterialTheme.typography.bodyMedium,
                                color = ink.onSurface,
                                maxLines = 3,
                                modifier = Modifier.fillMaxWidth().clickable { onHit(hit) }.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                            )
                        }
                    }
                }
            }
        }
    }
}

private fun flatten(links: List<Link>, level: Int): List<Pair<Link, Int>> =
    links.flatMap { listOf(it to level) + flatten(it.children, level + 1) }

/** Font size, theme, font, line height and scroll mode (DOC-08). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun TypographySheet(settings: ReaderSettings, onDismiss: () -> Unit, onChange: (ReaderSettings) -> Unit) {
    ModalBottomSheet(onDismissRequest = onDismiss, modifier = Modifier.testTag("typographySheet")) {
        Column(Modifier.padding(horizontal = Spacing.s6).padding(bottom = Spacing.s6), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.doc_font_size), style = MaterialTheme.typography.labelLarge, modifier = Modifier.weight(1f))
                TextButton(onClick = { onChange(settings.withFontStep(-1)) }) { Text("A−") }
                Text(stringResource(R.string.doc_percent, settings.fontPercent), modifier = Modifier.testTag("fontPercent"))
                TextButton(onClick = { onChange(settings.withFontStep(1)) }) { Text("A+") }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.horizontalScroll(rememberScrollState())) {
                ReaderTheme.entries.forEach { t ->
                    FilterChip(
                        selected = settings.theme == t,
                        onClick = { onChange(settings.copy(theme = t)) },
                        label = {
                            Text(
                                stringResource(
                                    when (t) {
                                        ReaderTheme.Auto -> R.string.doc_theme_auto
                                        ReaderTheme.Light -> R.string.doc_theme_light
                                        ReaderTheme.Sepia -> R.string.doc_theme_sepia
                                        ReaderTheme.Dark -> R.string.doc_theme_dark
                                        ReaderTheme.Black -> R.string.doc_theme_black
                                    },
                                ),
                            )
                        },
                    )
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                ReaderFont.entries.forEach { f ->
                    FilterChip(
                        selected = settings.font == f,
                        onClick = { onChange(settings.copy(font = f)) },
                        label = {
                            Text(
                                stringResource(
                                    when (f) {
                                        ReaderFont.Publisher -> R.string.doc_font_publisher
                                        ReaderFont.Serif -> R.string.doc_font_serif
                                        ReaderFont.Sans -> R.string.doc_font_sans
                                    },
                                ),
                            )
                        },
                    )
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                FilterChip(selected = settings.lineHeight == null, onClick = { onChange(settings.copy(lineHeight = null)) }, label = { Text(stringResource(R.string.doc_line_height_auto)) })
                ReaderSettings.lineHeights.forEach { lh ->
                    FilterChip(selected = settings.lineHeight == lh, onClick = { onChange(settings.copy(lineHeight = lh)) }, label = { Text(lh.toString()) })
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                FilterChip(selected = !settings.scroll, onClick = { onChange(settings.copy(scroll = false)) }, label = { Text(stringResource(R.string.doc_pages_mode)) })
                FilterChip(selected = settings.scroll, onClick = { onChange(settings.copy(scroll = true)) }, label = { Text(stringResource(R.string.doc_scroll_mode)) })
            }
        }
    }
}
