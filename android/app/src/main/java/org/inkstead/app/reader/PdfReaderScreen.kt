// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.foundation.focusable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.core.DocumentBridge
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.InkEdge
import org.inkstead.app.design.InkPen
import org.inkstead.app.design.inkAwaitPenUp
import org.inkstead.app.design.inkToastHold
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.inkSlideIn
import org.inkstead.app.design.inkSlideOut
import org.inkstead.app.document.DocFiles
import org.inkstead.app.document.DocRect
import org.inkstead.app.document.DocumentNotebook
import org.inkstead.app.document.Highlight
import org.inkstead.app.editor.CanvasColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.CanvasExitCover
import org.inkstead.app.ui.KeyNavigation
import org.inkstead.app.ui.guardActivationKeys
import org.inkstead.app.ui.WidthClass
import org.inkstead.app.ui.trackKeyNavigation
import org.inkstead.app.editor.InkSurfaceView
import org.inkstead.app.editor.rememberCanvasExit
import org.inkstead.app.editor.MessageTexts
import org.inkstead.app.editor.PenBox
import org.inkstead.app.editor.PenBoxActions
import org.inkstead.app.editor.PenPrefs
import org.inkstead.app.editor.ToolTray
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.ViewTransform
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths

/**
 * The PDF reader (DOC-01 to DOC-06, DOC-10, DOC-15): pdfium tiles from the core under the
 * notebook ink surface, so pens, eraser, lasso and undo work as in a notebook. Fingers move and
 * zoom the page in [ReaderTool.Ink]; the other tools put an overlay over the page that takes
 * finger input for selecting text, cutting out an excerpt or filling in a form.
 */
@Composable
fun PdfReaderScreen(repository: InkRepository, item: LibraryItem, startPage: Int?, onBack: () -> Unit) {
    val context = LocalContext.current
    var session by remember(item.path) { mutableStateOf<PdfSession?>(null) }
    var failed by remember(item.path) { mutableStateOf(false) }
    LaunchedEffect(item.path) {
        val opened = runCatching {
            withContext(Dispatchers.IO) {
                val t0 = ReaderTrace.now()
                val doc = DocumentBridge.documents.openDocument(repository.library, item.path)
                val notebook = DocumentNotebook(doc)
                // Page sizes from the cache when this PDF was opened before; otherwise they are
                // guessed from the first page and read in the background (PdfSession).
                PageSizeCache.read(context, item, notebook.pageCount)?.let(notebook::preloadSizes)
                // A `#page=N` link wins; otherwise the last reading position (DOC-01).
                val page = (startPage ?: runCatching { doc.readingPage() }.getOrNull() ?: 0).coerceIn(0, maxOf(0, notebook.pageCount - 1))
                // The ink pages the editor opens first, so it does not wait for them on the main thread.
                notebook.prefetchPage(0)
                notebook.prefetchPage(page)
                ReaderTrace.log("open ms=${ReaderTrace.now() - t0} sizesCached=${notebook.allSizesKnown}")
                Triple(doc, notebook, page)
            }
        }
        opened.onSuccess { (doc, notebook, page) ->
            val t2 = ReaderTrace.now()
            session = PdfSession(context, repository, doc, notebook, page, item.takeIf { it.kind == ItemKind.File })
            ReaderTrace.log("session ms=${ReaderTrace.now() - t2}")
        }.onFailure { failed = true }
    }
    DisposableEffect(item.path) {
        onDispose {
            session?.close()
            repository.changed()
        }
    }
    val s = session
    when {
        s != null -> PdfReader(s, item, onBack)
        failed -> ReaderMessage(stringResource(R.string.doc_open_failed), onBack)
        else -> ReaderMessage(null, onBack)
    }
}

/** A loading spinner or an error, with back. */
@Composable
internal fun ReaderMessage(text: String?, onBack: () -> Unit) {
    val ink = LocalInkColors.current
    BackHandler(onBack = onBack)
    Column(Modifier.fillMaxSize().background(ink.surface).windowInsetsPadding(WindowInsets.safeDrawing)) {
        Row(Modifier.height(60.dp).padding(horizontal = Spacing.s3), verticalAlignment = Alignment.CenterVertically) {
            ReaderButton(R.drawable.ic_back, R.string.back, onClick = onBack)
        }
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            if (text == null) CircularProgressIndicator() else Text(text, color = ink.onSurfaceMuted, modifier = Modifier.padding(Spacing.s6))
        }
    }
}

private enum class Sheet { Export, Margin, GoTo, NotePicker, HideMarginInk, History }

@Composable
private fun PdfReader(session: PdfSession, item: LibraryItem, onBack: () -> Unit) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val controller = session.controller
    val state = session.editorState
    var sidebar by rememberSaveable { mutableStateOf(false) }
    var sidebarTab by rememberSaveable { mutableStateOf(PdfPanel.Contents) }
    var penBoxOpen by remember { mutableStateOf(false) }
    var sheet by remember { mutableStateOf<Sheet?>(null) }
    var editing by remember { mutableStateOf<Highlight?>(null) }
    var pendingExcerpt by remember { mutableStateOf<DocRect?>(null) }
    var pendingMargin by remember { mutableStateOf<Pair<Float, Boolean>?>(null) }
    var transform by remember { mutableStateOf(ViewTransform(1f, 0f, 0f)) }
    var formFocus by remember { mutableIntStateOf(0) }
    var toast by remember { mutableStateOf<String?>(null) }
    var toastSerial by remember { mutableIntStateOf(0) }
    var view by remember { mutableStateOf<InkSurfaceView?>(null) }
    var overflow by remember { mutableStateOf(false) }
    val exit = rememberCanvasExit(onBack)
    // The reader itself holds the keyboard focus, so that after a dialog closes, Enter or Space
    // does not press the first button in the bar (Back), which closed the PDF (C7).
    val rootFocus = remember { FocusRequester() }
    val keyNav = remember { KeyNavigation() }
    LaunchedEffect(sheet) {
        keyNav.navigated = false
        if (sheet == null) runCatching { rootFocus.requestFocus() }
    }

    fun show(text: String) {
        toast = text
        toastSerial++
    }
    // A toast waits while the pen writes, and stays until it lifts (design/motion.md, rule 4).
    var toastReady by remember { mutableStateOf(true) }
    LaunchedEffect(toastSerial) {
        if (toast != null) {
            if (InkPen.down) toastReady = false
            inkAwaitPenUp()
            toastReady = true
            inkToastHold()
            toast = null
        }
    }
    val messages = remember(context) { MessageTexts.load(context) }
    DisposableEffect(controller) {
        controller.onMessage = { show(messages.getValue(it)) }
        onDispose { controller.onMessage = {} }
    }

    // Save ink and the .md when the app goes to the background (PEN-01, DOC-07).
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, session) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_PAUSE) session.save() }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }

    // New highlights, hits or fields change what is drawn under the ink.
    LaunchedEffect(session.lookRevision, session.showFields, session.tool) { view?.refresh() }

    BackHandler {
        when {
            penBoxOpen -> penBoxOpen = false
            state.selection != null -> controller.clearSelection()
            session.tool != ReaderTool.Ink -> session.tool = ReaderTool.Ink
            sidebar -> sidebar = false
            else -> exit.close()
        }
    }

    val failedText = stringResource(R.string.toast_action_failed)
    fun guarded(action: () -> Unit) {
        try {
            action()
        } catch (e: Exception) {
            show(failedText)
        }
    }

    /** Renders the excerpt and appends it to [notePath] (DOC-10). */
    fun excerptTo(area: DocRect, notePath: String) {
        val page = session.currentPage
        controller.saveAll()
        session.run(
            {
                val strokes = runCatching { session.doc.openInkPage(page).strokes() }.getOrDefault(emptyList())
                val png = Excerpts.png(session.doc, page, area, strokes)
                session.doc.excerpt(page, area, png, notePath)
            },
            failed = { show(failedText) },
        ) { path ->
            session.repository.changed()
            show(context.getString(R.string.doc_excerpt_saved, LibraryPaths.stem(path)))
        }
    }

    val pageNumber = session.currentPage
    val penSettings = remember(context) { PenPrefs(context) { show(context.getString(R.string.toast_pen_only)) } }
    val canvasColors = CanvasColors(
        desk = ink.surfaceSunken.toArgb(),
        page = ink.page.toArgb(),
        pageEdge = ink.outline.toArgb(),
        templateLine = ink.templateLine.toArgb(),
        lasso = ink.lasso.toArgb(),
        accent = ink.accent.toArgb(),
        handleFill = ink.surfaceRaised.toArgb(),
    )
    val lookColors = remember(ink) {
        LookColors(
            marginLine = ink.templateLine.toArgb(),
            hit = ink.accent.toArgb(),
            field = (0x1F shl 24) or (ink.accent.toArgb() and 0xFFFFFF),
            note = ink.accent.toArgb(),
        )
    }
    // The page has a PDF page drawn under it; everything it needs is read when a frame is built.
    val backdrop = remember(session) {
        InkSurfaceView.PageBackdrop { t, w, h ->
            val page = session.currentPage
            val size = session.notebook.pageSize(page)
            val look = PageLook(
                paper = android.graphics.Color.WHITE,
                marginWidth = session.notebook.margin(page),
                marginLine = lookColors.marginLine,
                highlights = session.highlights.filter { it.page == page },
                hits = session.hitRects(page),
                hitColor = lookColors.hit,
                fields = if (session.showFields && session.tool != ReaderTool.Form) session.fields.map { it.rect } else emptyList(),
                fieldColor = lookColors.field,
                noteColor = lookColors.note,
                scale = t.scale,
                formValues = if (session.tool != ReaderTool.Form) session.fields else emptyList(),
            )
            session.tiles.frame(page, size.width, size.height, t, w, h, look)
        }
    }

    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .background(ink.surface)
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .focusRequester(rootFocus)
            .focusable()
            .trackKeyNavigation(keyNav)
            .testTag("pdfReader"),
    ) {
        val compact = WidthClass.of(maxWidth).isCompact
        Column(Modifier.fillMaxSize()) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(2.dp),
                modifier = Modifier.fillMaxWidth().height(60.dp).padding(horizontal = Spacing.s2).guardActivationKeys(keyNav),
            ) {
                ReaderButton(R.drawable.ic_back, R.string.back, onClick = exit::close)
                ReaderButton(R.drawable.ic_sidebar, R.string.open_sidebar, pressed = sidebar, tag = "pdfSidebarButton") { sidebar = !sidebar }
                Column(Modifier.weight(1f).padding(horizontal = Spacing.s2)) {
                    Text(session.doc.title(), style = MaterialTheme.typography.titleMedium, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(
                        stringResource(R.string.doc_page_of, pageNumber + 1, session.pageCount),
                        style = MaterialTheme.typography.labelMedium,
                        color = ink.onSurfaceMuted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.clickable { sheet = Sheet.GoTo }.testTag("pageIndicator"),
                    )
                }
                val toggleSelect = { session.tool = if (session.tool == ReaderTool.Select) ReaderTool.Ink else ReaderTool.Select }
                val toggleExcerpt = { session.tool = if (session.tool == ReaderTool.Excerpt) ReaderTool.Ink else ReaderTool.Excerpt }
                val openSearch = {
                    sidebarTab = PdfPanel.Search
                    sidebar = true
                }
                if (compact) {
                    // On a phone the title needs the room: search stays, the rest goes in a menu.
                    ReaderButton(R.drawable.ic_search, R.string.search, tag = "pdfSearchButton", onClick = openSearch)
                    Box {
                        ReaderButton(R.drawable.ic_more, R.string.more, pressed = overflow, tag = "pdfMoreButton") { overflow = true }
                        ReaderOverflowMenu(
                            expanded = overflow,
                            onDismiss = { overflow = false },
                            items = listOf(
                                OverflowItem(R.drawable.ic_undo, R.string.undo, enabled = state.canUndo, tag = "menuUndo") { guarded { controller.undo() } },
                                OverflowItem(R.drawable.ic_redo, R.string.redo, enabled = state.canRedo, tag = "menuRedo") { guarded { controller.redo() } },
                                OverflowItem(R.drawable.ic_highlighter, R.string.doc_tool_select, checked = session.tool == ReaderTool.Select, tag = "toolSelect", onClick = toggleSelect),
                                OverflowItem(R.drawable.ic_scissors, R.string.doc_tool_excerpt, checked = session.tool == ReaderTool.Excerpt, tag = "toolExcerpt", onClick = toggleExcerpt),
                                OverflowItem(R.drawable.ic_margin, R.string.doc_margin_title, tag = "marginButton") { sheet = Sheet.Margin },
                                OverflowItem(R.drawable.ic_share, R.string.doc_export_title, tag = "exportOpen") { sheet = Sheet.Export },
                            ) + listOfNotNull(
                                session.versionHistory?.let {
                                    OverflowItem(R.drawable.ic_history, R.string.history_menu, tag = "versionHistory") {
                                        session.save()
                                        sheet = Sheet.History
                                    }
                                },
                            ),
                        )
                    }
                } else {
                    ReaderButton(R.drawable.ic_undo, R.string.undo, enabled = state.canUndo) { guarded { controller.undo() } }
                    ReaderButton(R.drawable.ic_redo, R.string.redo, enabled = state.canRedo) { guarded { controller.redo() } }
                    ReaderButton(R.drawable.ic_highlighter, R.string.doc_tool_select, pressed = session.tool == ReaderTool.Select, tag = "toolSelect", onClick = toggleSelect)
                    ReaderButton(R.drawable.ic_scissors, R.string.doc_tool_excerpt, pressed = session.tool == ReaderTool.Excerpt, tag = "toolExcerpt", onClick = toggleExcerpt)
                    ReaderButton(R.drawable.ic_search, R.string.search, tag = "pdfSearchButton", onClick = openSearch)
                    ReaderButton(R.drawable.ic_margin, R.string.doc_margin_title, tag = "marginButton") { sheet = Sheet.Margin }
                    ReaderButton(R.drawable.ic_share, R.string.doc_export_title, tag = "exportOpen") { sheet = Sheet.Export }
                    if (session.versionHistory != null) {
                        ReaderButton(R.drawable.ic_history, R.string.history_menu, tag = "versionHistory") {
                            session.save()
                            sheet = Sheet.History
                        }
                    }
                }
            }
            HorizontalDivider(color = ink.outline)
            Row(Modifier.weight(1f)) {
                AnimatedVisibility(sidebar, enter = inkSlideIn(InkEdge.Start, Motion.panel), exit = inkSlideOut(InkEdge.Start, Motion.panel)) {
                    Row(Modifier.fillMaxHeight()) {
                        PdfSidebar(
                            session = session,
                            item = item,
                            tab = sidebarTab,
                            onTab = { sidebarTab = it },
                            onEditHighlight = { h -> session.freshHighlight(h) { editing = it } },
                            modifier = if (compact) Modifier.fillMaxWidth() else Modifier.width(320.dp),
                        )
                        if (!compact) Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                    }
                }
                if (!(compact && sidebar)) {
                    Box(
                        Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            // Select, Excerpt and Form have their own overlays for taps.
                            .highlightTaps(
                                enabled = session.tool == ReaderTool.Ink,
                                session = session,
                                transform = transform,
                                onEditHighlight = { h -> session.freshHighlight(h) { editing = it } },
                            ),
                    ) {
                        AndroidView(
                            factory = { ctx ->
                                InkSurfaceView(ctx, penSettings).apply {
                                    this.backdrop = backdrop
                                    onTransformChanged = { transform = it }
                                    onSwipePage = { step -> session.goToPage(session.currentPage + step) }
                                    session.tiles.onReady = { refresh() }
                                    bind(controller)
                                    view = this
                                    exit.view = this
                                }
                            },
                            update = { v ->
                                v.bind(controller)
                                v.setColors(canvasColors)
                            },
                            onRelease = { v ->
                                session.tiles.onReady = {}
                                v.backdrop = null
                                v.bind(null)
                                view = null
                                exit.view = null
                            },
                            modifier = Modifier.fillMaxSize().testTag("inkSurface"),
                        )
                        CanvasExitCover(exit, ink.surfaceSunken)
                        when (session.tool) {
                            ReaderTool.Select -> SelectionOverlay(
                                session = session,
                                transform = transform,
                                onMessage = ::show,
                                onEditHighlight = { h -> session.freshHighlight(h) { editing = it } },
                                onClip = { area ->
                                    pendingExcerpt = area
                                    sheet = Sheet.NotePicker
                                },
                            )
                            ReaderTool.Excerpt -> ExcerptOverlay(
                                transform = transform,
                                page = pageNumber,
                                onSendToNote = { area ->
                                    pendingExcerpt = area
                                    sheet = Sheet.NotePicker
                                },
                                onCollection = { area -> excerptTo(area, DocFiles.collectionNotePath(item.path)) },
                                onCopy = { area ->
                                    val text = Excerpts.text(session.pageText, area)
                                    if (text.isEmpty()) {
                                        show(context.getString(R.string.doc_no_text))
                                    } else {
                                        copyText(context, text)
                                        show(context.getString(R.string.doc_copied))
                                    }
                                },
                            )
                            ReaderTool.Form -> FormOverlay(session, transform, formFocus)
                            ReaderTool.Ink -> Unit
                        }
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                            modifier = Modifier.align(Alignment.BottomCenter).padding(start = Spacing.s3, end = Spacing.s3, bottom = 18.dp),
                        ) {
                            AnimatedVisibility(visible = toast != null && toastReady, enter = inkSlideIn(InkEdge.Bottom, Motion.toast), exit = inkSlideOut(InkEdge.Bottom, Motion.toast)) { ReaderToast(toast.orEmpty()) }
                            if (session.hasForm && session.fields.isNotEmpty()) {
                                val count = formOrder(session.fields).size
                                FormBar(
                                    filling = session.tool == ReaderTool.Form,
                                    showFields = session.showFields,
                                    onFill = {
                                        formFocus = 0
                                        session.tool = ReaderTool.Form
                                    },
                                    onToggleShow = { session.showFields = !session.showFields },
                                    onPrevious = { if (count > 0) formFocus = (formFocus - 1 + count) % count },
                                    onNext = { if (count > 0) formFocus = (formFocus + 1) % count },
                                    onDone = { session.tool = ReaderTool.Ink },
                                )
                            }
                            if (session.tool == ReaderTool.Ink) {
                                if (penBoxOpen) {
                                    PenBox(
                                        state = state,
                                        actions = PenBoxActions(
                                            onPreset = { controller.applyPreset(it) },
                                            onSavePreset = {
                                                val name = context.getString(R.string.preset_name, state.presets.size + 1)
                                                if (controller.saveCurrentAsPreset(name) != null) show(context.getString(R.string.toast_preset_saved))
                                            },
                                            onDeletePreset = { controller.deletePreset(it) },
                                            onPenType = { controller.setPenType(it) },
                                            onWidth = { controller.setWidth(it) },
                                            onColor = { controller.setColor(it) },
                                            onEraserMode = { if (it != state.eraserMode) controller.toggleEraserMode() },
                                            onEraserSize = { controller.setEraserSize(it) },
                                            onClose = { penBoxOpen = false },
                                        ),
                                    )
                                }
                                ToolTray(
                                    state = state,
                                    compact = compact,
                                    onTool = { tool ->
                                        when {
                                            tool == state.tool && tool.pen != null -> penBoxOpen = !penBoxOpen
                                            tool == state.tool && tool == EditorTool.Eraser -> controller.toggleEraserMode()
                                            else -> {
                                                controller.selectTool(tool)
                                                if (tool == EditorTool.Lasso) penBoxOpen = false
                                            }
                                        }
                                    },
                                    onColor = { controller.setColor(it) },
                                    onOpenPenBox = { penBoxOpen = !penBoxOpen },
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    editing?.let { h ->
        HighlightDialog(
            highlight = h,
            onDismiss = { editing = null },
            onSave = { color, note ->
                session.updateHighlight(h, color, note)
                editing = null
            },
            onCopy = {
                copyText(context, h.quote)
                show(context.getString(R.string.doc_copied))
            },
            onDelete = {
                session.deleteHighlight(h)
                editing = null
            },
        )
    }

    when (sheet) {
        Sheet.Export -> ExportSheet(onDismiss = { sheet = null }) { choice ->
            sheet = null
            show(context.getString(R.string.doc_exporting))
            session.run({ runExport(context, session, item, choice) }, failed = { show(context.getString(R.string.doc_export_failed)) }) { (saved, file) ->
                if (saved != null) {
                    session.repository.changed()
                    show(context.getString(R.string.doc_exported, saved.name))
                }
                if (choice.share) runCatching { shareFile(context, file) }.onFailure { show(failedText) }
            }
        }
        Sheet.Margin -> {
            val width = session.notebook.pageSize(pageNumber).width
            MarginSheet(
                current = session.notebook.margin(pageNumber) / width,
                onDismiss = { sheet = null },
            ) { fraction, all ->
                val pages = if (all) 0 until session.pageCount else pageNumber..pageNumber
                if (fraction == 0f && marginHasInk(session, pageNumber)) {
                    pendingMargin = fraction to all
                    sheet = Sheet.HideMarginInk
                } else {
                    sheet = null
                    session.setMargin(pages, fraction)
                }
            }
        }
        Sheet.HideMarginInk -> HideMarginInkDialog(
            onDismiss = {
                sheet = null
                pendingMargin = null
            },
            onConfirm = {
                pendingMargin?.let { (fraction, all) ->
                    session.setMargin(if (all) 0 until session.pageCount else pageNumber..pageNumber, fraction)
                }
                pendingMargin = null
                sheet = null
            },
        )
        Sheet.History -> session.versionHistory?.let { source ->
            org.inkstead.app.history.VersionHistoryDialog(
                source = source,
                onRestored = {
                    sheet = null
                    session.versionRestored()
                },
                onClose = { sheet = null },
            )
        }
        Sheet.GoTo -> GoToPageDialog(session.pageCount, onDismiss = { sheet = null }) { page ->
            sheet = null
            session.goToPage(page)
        }
        Sheet.NotePicker -> NotePickerDialog(session.repository, onDismiss = { sheet = null; pendingExcerpt = null }) { note ->
            sheet = null
            pendingExcerpt?.let { excerptTo(it, note.path) }
            pendingExcerpt = null
        }
        null -> Unit
    }
}

/** True when the current page has ink right of the PDF page, in the margin (DOC-05). */
private fun marginHasInk(session: PdfSession, page: Int): Boolean {
    val width = session.notebook.pageSize(page).width
    return runCatching { session.doc.openInkPage(page).strokes().any { it.bbox.right > width } }.getOrDefault(false)
}

private class LookColors(val marginLine: Int, val hit: Int, val field: Int, val note: Int)

