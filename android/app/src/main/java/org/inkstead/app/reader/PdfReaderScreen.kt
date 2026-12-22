// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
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
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.runtime.key
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkButton
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.heading
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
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
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.saveable.LocalSaveableStateRegistry
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.Dispatchers
import org.inkstead.app.document.DocumentHandle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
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
import org.inkstead.app.editor.ExcerptPenButton
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.ViewTransform
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import androidx.compose.foundation.layout.absolutePadding
import androidx.compose.ui.layout.onSizeChanged
import org.inkstead.app.display.ToolbarPlacement
import org.inkstead.app.lumen.notebook.LumenTrayBridge
import org.inkstead.app.lumen.notebook.LumenTrayDeviceClass
import org.inkstead.app.lumen.notebook.LumenTrayLayer
import org.inkstead.app.lumen.notebook.LumenTrayLayout
import org.inkstead.app.lumen.notebook.LumenTrayState
import org.inkstead.app.lumen.pdf.LumenPdfLayout
import org.inkstead.app.lumen.pdf.PdfPagesSheet
import org.inkstead.app.lumen.pdf.PdfWritingBar
import org.inkstead.app.lumen.pdf.pdfSubtitle
import org.inkstead.app.lumen.reader.LumenReaderTitle
import androidx.compose.foundation.clickable
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import org.inkstead.app.lumen.pdf.LumenPdfMoreTools
import org.inkstead.app.lumen.pdf.LumenPdfPageBar

/**
 * The PDF reader (DOC-01 to DOC-06, DOC-10, DOC-15): pdfium tiles from the core under the
 * notebook ink surface, so pens, eraser, lasso and undo work as in a notebook. Fingers move and
 * zoom the page in [ReaderTool.Ink]; the other tools put an overlay over the page that takes
 * finger input for selecting text, cutting out an excerpt or filling in a form.
 */
@Composable
fun PdfReaderScreen(repository: InkRepository, item: LibraryItem, startPage: Int?, onBack: () -> Unit) {
    // Leaving composition cancels in-flight opens, drops the prompt and closes the session.
    if (org.inkstead.app.design.LocalAppLocked.current) return
    key(repository, repository.libraryRoot, item.path) {
        PdfOpenScreen(repository, item, startPage, onBack)
    }
}

@Composable
private fun PdfOpenScreen(repository: InkRepository, item: LibraryItem, startPage: Int?, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var session by remember { mutableStateOf<PdfSession?>(null) }
    var failed by remember { mutableStateOf(false) }
    var locked by remember { mutableStateOf(false) }
    var prompt by remember { mutableStateOf<PdfOpenException?>(null) }

    suspend fun open(password: String? = null) {
        failed = false
        prompt = null
        // withContext can discard a successful result if the reader closed during native IO.
        var pending: DocumentHandle? = null
        try {
            val (doc, notebook, page) = withContext(Dispatchers.IO) {
                val t0 = ReaderTrace.now()
                val library = repository.library
                val documents = DocumentBridge.documents
                val original = openReaderPdf(
                    path = item.path,
                    submitted = password,
                    open = { documents.openDocument(library, it) },
                    unlock = { path, input -> documents.openPdfWithPassword(library, path, input) },
                )
                pending = original
                ensureActive()
                val doc = org.inkstead.app.scan.withRecognizedText(library, original)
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
                ensureActive()
                Triple(doc, notebook, page)
            }
            session = PdfSession(context, repository, doc, notebook, page, item.takeIf { it.kind == ItemKind.File })
            pending = null
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: PdfOpenException.Cancelled) {
            onBack()
        } catch (_: PdfOpenException.Locked) {
            locked = true
        } catch (challenge: PdfOpenException) {
            prompt = challenge
        } catch (_: Exception) {
            failed = true
        } finally {
            pending?.let { unused ->
                withContext(NonCancellable + Dispatchers.IO) { runCatching { unused.close() } }
            }
        }
    }
    LaunchedEffect(Unit) { open() }
    DisposableEffect(item.path) {
        onDispose {
            session?.close()
            repository.changed()
        }
    }
    val s = session
    when {
        s != null -> PdfReader(s, item, onBack)
        locked -> ReaderMessage(stringResource(R.string.enc_toast_locked), onBack)
        prompt != null -> {
            BackHandler(onBack = onBack)
            Box(
                Modifier.fillMaxSize().background(LocalInkColors.current.surface)
                    .windowInsetsPadding(WindowInsets.safeDrawing).padding(horizontal = 32.dp),
                contentAlignment = Alignment.Center,
            ) {
                // Also exclude the text field's internal editing state from activity restoration.
                CompositionLocalProvider(LocalSaveableStateRegistry provides null) {
                    PdfPasswordPrompt(
                        path = item.path,
                        wrongPassword = prompt is PdfOpenException.Incorrect,
                        onUnlock = { password ->
                            if (prompt != null) {
                                prompt = null
                                scope.launch { open(password) }
                            }
                        },
                        onCancel = onBack,
                    )
                }
            }
        }
        failed -> ReaderOpenFailed(item.path, onBack) {
            if (failed) {
                failed = false
                scope.launch { open() }
            }
        }
        else -> ReaderOpening(item.path, onBack)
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

/** The bar with Library and the file's name over [content] (`f4_pdf_loading`, `f4_pdf_damaged`). */
@Composable
private fun ReaderStateFrame(path: String, onBack: () -> Unit, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    BackHandler(onBack = onBack)
    Column(Modifier.fillMaxSize().background(ink.surface).windowInsetsPadding(WindowInsets.safeDrawing)) {
        Row(Modifier.height(64.dp).padding(horizontal = Spacing.s3), verticalAlignment = Alignment.CenterVertically) {
            ReaderButton(R.drawable.ic_back, R.string.back, onClick = onBack)
            Text(
                LibraryPaths.fileName(path),
                style = MaterialTheme.typography.titleLarge,
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f).padding(start = Spacing.s2),
            )
        }
        Box(Modifier.fillMaxSize().padding(Spacing.s4), contentAlignment = Alignment.Center) {
            androidx.compose.material3.Surface(
                color = ink.surfaceRaised,
                shape = androidx.compose.foundation.shape.RoundedCornerShape(16.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, ink.outline),
                modifier = Modifier.widthIn(max = 480.dp).fillMaxWidth(),
            ) {
                Column(Modifier.padding(Spacing.s6), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) { content() }
            }
        }
    }
}

/** "Opening Lecture 4.pdf" with a progress bar while the file opens (`f4_pdf_loading`). */
@Composable
internal fun ReaderOpening(path: String, onBack: () -> Unit) {
    ReaderStateFrame(path, onBack) {
        Text(
            stringResource(R.string.reader_opening, LibraryPaths.fileName(path)),
            style = MaterialTheme.typography.titleMedium,
            color = LocalInkColors.current.onSurface,
            modifier = Modifier.semantics { liveRegion = androidx.compose.ui.semantics.LiveRegionMode.Polite }.testTag("readerOpening"),
        )
        androidx.compose.material3.LinearProgressIndicator(
            color = LocalInkColors.current.accent,
            trackColor = LocalInkColors.current.outline,
            modifier = Modifier.fillMaxWidth(),
        )
    }
}

/**
 * "Lecture 4.pdf can't be opened" (`f4_pdf_damaged`): what happened, that the notes made on it are safe, and Close
 * and Try again (stacked full width on phones).
 */
@Composable
internal fun ReaderOpenFailed(path: String, onBack: () -> Unit, onRetry: () -> Unit) {
    val ink = LocalInkColors.current
    val name = LibraryPaths.fileName(path)
    val compact = org.inkstead.app.ui.currentWidthClass().isCompact
    ReaderStateFrame(path, onBack) {
        Text(
            stringResource(R.string.reader_cant_open_title, name),
            style = MaterialTheme.typography.titleMedium,
            color = ink.onSurface,
            modifier = Modifier.semantics { heading() }.testTag("readerOpenFailed"),
        )
        Text(stringResource(R.string.reader_cant_open_line, name, LibraryPaths.fileName(DocFiles.annotationPath(path))), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        Text(stringResource(R.string.reader_cant_open_again), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        if (compact) {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                InkButton(stringResource(R.string.reader_try_again), onRetry, modifier = Modifier.fillMaxWidth().testTag("readerRetry"))
                InkButton(stringResource(R.string.close), onBack, style = InkButtonStyle.Secondary, modifier = Modifier.fillMaxWidth().testTag("readerClose"))
            }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.End), modifier = Modifier.fillMaxWidth()) {
                InkButton(stringResource(R.string.close), onBack, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("readerClose"))
                InkButton(stringResource(R.string.reader_try_again), onRetry, modifier = Modifier.testTag("readerRetry"))
            }
        }
    }
}

private enum class Sheet { Export, ExportPage, GoTo, NotePicker, NoteBeside, HideMarginInk, History }

@Composable
private fun PdfReader(session: PdfSession, item: LibraryItem, onBack: () -> Unit) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val ink = LocalInkColors.current
    val controller = session.controller
    val state = session.editorState
    val fallbackDocs = remember { DocumentSettings(null) }
    val docSettings = org.inkstead.app.ui.LocalAppSettings.current?.documents ?: fallbackDocs
    var sidebar by rememberSaveable { mutableStateOf(false) }
    var sidebarTab by rememberSaveable { mutableStateOf(PdfPanel.Contents) }
    // The Lumen board opens a PDF with the pages closed: the strip waits for the pages button or the two-finger tap.
    val lumenStrip = org.inkstead.app.ui.LocalAppSettings.current?.lumen?.pdf == true
    var showPageStrip by rememberSaveable(item.path) { mutableStateOf(!lumenStrip && docSettings.showPageStrip) }
    LaunchedEffect(docSettings.showPageStrip, lumenStrip) { showPageStrip = !lumenStrip && docSettings.showPageStrip }
    var searchOpen by rememberSaveable { mutableStateOf(false) }
    var inspectorOpen by remember(session) { mutableStateOf(false) }
    var infoOpen by remember(session) { mutableStateOf(false) }
    var marginOpen by remember { mutableStateOf(false) }
    // Margin A3 and A4: how the excerpt pen catches, and the collection beside the page.
    var excerptShape by rememberSaveable { mutableStateOf(ExcerptShape.Loop) }
    var collectionOpen by rememberSaveable { mutableStateOf(false) }
    var collectionRevision by remember { mutableIntStateOf(0) }
    // Mark A1: the selected text and its page, while the flashcard dialog is open.
    var flashcard by remember { mutableStateOf<Pair<String, Int>?>(null) }
    val split = LocalReaderSplit.current
    // Text from an encrypted folder or a locked notebook is not sent to a web search.
    val encryption = org.inkstead.app.encryption.LocalEncryption.current
    val canLookUp = encryption == null ||
        !org.inkstead.app.encryption.EncryptionText.keepsTextOnDevice(encryption.model.status, item)
    var penBoxOpen by remember { mutableStateOf(false) }
    // P1: a tap in the middle of the page hides the bars while reading, as in the ePub reader.
    var chromeHidden by remember { mutableStateOf(false) }
    // P5: the Look up card's words, the web search waiting for its yes, and what search opens on.
    var lookUpWords by remember { mutableStateOf<String?>(null) }
    var webAsk by remember { mutableStateOf<String?>(null) }
    var searchSeed by remember { mutableStateOf<Pair<String, SearchScope>?>(null) }
    // Flow 10: More › Recognize text asks the scan bar to start.
    var recognizeAsk by remember { mutableIntStateOf(0) }
    val canRecognize = remember(session) { org.inkstead.app.scan.canRecognizeScans(session.repository.library) }
    val takeover = remember(item.path) { PdfTakeoverController(item.path, PrefsPdfTakeoverStore(context)) }
    LaunchedEffect(item.path) {
        val file = session.repository.fileOf(item.path)
        if (file != null) {
            val detected = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                PdfExternalAnnotationParser.parseFile(file)
            }
            takeover.setDetected(detected, session.currentPage)
        }
    }
    LaunchedEffect(session.currentPage) {
        takeover.evaluatePage(session.currentPage)
    }
    var sheet by remember { mutableStateOf<Sheet?>(null) }
    // AUD-26 and LRN-16 (Apple #873, HarmonyOS #929): Listen and Make cards from this note, as sheets over the reader
    // (the reader has no room beside the page for them). One at a time.
    val aiSheets = org.inkstead.app.ai.rememberAiSheets(session.repository.library)
    var noteSide by remember { mutableStateOf<org.inkstead.app.study.NoteSide?>(null) }
    val sideScope = rememberCoroutineScope()

    /** Listen to the PDF's recognized text (the core's script); Save as recording keeps it next to the PDF. */
    fun listenToPdf() {
        val service = aiSheets.service ?: return
        session.save()
        noteSide = org.inkstead.app.study.NoteSide.Listen(
            org.inkstead.app.listen.ListenModel(
                context = context,
                service = service,
                audio = runCatching { org.inkstead.app.audio.AudioBridge.support?.library(session.repository.library) }.getOrNull(),
                path = item.path,
                title = item.name,
                notebookId = null,
                conversationOn = runCatching {
                    service.aiState.shows(org.inkstead.app.ai.AiSwitch.Listen) &&
                        service.engineConfig(org.inkstead.app.ai.AiFeature.Summarize).engine != org.inkstead.app.ai.EngineKind.Off
                }.getOrDefault(false),
                key = { runCatching { org.inkstead.app.ai.AiKeyStore(context).key(service.keyId(service.engineConfig(org.inkstead.app.ai.AiFeature.Summarize))) }.getOrNull() },
            ),
        )
    }

    /** Make cards from this PDF: drafts first, the deck named like its folder first. */
    fun makeCardsFromPdf() {
        val service = aiSheets.service ?: return
        session.save()
        sideScope.launch {
            val repo = session.repository
            val key = runCatching { org.inkstead.app.ai.AiKeyStore(context).key(service.keyId(service.engineConfig(org.inkstead.app.ai.AiFeature.Quiz))) }.getOrNull()
            noteSide = org.inkstead.app.study.NoteSide.Cards(
                org.inkstead.app.study.CardsFromNoteModel(service, repo, org.inkstead.app.study.cardDecks(repo), key, note = item, startAtOnce = true),
            )
        }
    }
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

    // The collection beside the page makes the page narrower: fit it again once it has its width.
    LaunchedEffect(collectionOpen) {
        delay(Motion.panel.durationMillis.toLong() + 50)
        view?.fitToWidth()
    }

    // New highlights, hits or fields change what is drawn under the ink.
    LaunchedEffect(session.lookRevision, session.showFields, session.tool) { view?.refresh() }

    BackHandler {
        when {
            inspectorOpen -> inspectorOpen = false
            infoOpen -> infoOpen = false
            chromeHidden -> chromeHidden = false
            penBoxOpen -> penBoxOpen = false
            marginOpen -> marginOpen = false
            collectionOpen -> collectionOpen = false
            searchOpen -> searchOpen = false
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
            collectionRevision++
            show(uiResources.getString(R.string.doc_excerpt_saved, LibraryPaths.stem(path)))
        }
    }

    /** The excerpt pen in or out of the hand; picking it says what it does (Margin A3). */
    fun toggleExcerpt() {
        if (session.tool == ReaderTool.Excerpt) {
            session.tool = ReaderTool.Ink
        } else {
            session.tool = ReaderTool.Excerpt
            if (excerptShape == ExcerptShape.Loop) show(uiResources.getString(R.string.reader_excerpt_pen_hint))
        }
    }

    /** Letting go of the page edge (Margin A2): a margin on every page, or none. */
    fun marginPulled(outcome: MarginPull.Outcome) {
        val all = 0 until session.pageCount
        when (outcome) {
            is MarginPull.Outcome.Add -> {
                session.setMargin(all, outcome.fraction) { view?.fitToWidth() }
                show(uiResources.getString(R.string.reader_margin_added))
            }
            MarginPull.Outcome.Remove -> if (marginHasInk(session, session.currentPage)) {
                pendingMargin = 0f to true
                sheet = Sheet.HideMarginInk
            } else {
                session.setMargin(all, 0f) { view?.fitToWidth() }
                show(uiResources.getString(R.string.reader_margin_removed))
            }
            MarginPull.Outcome.Nothing -> Unit
        }
    }

    val pageNumber = session.currentPage
    val penSettings = remember(context, docSettings) {
        val base = PenPrefs(context) { show(uiResources.getString(R.string.toast_pen_only)) }
        // While reading (P1) a finger never draws; the stylus writes as always.
        object : org.inkstead.app.editor.InkSurfaceView.InputSettings by base {
            override val fingerWrites: Boolean get() = base.fingerWrites && !session.reading
            override val twoFingerUndo: Boolean get() = docSettings.twoFingerTap == PdfTwoFingerTap.Undo
        }
    }
    val lumenPdf = org.inkstead.app.ui.LocalAppSettings.current?.lumen?.pdf == true
    val desk = if (lumenPdf && !org.inkstead.app.design.LocalEink.current) {
        if (ink.surfaceGrouped.luminance() < 0.5f) ink.surfaceGrouped
        else lerp(ink.surfaceGrouped, ink.outlineStrong, 0.22f)
    } else ink.surfaceSunken
    val canvasColors = CanvasColors(
        desk = desk.toArgb(),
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
                paper = android.graphics.Color.WHITE, // ink-content: a PDF page renders on white paper, as the file draws it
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

    /** The page menu of the page grid (Nav A2). */
    fun pageAction(page: Int, action: PageAction) {
        when (action) {
            PageAction.Bookmark -> session.toggleBookmark(page, session.sectionOf(page)?.title ?: uiResources.getString(R.string.doc_page_heading, page + 1))
            PageAction.InsertAfter -> insertPage(session, page, context, ::show)
            PageAction.CopyImage, PageAction.Export -> session.run(
                { PageImages.write(context, session, item, page) },
                failed = { show(failedText) },
            ) { file ->
                if (action == PageAction.CopyImage) {
                    PageImages.copy(context, file)
                    show(uiResources.getString(R.string.doc_copied))
                } else {
                    runCatching { PageImages.share(context, file) }.onFailure { show(failedText) }
                }
            }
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
        val screenWidth = maxWidth
        // Beside a note (Read A3) the pane is about half the screen: the page field, Extra margin
        // and Share move into More so the title keeps its room.
        val narrow = !compact && maxWidth < NARROW_BAR
        // P1: the PDF opens for reading; Annotate brings out the pen tray (and Undo / Redo, P2).
        val annotating = !session.reading
        val toggleAnnotate = {
            session.reading = !session.reading
            chromeHidden = false
            if (session.tool == ReaderTool.Select || session.tool == ReaderTool.Excerpt) session.tool = ReaderTool.Ink
        }
        // P3: Share hands a flattened copy to the share sheet in one tap; More › Export as PDF… has the options.
        val shareCopy = {
            show(uiResources.getString(R.string.doc_exporting))
            val choice = PdfExportOptions(type = ExportType.Flattened, saveNext = false, share = true)
            session.run({ runExport(context, session, item, choice) }, failed = { show(uiResources.getString(R.string.doc_export_failed)) }) { (_, file) ->
                runCatching { shareFile(context, file) }.onFailure { show(failedText) }
            }
        }
        val openSearch = { searchOpen = !searchOpen; marginOpen = false }
        val pageTitle = session.doc.title()
        val toggleBookmark = { session.toggleBookmark(pageNumber, session.sectionOf(pageNumber)?.title ?: uiResources.getString(R.string.doc_page_heading, pageNumber + 1)) }
        val bookmarked = session.isBookmarked(pageNumber)
        val besideOk = split != null && !compact
        val sideBySide = {
            if (split?.besideNote == true) split.close() else sheet = Sheet.NoteBeside
        }
        // Flow 11: the sidebar and the page strip go to the side away from the writing hand, the
        // cards over the page (search, margin) to the other side; the pen box away from the hand.
        val hand = org.inkstead.app.ui.LocalAppSettings.current?.writingHand
        val rtl = androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Rtl
        val panelAtEnd = org.inkstead.app.ui.HandSides.panelAtEnd(hand, rtl)
        val cardAlignment = if (panelAtEnd) Alignment.TopStart else Alignment.TopEnd
        val popover = org.inkstead.app.ui.HandSides.popover(hand)
        val chapter = session.chapterOf(pageNumber)?.title
        val pageOf = stringResource(R.string.doc_page_of, pageNumber + 1, session.pageCount)
        // Lumen (LumenArea.Pdf, board read/pdf.js): one pen tray, the notebook's, docked or floating over the pages;
        // its place is the notebook's own, one per device class through the core.
        val smallestWidth = androidx.compose.ui.platform.LocalConfiguration.current.smallestScreenWidthDp
        val classicPlacement = org.inkstead.app.ui.LocalAppSettings.current?.display?.toolbar?.placement ?: ToolbarPlacement.Floating
        val lumenTray = if (lumenPdf) {
            remember(controller.library, smallestWidth) {
                LumenTrayState(LumenTrayBridge.store(controller.library), LumenTrayDeviceClass.of(smallestWidth), classicPlacement)
            }
        } else {
            null
        }
        // A place set in a notebook or on another device arrives with the synced settings.
        if (lumenTray != null) LaunchedEffect(lumenTray, session.repository.settingsRevision) { lumenTray.refresh() }
        val showsLumenTray = lumenTray != null && annotating && (session.tool == ReaderTool.Ink || session.tool == ReaderTool.Excerpt)
        val applyMargin: (Float, Boolean) -> Unit = { fraction, all ->
            val pages = if (all) 0 until session.pageCount else pageNumber..pageNumber
            if (fraction == 0f && marginHasInk(session, pageNumber)) {
                pendingMargin = fraction to all
                sheet = Sheet.HideMarginInk
            } else {
                session.setMargin(pages, fraction) { view?.fitToWidth() }
            }
        }
        val margins: @Composable (Modifier) -> Unit = { modifier ->
            MarginPanel(
                current = session.notebook.margin(pageNumber) / session.notebook.pageSize(pageNumber).width,
                onApply = applyMargin,
                modifier = modifier,
            )
        }
        val readerPenBox: @Composable () -> Unit = {
            PenBox(
                state = state,
                inPanel = inspectorOpen,
                lumen = lumenPdf,
                actions = PenBoxActions(
                    onPreset = { controller.applyPreset(it) },
                    onSavePreset = { name ->
                        if (controller.saveCurrentAsPreset(name) != null) show(uiResources.getString(R.string.toast_preset_saved))
                    },
                    onDeletePreset = { controller.deletePreset(it) },
                    onPenType = { controller.setPenType(it) },
                    onWidth = { controller.setWidth(it) },
                    onColor = { controller.setColor(it) },
                    onEraserMode = { if (it != state.eraserMode) controller.toggleEraserMode() },
                    onEraserSize = { controller.setEraserSize(it) },
                    onClose = { penBoxOpen = false; inspectorOpen = false },
                    onRenamePreset = { id, name -> if (lumenPdf) controller.renamePreset(id, name) },
                    onMovePreset = { from, to -> if (lumenPdf) controller.movePreset(from, to) },
                ),
            )
        }
        val onReaderTool: (EditorTool) -> Unit = { tool ->
            if (session.tool == ReaderTool.Excerpt) {
                session.tool = ReaderTool.Ink
                controller.selectTool(tool)
            } else when {
                tool == state.tool && tool.pen != null -> penBoxOpen = !penBoxOpen
                tool == state.tool && tool == EditorTool.Eraser -> controller.toggleEraserMode()
                else -> {
                    controller.selectTool(tool)
                    if (tool == EditorTool.Lasso) penBoxOpen = false
                }
            }
        }
        // The annotation tray: today's at the bottom, or (Lumen) the tray inside the notebook's glass with its grip.
        val readerTray: @Composable () -> Unit = {
            ToolTray(
                state = state, compact = compact || narrow,
                extra = { ExcerptPenButton(session.tool == ReaderTool.Excerpt) { toggleExcerpt() } },
                extraSelected = session.tool == ReaderTool.Excerpt,
                onTool = onReaderTool,
                onColor = { controller.setColor(it) },
                onOpenPenBox = { penBoxOpen = !penBoxOpen },
            )
        }
        Column(Modifier.fillMaxSize()) {
            if (!chromeHidden) Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(2.dp),
                modifier = Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = Spacing.s2).guardActivationKeys(keyNav),
            ) {
                ReaderButton(R.drawable.ic_back, R.string.ws_library, tag = "pdfBack", onClick = exit::close)
                if (lumenPdf) LumenReaderTitle(
                    title = item.name,
                    subtitle = pdfSubtitle(pageOf, item.parent),
                    modifier = Modifier.weight(1f).padding(horizontal = Spacing.s2)
                        .heightIn(min = 48.dp).testTag("lumen.pdfTitle")
                        .clickable(onClickLabel = stringResource(R.string.reader_go_to_page_menu)) { sheet = Sheet.GoTo },
                    subtitleTag = "pageIndicator",
                ) else ReaderTitleBlock(
                    context = if (chapter != null) stringResource(R.string.reader_context, chapter, pageOf) else pageOf,
                    title = pageTitle,
                    onContextClick = { sheet = Sheet.GoTo },
                    modifier = Modifier.weight(1f).padding(horizontal = Spacing.s2),
                )
                // "Contents and pages" after the title (`f4_pdf_reader`).
                // Lumen: on a phone the page bar at the bottom has it.
                if (!(lumenPdf && compact) || annotating) ReaderButton(R.drawable.ic_sidebar, R.string.reader_sidebar, pressed = sidebar, tag = "pdfSidebarButton") { sidebar = !sidebar }
                val moreItems = buildList {
                    if (lumenPdf) {
                        if (session.pageCount > 0) add(OverflowItem(
                            R.drawable.ic_sliders, R.string.lumen_pdf_inspector, checked = inspectorOpen, tag = "pdfInspector",
                        ) {
                            inspectorOpen = !inspectorOpen
                            if (compact) sidebar = false
                            penBoxOpen = false
                            marginOpen = false
                        })
                        if (session.pageCount > 0) add(OverflowItem(R.drawable.ic_info, R.string.lumen_pdf_info, tag = "pdfDocumentInfo") { infoOpen = true })
                        add(OverflowItem(R.drawable.ic_bookmark, R.string.doc_tab_bookmarks, tag = "pdfBookmarks") {
                            sidebarTab = PdfPanel.Bookmarks
                            sidebar = true
                        })
                    }
                    if (compact) {
                        // P2: Undo and Redo lead the phone's More while annotating.
                        if (annotating) {
                            add(OverflowItem(R.drawable.ic_undo, R.string.undo, enabled = state.canUndo, tag = "menuUndo") { guarded { controller.undo() } })
                            add(OverflowItem(R.drawable.ic_redo, R.string.redo, enabled = state.canRedo, tag = "menuRedo") { guarded { controller.redo() } })
                        }
                        // Lumen: Annotate and the bookmark are in the page bar.
                        if (!lumenPdf) add(OverflowItem(R.drawable.ic_kb_pen, R.string.reader_annotate, checked = annotating, tag = "toolAnnotate", onClick = toggleAnnotate))
                        if (!lumenPdf) add(OverflowItem(if (bookmarked) R.drawable.ic_bookmark_filled else R.drawable.ic_bookmark, if (bookmarked) R.string.reader_remove_bookmark else R.string.reader_bookmark, tag = "pdfBookmark", onClick = toggleBookmark))
                        add(OverflowItem(R.drawable.ic_share, R.string.reader_share, tag = "exportOpen", onClick = shareCopy))
                    }
                    if (narrow) add(OverflowItem(R.drawable.ic_share, R.string.reader_share, tag = "exportOpen", onClick = shareCopy))
                    // More in the design's order (`f4_pdf_more`): Go to page…, Note side by side, Extra margin…,
                    // Excerpt collection, Recognize text…, Version history. The excerpt pen is in the tray.
                    add(OverflowItem(R.drawable.ic_search, R.string.reader_go_to_page_menu, tag = "menuGoTo") { sheet = Sheet.GoTo })
                    if (besideOk) {
                        add(OverflowItem(R.drawable.ic_kb_columns, if (split?.besideNote == true) R.string.reader_close_note else R.string.reader_note_side_by_side, checked = split?.besideNote == true, tag = "pdfSideBySide", onClick = sideBySide))
                    }
                    add(OverflowItem(R.drawable.ic_margin, R.string.reader_margin_menu, checked = session.notebook.margin(pageNumber) > 0f, tag = "marginMenu") { marginOpen = true; searchOpen = false })
                    add(OverflowItem(R.drawable.ic_grid, R.string.reader_collection_menu, checked = collectionOpen, tag = "menuCollection") {
                        collectionOpen = !collectionOpen
                        searchOpen = false
                        marginOpen = false
                    })
                    // Flow 10: recognize the text of a scan (Result A1, "later from More").
                    if (canRecognize) add(OverflowItem(R.drawable.ic_scan, R.string.scan_recognize, tag = "menuRecognize") { recognizeAsk++ })
                    // AUD-26 (not an AI feature; "As a conversation" is) and LRN-16, as sheets over the reader.
                    if (aiSheets.service != null) add(OverflowItem(R.drawable.ic_play, R.string.listen_title, tag = "pdfListen") { listenToPdf() })
                    if (aiSheets.makesCards) add(OverflowItem(R.drawable.ic_lasso, R.string.cfn_from_this_note, tag = "pdfCardsFromNote") { makeCardsFromPdf() })
                    add(OverflowItem(R.drawable.ic_link, R.string.share_copy_link_item, tag = "menuCopyLink") {
                        val link = org.inkstead.app.core.ItemLink.forPath(item.path, pageNumber + 1)
                        if (org.inkstead.app.core.ItemLink.copy(context, link)) {
                            show(uiResources.getString(R.string.share_link_copied))
                        }
                    })
                    add(OverflowItem(R.drawable.ic_share, R.string.share_export_this_page, tag = "menuExportThisPage") { sheet = Sheet.ExportPage })
                    add(OverflowItem(R.drawable.ic_share, R.string.reader_export_menu, tag = "menuExport") { sheet = Sheet.Export })
                    session.versionHistory?.let {
                        add(OverflowItem(R.drawable.ic_history, R.string.history_menu, tag = "versionHistory") {
                            session.save()
                            sheet = Sheet.History
                        })
                    }
                }
                if (!compact) {
                    // Lumen: the page pill in the page bar says where you are.
                    if (!narrow && !lumenPdf) {
                        PageField(pageNumber + 1, session.pageCount) { sheet = Sheet.GoTo }
                        BarRule()
                    }
                    // P2: Undo and Redo in the bar only while annotating.
                    if (annotating) {
                        ReaderButton(R.drawable.ic_undo, R.string.undo, enabled = state.canUndo) { guarded { controller.undo() } }
                        ReaderButton(R.drawable.ic_redo, R.string.redo, enabled = state.canRedo) { guarded { controller.redo() } }
                        BarRule()
                    }
                    if (!lumenPdf) ReaderButton(R.drawable.ic_kb_pen, R.string.reader_annotate, pressed = annotating, tag = "toolAnnotate", onClick = toggleAnnotate)
                }
                ReaderButton(R.drawable.ic_search, R.string.search, pressed = searchOpen, tag = "pdfSearchButton", onClick = openSearch)
                if (!compact) {
                    ReaderButton(if (bookmarked) R.drawable.ic_bookmark_filled else R.drawable.ic_bookmark, if (bookmarked) R.string.reader_remove_bookmark else R.string.reader_bookmark, pressed = bookmarked, tag = "pdfBookmark", onClick = toggleBookmark)
                    if (!narrow) ReaderButton(R.drawable.ic_share, R.string.reader_share, tag = "exportOpen", onClick = shareCopy)
                }
                Box {
                    ReaderButton(R.drawable.ic_more, R.string.more, pressed = overflow, tag = "pdfMoreButton") { overflow = true }
                    ReaderOverflowMenu(expanded = overflow, onDismiss = { overflow = false }, items = moreItems)
                }
            }
            if (!chromeHidden) HorizontalDivider(color = ink.outline)
            org.inkstead.app.scan.ScanTextBar(session, item, recognizeAsk) { show(it) }
            Row(Modifier.weight(1f)) {
                val panelEdge = if (panelAtEnd) InkEdge.End else InkEdge.Start
                val phoneSheet = lumenPdf && compact
                val panelContent: @Composable () -> Unit = {
                    PdfSidebar(
                        session = session,
                        item = item,
                        tab = sidebarTab,
                        onTab = { sidebarTab = it },
                        onEditHighlight = { h -> session.freshHighlight(h) { editing = it } },
                        onPageMenu = { page, action -> pageAction(page, action) },
                        modifier = if (compact) Modifier.fillMaxWidth() else Modifier.width(if (lumenPdf) 332.dp else 340.dp),
                        onMessage = ::show,
                    )
                }
                if (phoneSheet && sidebar) {
                    val openedAt = remember { session.currentPage }
                    LaunchedEffect(session.currentPage) {
                        if (session.currentPage != openedAt) sidebar = false
                    }
                    PdfPagesSheet(item.name, onClose = { sidebar = false }, content = panelContent)
                }
                val sidePanel: @Composable () -> Unit = {
                    AnimatedVisibility(sidebar && !phoneSheet, enter = inkSlideIn(panelEdge, Motion.panel), exit = inkSlideOut(panelEdge, Motion.panel)) {
                        Row(Modifier.fillMaxHeight()) {
                            if (!compact && panelAtEnd) Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                            panelContent()
                            if (!compact && !panelAtEnd) Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                        }
                    }
                    // Read A1: the page strip on the sidebar's side while the sidebar is closed.
                    if (!compact && !sidebar && showPageStrip && session.pageCount > 1) {
                        if (panelAtEnd) Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                        PageStrip(session, item, onMessage = ::show)
                        if (!panelAtEnd) Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                    }
                }
                if (!panelAtEnd) sidePanel()
                if (lumenPdf || !compact || !sidebar) {
                    // Lumen: the pages inside the room a docked tray leaves, the tray itself over them.
                    var pageArea by remember { mutableStateOf(androidx.compose.ui.geometry.Size.Zero) }
                    val areaDensity = androidx.compose.ui.platform.LocalDensity.current.density
                    Box(
                        Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            // The desk goes on under a docked tray.
                            .then(if (lumenPdf) Modifier.background(desk) else Modifier)
                            .onSizeChanged { pageArea = androidx.compose.ui.geometry.Size(it.width / areaDensity, it.height / areaDensity) },
                    ) {
                        val trayRoom = if (lumenTray != null && showsLumenTray) LumenPdfLayout.room(lumenTray.dock, lumenTray.traySize, LumenTrayLayout.margin(compact || narrow), lumenTray.folded) else LumenPdfLayout.Room()
                        Box(
                            Modifier
                                .fillMaxSize()
                                .absolutePadding(left = trayRoom.left.dp, top = trayRoom.top.dp, right = trayRoom.right.dp, bottom = trayRoom.bottom.dp)
                                // Keep page, text selection and taps in the same coordinate system.
                                // A broad tablet fits a 600 dp page plus the surface's two 24 dp gutters.
                                .then(
                                    if (lumenPdf && !compact && state.currentPage.width <= session.notebook.sizeOrGuess(pageNumber).width) {
                                        Modifier.wrapContentWidth().widthIn(max = 648.dp).fillMaxWidth()
                                    } else Modifier,
                                )
                                // Select, Excerpt and Form have their own overlays for taps.
                                .highlightTaps(
                                    enabled = session.tool == ReaderTool.Ink,
                                    session = session,
                                    transform = transform,
                                    onEditHighlight = { h -> session.freshHighlight(h) { editing = it } },
                                ),
                        ) {
                            val einkMode = org.inkstead.app.design.LocalEink.current
                            AndroidView(
                                factory = { ctx ->
                                    InkSurfaceView(ctx, penSettings).apply {
                                        this.backdrop = backdrop
                                        onTransformChanged = { transform = it }
                                        swipePageVertical = docSettings.pageTurn == PdfPageTurn.Scroll
                                        onSwipePage = { step -> session.goToPage(session.currentPage + step) }
                                        onTwoFingerTap = {
                                            when (docSettings.twoFingerTap) {
                                                PdfTwoFingerTap.Nothing -> true
                                                PdfTwoFingerTap.Undo -> false
                                                PdfTwoFingerTap.TogglePageStrip -> {
                                                    if (compact) {
                                                        sidebar = !sidebar
                                                    } else if (sidebar) {
                                                        sidebar = false
                                                        showPageStrip = true
                                                    } else {
                                                        showPageStrip = !showPageStrip
                                                    }
                                                    true
                                                }
                                            }
                                        }
                                        // P1: a finger long press on words selects them, in reading and in Annotate.
                                        onFingerLongPress = { x, y ->
                                            val t = session.pageText
                                            if (t != null && !t.isEmpty && t.glyphAt(x, y) != null) {
                                                session.selectAt = x to y
                                                session.tool = ReaderTool.Select
                                                true
                                            } else {
                                                false
                                            }
                                        }
                                        // P1: while reading, a finger tap in the middle of the page hides or shows the bars.
                                        onPenTap = { _, _ -> false }
                                        onTap = { x, y ->
                                            val vx = transform.toScreenX(x)
                                            val vy = transform.toScreenY(y)
                                            val middle = vx in width / 3f..width * 2f / 3f && vy in height / 4f..height * 3f / 4f
                                            if (session.reading && middle && session.tool == ReaderTool.Ink) {
                                                chromeHidden = !chromeHidden
                                                true
                                            } else {
                                                false
                                            }
                                        }
                                        session.tiles.onReady = { refresh() }
                                        bind(controller)
                                        view = this
                                        exit.view = this
                                    }
                                },
                                update = { v ->
                                    v.bind(controller)
                                    v.setColors(canvasColors)
                                    v.eInk = einkMode
                                    v.swipePageVertical = docSettings.pageTurn == PdfPageTurn.Scroll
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
                            CanvasExitCover(exit, desk)
                            // Lumen: the scrubber gives way to the tray while annotating.
                            if (!(lumenPdf && annotating)) PageScrubber(session, Modifier.align(Alignment.CenterEnd), lumen = lumenPdf)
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
                                    onSearchFor = { q ->
                                        searchSeed = q to SearchScope.Book
                                        searchOpen = true
                                        session.search(q)
                                    },
                                    onLookUpWords = { q -> lookUpWords = q },
                                    onFlashcard = { q -> flashcard = q to pageNumber },
                                    canLookUp = canLookUp,
                                    onEnd = { session.tool = ReaderTool.Ink },
                                )
                                ReaderTool.Excerpt -> ExcerptOverlay(
                                    transform = transform,
                                    page = pageNumber,
                                    onSendToNote = { area ->
                                        pendingExcerpt = area
                                        sheet = Sheet.NotePicker
                                    },
                                    // An empty path is the collection note `Excerpts - <name>.md`, which the
                                    // core makes the first time; a path it would have to find first.
                                    onCollection = { area -> excerptTo(area, "") },
                                    shape = excerptShape,
                                    onShape = { excerptShape = it },
                                    source = uiResources.getString(R.string.reader_source_page, pageTitle, pageNumber + 1),
                                    onCopy = { area ->
                                        val text = Excerpts.text(session.pageText, area)
                                        if (text.isEmpty()) {
                                            show(uiResources.getString(R.string.doc_no_text))
                                        } else {
                                            copyText(context, text)
                                            show(uiResources.getString(R.string.doc_copied))
                                        }
                                    },
                                )
                                ReaderTool.Form -> FormOverlay(session, transform, formFocus)
                                ReaderTool.Ink -> Unit
                            }
                            // Margin A2: the handle on the page edge, while writing or selecting text.
                            if (LumenPdfLayout.showMarginHandle(lumenPdf, annotating, session.tool)) {
                                val size = session.notebook.pageSize(pageNumber)
                                MarginPullHandle(
                                    transform = transform,
                                    pageWidth = size.width,
                                    pageHeight = size.height,
                                    current = if (size.width > 0f) session.notebook.margin(pageNumber) / size.width else 0f,
                                    onRelease = ::marginPulled,
                                    onOpenPanel = {
                                        marginOpen = true
                                        searchOpen = false
                                    },
                                    hintBottom = if (session.tool == ReaderTool.Ink) 124.dp else 18.dp,
                                    lumen = lumenPdf,
                                )
                            }
                            // Main, Nav A2: an inserted page shows over the PDF page it follows.
                            session.insertedShown?.let { id -> InsertedPageView(session, id, ::show, penSettings, canvasColors) }
                            val writingBar = lumenPdf && annotating
                            if (writingBar && !chromeHidden) {
                                org.inkstead.app.lumen.pdf.PdfBoundBadge(pageNumber, Modifier.align(Alignment.TopStart).padding(Spacing.s2))
                                PdfWritingBar(toggleAnnotate, Modifier.align(Alignment.TopEnd).padding(Spacing.s2))
                            }
                            // Lumen: the bars at the bottom rise over a floating tray low on the page.
                            val barLift = if (lumenTray != null && showsLumenTray) {
                                LumenPdfLayout.lift(lumenTray.dock, pageArea, lumenTray.traySize, LumenTrayLayout.margin(compact || narrow), lumenTray.folded, LumenPdfLayout.BAR_BAND)
                            } else {
                                0f
                            }
                            Column(
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                                modifier = Modifier.align(Alignment.BottomCenter).padding(start = Spacing.s3, end = Spacing.s3, bottom = 18.dp + barLift.dp),
                            ) {
                                AnimatedVisibility(visible = toast != null && toastReady, enter = inkSlideIn(InkEdge.Bottom, Motion.toast), exit = inkSlideOut(InkEdge.Bottom, Motion.toast)) { ReaderToast(toast.orEmpty()) }
                                // Nav A4: after a jump, a way back to the page the reader came from.
                                session.returnPage?.let { back ->
                                    LaunchedEffect(back, pageNumber) {
                                        delay(BACK_PILL_MS)
                                        session.returnPage = null
                                    }
                                    BackToPagePill(back + 1) { session.jumpBack() }
                                }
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
                                        filled = session.fields.count { it.value.isNotBlank() && it.value != "Off" },
                                        total = session.fields.size,
                                    )
                                }
                                if (lumenTray == null && !session.reading && (session.tool == ReaderTool.Ink || session.tool == ReaderTool.Excerpt)) {
                                    if (penBoxOpen && session.tool == ReaderTool.Ink) AwayFromHandBox(popover) { readerPenBox() }
                                    readerTray()
                                }
                                if (lumenPdf && !writingBar && !chromeHidden && session.pageCount > 0) {
                                    LumenPdfPageBar(
                                        page = pageNumber,
                                        count = session.pageCount,
                                        compact = compact,
                                        sidebar = sidebar,
                                        bookmarked = bookmarked,
                                        onPrevious = { session.goToPage(pageNumber - 1) },
                                        onNext = { session.goToPage(pageNumber + 1) },
                                        onPages = {
                                            sidebarTab = PdfPanel.Pages
                                            sidebar = true
                                        },
                                        onAnnotate = toggleAnnotate,
                                        onSidebar = { sidebar = !sidebar },
                                        onBookmark = toggleBookmark,
                                    )
                                }
                            }
                            if (session.tool == ReaderTool.Select) {
                                // Mark A1: the hint while the finger selects text.
                                // Lumen: above the page bar, which stays at the bottom while text is selected.
                                val overBar = if (lumenPdf && !writingBar && !chromeHidden) LumenPdfLayout.BAR_BAND.dp else 0.dp
                                SelectHint(Modifier.align(Alignment.BottomEnd).padding(bottom = overBar).padding(Spacing.s4))
                            }
                            takeover.prompt?.let { p ->
                                PdfExternalTakeoverBanner(
                                    prompt = p,
                                    askAgain = takeover.askAgain,
                                    onAskAgainChange = { takeover.askAgain = it },
                                    onTakeOver = {
                                        session.run(
                                            work = { takeover.takeOverCurrent(session.doc) },
                                            failed = { show(failedText) },
                                        ) { result ->
                                            if (result != null) {
                                                session.reloadHighlights()
                                                view?.refresh()
                                                show(uiResources.getQuantityString(R.plurals.pdf_takeover_done, result.total, result.total))
                                            }
                                        }
                                    },
                                    onDismiss = { takeover.dismissCurrent() },
                                    modifier = Modifier
                                        .align(Alignment.TopCenter)
                                        .padding(Spacing.s4),
                                )
                            }
                            if (searchOpen) {
                                key(searchSeed) {
                                    PdfSearchPanel(
                                        session = session,
                                        compact = compact,
                                        onClose = { searchOpen = false },
                                        onHighlight = { h -> session.freshHighlight(h) { editing = it } },
                                        modifier = Modifier.align(cardAlignment).padding(Spacing.s4).fillMaxHeight(),
                                        initialQuery = searchSeed?.first.orEmpty(),
                                        initialScope = searchSeed?.second ?: SearchScope.Book,
                                    )
                                }
                            }
                            if (marginOpen) {
                                margins(Modifier.align(cardAlignment).padding(Spacing.s4))
                            }
                        }
                        if (lumenTray != null && showsLumenTray) {
                            // Lumen: the tray over the pages, docked on an edge or floating; only its grip moves it.
                            LumenTrayLayer(
                                state = lumenTray,
                                editor = state,
                                compact = compact || narrow,
                                tray = { side, grip, shadow ->
                                    val small = compact || narrow
                                    val phoneRow = small && side == null
                                    val tools = org.inkstead.app.lumen.notebook.lumenTools(small, false, state.tool)
                                    org.inkstead.app.lumen.notebook.LumenToolTray(
                                        tray = lumenTray, state = state, compact = small, tools = tools,
                                        grip = grip, shadow = shadow, onTool = onReaderTool,
                                        onColor = { controller.setColor(it) },
                                        onOpenPenBox = { penBoxOpen = !penBoxOpen },
                                        excerptSelected = session.tool == ReaderTool.Excerpt,
                                        onExcerpt = if (phoneRow) null else ({ toggleExcerpt() }),
                                        moreTools = if (!small) null else ({
                                            LumenPdfMoreTools(state.tool, session.tool == ReaderTool.Excerpt, EditorTool.basic - tools.toSet(), onReaderTool) { toggleExcerpt() }
                                        }),
                                    )
                                },
                                excerptSelected = session.tool == ReaderTool.Excerpt,
                                penCardOpen = penBoxOpen && session.tool == ReaderTool.Ink,
                                penCard = readerPenBox,
                            )
                        }
                        if (lumenPdf && inspectorOpen && session.pageCount > 0) {
                            org.inkstead.app.lumen.pdf.PdfInspector(
                                session = session,
                                item = item,
                                page = pageNumber,
                                onClose = { inspectorOpen = false },
                                onInsert = { paper ->
                                    inspectorOpen = false
                                    if (session.reading) toggleAnnotate()
                                    session.insertPageAfter(pageNumber, paper) { ok ->
                                        show(uiResources.getString(if (ok) R.string.reader_inserted_toast else R.string.toast_action_failed, pageNumber + 1))
                                    }
                                },
                                onMargin = applyMargin,
                                pen = readerPenBox,
                            )
                        }
                        if (lumenPdf && infoOpen && session.pageCount > 0) {
                            org.inkstead.app.lumen.pdf.PdfDocumentInfo(session, item, pageNumber) { infoOpen = false }
                        }
                    }
                }
                // Margin A4: the excerpt collection beside the page.
                if (collectionOpen && !(compact && sidebar)) {
                    val paneWidth = if (compact) screenWidth else (screenWidth * 0.42f).coerceIn(320.dp, 560.dp)
                    if (!compact) Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                    ExcerptCollectionPane(
                        repository = session.repository,
                        notePath = DocFiles.collectionNotePath(item.path),
                        revision = collectionRevision,
                        pdfPath = item.path,
                        onGo = { e -> session.jumpTo(e.page - 1) },
                        onClose = { collectionOpen = false },
                        onMakeNote = { noteTitle, entries ->
                            val folder = LibraryPaths.parentOf(item.path)
                            val title = uiResources.getString(R.string.reader_excerpt_note_title, noteTitle)
                            val body = ExcerptCollection.toMarkdownNote(title, entries)
                            session.run(
                                {
                                    val created = session.repository.library.createNote(folder, title)
                                    val opened = session.repository.library.openNote(created.path)
                                    opened.setText(body)
                                    opened.save()
                                    created
                                },
                                failed = { show(failedText) },
                            ) { created ->
                                session.repository.changed()
                                show(uiResources.getString(R.string.reader_excerpt_note_created, created.name))
                            }
                        },
                        onPickExcerptPen = {
                            session.reading = false
                            session.tool = ReaderTool.Excerpt
                            collectionOpen = false
                        },
                        modifier = Modifier.width(paneWidth).fillMaxHeight(),
                    )
                }
                if (panelAtEnd) sidePanel()
            }
        }
    }

    lookUpWords?.let { words ->
        val notes = session.highlights.count { it.quote.contains(words, true) || it.note.contains(words, true) }
        val definer = remember { canDefine(context) }
        LookUpSheet(
            words = words,
            notes = notes,
            canDefine = definer,
            onDismiss = { lookUpWords = null },
            onBook = {
                lookUpWords = null
                searchSeed = words to SearchScope.Book
                searchOpen = true
                marginOpen = false
                session.search(words)
            },
            onNotes = {
                lookUpWords = null
                searchSeed = words to SearchScope.Notes
                searchOpen = true
                marginOpen = false
            },
            onDefine = {
                lookUpWords = null
                if (!define(context, words)) show(failedText)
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
            if (!webSearch(context, words)) show(failedText)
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
                show(uiResources.getString(R.string.doc_copied))
            },
            // Mark A2: a mark switches between highlight, underline and strikethrough.
            onKind = { kind -> session.setKind(h, kind) { editing = it } },
            // Flashcard from the highlight's words (`f4_pdf_highlight`).
            onFlashcard = h.page?.let { p -> { editing = null; flashcard = h.quote to p } },
            onDelete = {
                session.deleteHighlight(h)
                editing = null
            },
        )
    }

    flashcard?.let { (quote, page) ->
        FlashcardDialog(
            back = quote,
            source = uiResources.getString(R.string.reader_source_page, session.doc.title(), page + 1),
            onDismiss = { flashcard = null },
        ) { front, back ->
            flashcard = null
            session.run({ addSelectionFlashcard(session.repository.library, item.path, front, back, page) }, failed = { show(failedText) }) { path ->
                session.repository.changed()
                show(uiResources.getString(R.string.reader_card_added, LibraryPaths.stem(path)))
            }
        }
    }

    when (sheet) {
        Sheet.Export, Sheet.ExportPage -> {
            val chapterEntry = session.chapterOf(pageNumber)
            val chapterRange = if (chapterEntry != null) session.chapterPages(pageNumber) else null
            val pagesWithNotes = remember(session.highlights, session.lookRevision) {
                PdfExporter.collectPagesWithNotes(session)
            }
            val sourceBytes = remember(item.path) { session.repository.fileOf(item.path)?.length() ?: 0L }
            val lumenShare = org.inkstead.app.ui.LocalAppSettings.current?.lumen?.share == true
            ExportSheet(
                fileName = LibraryPaths.fileName(item.path),
                totalPages = session.pageCount,
                currentPageNumber = pageNumber + 1,
                chapterTitle = chapterEntry?.title,
                chapterRange = chapterRange,
                pagesWithNotes = pagesWithNotes,
                insertedPageCount = session.readingOrder.count { it.isInserted },
                highlightCount = session.highlights.size,
                sourceFileBytes = sourceBytes,
                onDismiss = { sheet = null },
                initialCurrentPageOnly = sheet == Sheet.ExportPage,
            ) { options ->
                sheet = null
                show(uiResources.getString(R.string.doc_exporting))
                session.run({ runExport(context, session, item, options) }, failed = { show(uiResources.getString(R.string.doc_export_failed)) }) { (saved, file) ->
                    if (saved != null) {
                        session.repository.changed()
                        val message = uiResources.getString(R.string.doc_exported, saved.name)
                        show(if (lumenShare) org.inkstead.app.lumen.share.resultText(context, message, file.length()) else message)
                    }
                    if (options.share) runCatching { shareFile(context, file) }.onFailure { show(failedText) }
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
                    session.setMargin(if (all) 0 until session.pageCount else pageNumber..pageNumber, fraction) { view?.fitToWidth() }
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
        Sheet.NoteBeside -> NotePickerDialog(session.repository, title = R.string.reader_side_by_side, onDismiss = { sheet = null }) { note ->
            sheet = null
            split?.openBeside?.invoke(note.path)
        }
        null -> Unit
    }
    // AUD-26 and LRN-16: a sheet on a phone, a dialog on a tablet; Study now goes to Study.
    noteSide?.let { side -> org.inkstead.app.study.NoteSidePanel(side, beside = false, onClose = { noteSide = null }) }
}

/**
 * A pop-up over the page (the pen box) on the side away from the writing hand (flow 11); in the
 * middle while no hand is set. Sides are physical.
 */
@Composable
private fun AwayFromHandBox(side: org.inkstead.app.ui.PopoverSide, content: @Composable () -> Unit) {
    if (side == org.inkstead.app.ui.PopoverSide.Center) {
        content()
        return
    }
    Box(
        contentAlignment = if (side == org.inkstead.app.ui.PopoverSide.Left) androidx.compose.ui.AbsoluteAlignment.CenterLeft else androidx.compose.ui.AbsoluteAlignment.CenterRight,
        modifier = Modifier.fillMaxWidth(),
    ) { content() }
}

/** True when the current page has ink right of the PDF page, in the margin (DOC-05). */
private fun marginHasInk(session: PdfSession, page: Int): Boolean {
    val width = session.notebook.pageSize(page).width
    return runCatching { session.doc.openInkPage(page).strokes().any { it.bbox.right > width } }.getOrDefault(false)
}

private const val BACK_PILL_MS = 8_000L

/** Below this width the PDF bar moves the page field, Extra margin and Share into More. */
private val NARROW_BAR = 760.dp

private class LookColors(val marginLine: Int, val hit: Int, val field: Int, val note: Int)

