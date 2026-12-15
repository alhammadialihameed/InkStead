// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.ui.layout.onSizeChanged
import org.inkstead.app.lumen.markdown.liveHeadingGutter
import org.inkstead.app.lumen.markdown.liveTaskBoxes
import androidx.compose.ui.semantics.role
import androidx.compose.foundation.selection.selectableGroup
import org.inkstead.inkdesign.rememberFoldWatch
import org.inkstead.inkdesign.LinkSuggestionsTokens
import org.inkstead.inkdesign.InkToolbarToggle
import org.inkstead.inkdesign.InkToolbarButton
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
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
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.lumen.markdown.LiveLines
import org.inkstead.app.lumen.markdown.LiveTableEditing
import org.inkstead.app.lumen.markdown.LiveTables
import org.inkstead.app.lumen.markdown.MarkdownGlyph
import org.inkstead.app.lumen.markdown.painter
import org.inkstead.app.collab.authorTint
import org.inkstead.app.collab.peerCursors
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkEdge
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.sheetSurface
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.design.inkSlideIn
import org.inkstead.app.design.inkSlideOut
import org.inkstead.app.document.DocFiles
import org.inkstead.app.document.WebNoteChangesSheet
import org.inkstead.app.document.WebNoteRefreshBar
import org.inkstead.app.document.WebNoteSaver
import org.inkstead.app.document.WebNoteText
import org.inkstead.app.document.WebRefreshResult
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.graph.GraphDialog
import org.inkstead.app.graph.GraphFollow
import org.inkstead.app.graph.GraphNode
import org.inkstead.app.graph.GraphNodeKind
import org.inkstead.app.graph.GraphPanel
import org.inkstead.app.history.HistoryBridge
import org.inkstead.app.history.VersionHistoryDialog
import org.inkstead.app.history.versionMoment
import org.inkstead.app.knowledge.DailyNoteHeader
import org.inkstead.app.knowledge.InsertTemplateFlow
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkTextField
import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.knowledge.KnowledgeNav
import org.inkstead.app.knowledge.KnowledgeRoutes
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.dailyDateOf
import org.inkstead.app.knowledge.knowledge
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.LinkRef
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.MdSpan
import org.inkstead.app.library.MdSpanKind
import org.inkstead.app.library.NoteProperty
import org.inkstead.app.knowledge.BaseLook
import org.inkstead.app.knowledge.BlockInsert
import org.inkstead.app.knowledge.BlockSegments
import org.inkstead.app.knowledge.FrontMatter
import org.inkstead.app.library.NoteSession
import org.inkstead.app.library.NoteView
import org.inkstead.app.library.TextEdit
import org.inkstead.app.selection.SelectionText
import org.inkstead.app.selection.SelectionToolCall
import org.inkstead.app.selection.SelectionToolsHost
import org.inkstead.app.selection.rememberSelectionMenuLabels
import org.inkstead.app.selection.selectionTools
import org.inkstead.app.study.CardMarkGutter
import org.inkstead.app.study.CardMarkIcons
import org.inkstead.app.tasks.ChecklistView
import org.inkstead.app.tasks.Reminders
import org.inkstead.app.tasks.TaskDatePicker
import org.inkstead.app.tasks.TaskLine
import org.inkstead.app.tasks.applyNaturalDate
import org.inkstead.app.tasks.currentLine
import org.inkstead.app.tasks.isChecklist
import org.inkstead.app.tasks.naturalDateIn
import org.inkstead.app.tasks.replaceLine
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.OpenDoc
import org.inkstead.app.ui.PlaceholderScreen
import org.inkstead.app.ui.WidthClass
import org.inkstead.app.ui.folderLabel
import org.inkstead.app.ui.iconFor
import org.inkstead.app.ui.isolate
import org.inkstead.app.workspace.noteDropTarget

/** Where the editor sends the user. */
class NoteNavigation(
    val onBack: () -> Unit,
    /** Opens a library item (note, notebook) from a link or a backlink; [line] for notes. */
    val onOpenPath: (path: String, line: Int?) -> Unit,
    val onTag: (String) -> Unit,
    val onTagBoard: ((String) -> Unit)? = null,
)

/**
 * The Markdown editor (MD-01): the title bar, the text in source or live preview, or the reading
 * view, the formatting bar, wikilink completion, and the outline and info panels.
 */
@Composable
fun MarkdownEditorScreen(
    repository: InkRepository,
    settings: AppSettings,
    path: String,
    line: Int?,
    dark: Boolean,
    navigation: NoteNavigation,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val snackbar = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    // Lumen's document tabs on a tablet keep the note open behind its tab (NoteTabSessions); null everywhere else.
    val tabs = org.inkstead.app.lumen.markdown.LocalNoteTabSessions.current?.takeIf { settings.lumen.markdown }
    val encryption = org.inkstead.app.encryption.LocalEncryption.current?.model
    val encrypted = org.inkstead.app.lumen.markdown.isEncryptedNotePath(path, encryption?.status)
    if (encrypted && org.inkstead.app.lumen.markdown.lockedSinceOpened(repository, path)) {
        // Locked while its tab was open: nothing of the note shows, and its editor leaves so the note closes.
        Box(modifier.fillMaxSize().background(LocalInkColors.current.surface).testTag("noteTabLocked"))
        return
    }
    val saveFailed: (Throwable) -> Unit = { scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.toast_note_save_failed)) } }
    // A lock and unlock can arrive in one frame, without composing the cover.
    val generation = if (encrypted) repository.encryptionRevision else 0
    val opened = remember(path, tabs, generation) {
        if (tabs != null) {
            tabs.acquire(path)?.let { it.session to it.saver }
        } else {
            runCatching { repository.openNote(path) { saveFailed(it) } }.getOrNull()
        }
    }
    if (opened == null) {
        BackHandler(onBack = navigation.onBack)
        PlaceholderScreen(text = stringResource(R.string.note_error))
        return
    }
    val (session, saver) = opened
    // A kept note first takes in what changed while its tab was in the back, so the caret lands on the same words.
    val caughtUp = remember(session) {
        runCatching { tabs?.let { org.inkstead.app.lumen.markdown.NoteTabSessions.catchUp(session, it.place(path)) } }
    }
    val place = caughtUp.getOrNull()
    val view = androidx.compose.ui.platform.LocalView.current
    DisposableEffect(session, generation) {
        session.onSaved = { view.post { org.inkstead.app.a11y.Announcer.saved(view) } }
        tabs?.onSaveFailed = saveFailed
        onDispose {
            session.onSaved = {}
            tabs?.resetSaveFailed(saveFailed)
            if (tabs != null) {
                // The tab only goes to the back: what is pending is saved now, and the note stays open with its undo.
                tabs.leave(path, session)
            } else if (session.retiredByLock) {
                session.clearAfterLock()
                saver.shutdown()
            } else {
                saver.shutdown()
                // Closing the note saves a version when it changed (ORG-12).
                HistoryBridge.checkpointLater(repository.library, session.path)
                // "Untitled" becomes the first heading once the note has one.
                repository.nameFromHeading(session.path, uiResources.getString(R.string.new_note_name))
            }
        }
    }
    if (caughtUp.isFailure) {
        BackHandler(onBack = navigation.onBack)
        PlaceholderScreen(text = stringResource(R.string.note_error))
        return
    }
    LaunchedEffect(session) {
        runCatching { repository.markRecent(path) }
        repository.setPosition(path, null)
        repository.changed()
    }
    // Save when the app goes to the background.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, session) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_PAUSE) session.flush() }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    androidx.compose.runtime.key(session) {
        NoteEditor(
            repository, settings, session, line, dark, snackbar, navigation, modifier,
            place = place,
            onPlace = tabs?.let { t -> { p: org.inkstead.app.lumen.markdown.NoteTabPlace -> t.setPlace(path, p, session) } },
        )
    }
}

/** What the formatting bar puts before a line: a heading, a quote or a list. */
private val LINE_MARK = Regex("^\\s*(#{1,6}|>|[-*+]( \\[.])?|\\d+[.)]) $")

/** Where the caret starts when a note opens: on [line], at the end of a new empty note, or at 0. */
internal fun initialNoteCursor(text: String, line: Int?): Int =
    line?.let { MarkdownEditing.offsetOfLine(text, it) }
        ?: if (org.inkstead.app.lumen.markdown.LumenMarkdownText.isEmptyNote(text)) text.length else 0

/** A jumped-to line or a brand-new empty note takes the cursor right away on both phones and tablets. */
internal fun shouldAutoFocusOnOpen(text: String, line: Int?, view: NoteView): Boolean =
    view != NoteView.Reading && (line != null || org.inkstead.app.lumen.markdown.LumenMarkdownText.isEmptyNote(text))

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun NoteEditor(
    repository: InkRepository,
    settings: AppSettings,
    session: NoteSession,
    line: Int?,
    dark: Boolean,
    snackbar: SnackbarHostState,
    navigation: NoteNavigation,
    modifier: Modifier,
    place: org.inkstead.app.lumen.markdown.NoteTabPlace? = null,
    onPlace: ((org.inkstead.app.lumen.markdown.NoteTabPlace) -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val uiLocale = androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
    val scope = rememberCoroutineScope()
    val path = session.path
    val initialCursor = initialNoteCursor(session.text, line)
    // A tab coming back to the front opens where it was left, unless it was opened on a line (a link, a search hit).
    val initialSelection = place?.takeIf { line == null }?.within(session.text.length)
        ?.let { TextRange(it.selStart, it.selEnd) } ?: TextRange(initialCursor)
    var value by remember(session) { mutableStateOf(TextFieldValue(session.text, initialSelection)) }
    // Lumen's live tables: what is typed in a cell goes into the note as one edit when the writer leaves it.
    val cells = remember(session) { LiveTableEditing(scope, KnowledgeBridge.core::markdownCellPatch) }
    val noteFocus = remember(session) { NoteFocus() }
    val cellChanged by remember(cells) { androidx.compose.runtime.derivedStateOf { cells.active?.changed == true } }
    fun saveNow() {
        cells.flush(keep = true)
        session.saveNow()
    }
    var spans by remember(session) { mutableStateOf<List<MdSpan>>(emptyList()) }
    var liveDocument by remember(session) { mutableStateOf(LiveDocument("", emptyList())) }
    var textLayout by remember { mutableStateOf<androidx.compose.ui.text.TextLayoutResult?>(null) }
    // #184: Simple (the default) or Advanced; Simple always shows the live view, without marks.
    var editorMode by remember(session) { mutableStateOf(settings.editorModes.openMode(path)) }
    var editorSheet by remember { mutableStateOf(false) }
    // M9: "/" at a line start asks Insert to open.
    var slashInsert by remember { mutableStateOf(false) }
    // `f3_md_more`: Rename and Move to… from the note's More.
    var renaming by remember { mutableStateOf(false) }
    var moving by remember { mutableStateOf<LibraryItem?>(null) }
    // A message for this note after a rename or move reopened it here (NoteNotices). Watched, not keyed on: taking
    // it clears it, and a key change would cancel the toast it just started.
    LaunchedEffect(path) {
        androidx.compose.runtime.snapshotFlow { NoteNotices.pending.value }.collect {
            val n = NoteNotices.peekFor(path) ?: return@collect
            launch {
                val r = snackbar.showSnackbar(n.text, actionLabel = n.actionLabel, duration = androidx.compose.material3.SnackbarDuration.Long)
                // Shown to the end here: no other copy of this note shows it again.
                NoteNotices.done(n)
                if (r == androidx.compose.material3.SnackbarResult.ActionPerformed) n.action?.invoke()
            }
        }
    }
    var view by remember(session) { mutableStateOf(if (editorMode == EditorMode.Simple) NoteView.Live else settings.noteView(path)) }
    var lastEditView by remember(session) { mutableStateOf(if (view == NoteView.Reading) NoteView.Live else view) }
    var canUndo by remember(session) { mutableStateOf(session.canUndo) }
    var canRedo by remember(session) { mutableStateOf(session.canRedo) }
    var outlineOpen by remember { mutableStateOf(false) }
    var infoOpen by remember { mutableStateOf(false) }
    // AUD-23: the note's views, and whether the Copy to notes toast's Undo still applies (until the next edit).
    var viewsOpen by remember { mutableStateOf(false) }
    var copyUndoOpen by remember { mutableStateOf(false) }
    // M9: the local graph (MD-22), on its own tab of the info panel and full screen.
    var infoTab by remember { mutableStateOf(InfoTab.Info) }
    var graphFullScreen by remember { mutableStateOf(false) }
    var suggestions by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    var page by remember { mutableStateOf<String?>(null) }
    val noteBlocks = rememberNoteBlocks(value.text)
    val drawsTables = org.inkstead.app.lumen.markdown.LumenMarkdownText.TABLE_GRID && settings.lumen.markdown &&
        view == NoteView.Live && editorMode == EditorMode.Advanced
    val noteTables = rememberNoteTables(value.text, drawsTables)
    val checklist = remember(value.text.take(300)) { isChecklist(value.text) }
    var checklistAsText by remember(session) { mutableStateOf(false) }
    var insertingTemplate by remember { mutableStateOf(false) }
    var embedding by remember(path) { mutableStateOf(false) }
    var pendingRename by remember(path) { mutableStateOf<NoteRename?>(null) }
    var showsHistory by remember { mutableStateOf(false) }
    var initialVersion by remember { mutableStateOf<String?>(null) }
    fun openHistory(id: String?) {
        saveNow()
        initialVersion = id
        showsHistory = true
    }
    val knowledgeSettings = remember { KnowledgeSettings.forApp(context) }
    val dailyDate = remember(path) { dailyDateOf(path, knowledgeSettings[KnowledgeSettings.DAILY_FOLDER]) }
    val taskSyntaxDataview = knowledgeSettings[KnowledgeSettings.TASKS_SYNTAX] == "dataview"
    var taskSheet by remember { mutableStateOf(false) }
    val cursorLine = remember(value.text, value.selection.start) { currentLine(value.text, value.selection.start) }
    val taskLine = remember(cursorLine.second) { if (view == NoteView.Reading) null else TaskLine.parse(cursorLine.second) }
    val natural = remember(cursorLine, taskLine) {
        if (taskLine == null || !knowledgeSettings.bool(KnowledgeSettings.TASKS_NATURAL_LANGUAGE)) {
            null
        } else {
            naturalDateIn(cursorLine.first, cursorLine.second)
        }
    }
    // M9: the image embedded at the caret, as a file to drag out of the note.
    var imageFile by remember(session) { mutableStateOf<java.io.File?>(null) }
    LaunchedEffect(value.text, value.selection) {
        val at = minOf(value.selection.start, value.selection.end)
        val embed = withContext(Dispatchers.Default) { runCatching { repository.core.imageEmbedAt(value.text, at) }.getOrNull() }
        imageFile = embed?.let { e ->
            runCatching { repository.io { resolveLink(e.target, path) } }.getOrNull()
                ?.let { java.io.File(repository.libraryRoot, it) }?.takeIf { it.isFile }
        }
    }
    val blockEnv = rememberBlockEnv(repository, path, dark, value.text) { navigation.onOpenPath(it, null) }
    val cardMarks = org.inkstead.app.study.rememberCardMarks(repository, path, value.text)
    var reviewingCard by remember(session) { mutableStateOf<org.inkstead.app.study.StudySessionRequest?>(null) }
    val focus = remember { FocusRequester() }
    val title = session.title

    // M8: presence (SYN-26). This note is on screen; others see the cursor, and this screen
    // shows theirs and who else has the note open.
    val collab = org.inkstead.app.collab.rememberCollabService(repository)
    org.inkstead.app.collab.PresenceView(collab, path)
    LaunchedEffect(collab, value.selection) {
        runCatching { collab?.presenceCursor(org.inkstead.app.collab.CursorRange(value.selection.start, value.selection.end)) }
    }
    val allPeers = org.inkstead.app.collab.rememberPeers(repository, collab)
    val peersHere = org.inkstead.app.collab.CollabText.peersOn(allPeers, path)
    // M8: Follow and "Show authors" (SYN-26).
    val collabState = org.inkstead.app.collab.rememberCollabViewState(repository, collab)
    val noteScroll = rememberScrollState(place?.takeIf { line == null }?.scroll ?: 0)
    if (onPlace != null) {
        val latest = androidx.compose.runtime.rememberUpdatedState(value)
        // The tab's place is kept as it changes, so a saved window has it too, and once more when the editor goes.
        LaunchedEffect(session) {
            androidx.compose.runtime.snapshotFlow { Triple(value.selection.start, value.selection.end, noteScroll.value) }
                .collect { (start, end, scroll) -> onPlace(org.inkstead.app.lumen.markdown.NoteTabPlace(start, end, scroll)) }
        }
        DisposableEffect(session) {
            onDispose { onPlace(org.inkstead.app.lumen.markdown.NoteTabPlace(latest.value.selection.start, latest.value.selection.end, noteScroll.value)) }
        }
    }
    var authorSpans by remember { mutableStateOf(emptyList<org.inkstead.app.collab.AuthorSpan>()) }
    LaunchedEffect(collab, collabState.showAuthors, repository.revision, value.text.length) {
        if (collab == null || !collabState.showAuthors) {
            authorSpans = emptyList()
            return@LaunchedEffect
        }
        // Who wrote what is read once typing rests.
        delay(800)
        authorSpans = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { collab.textAuthors(path) }
    }
    // The first visible place goes to people who follow; following someone scrolls to theirs.
    var followScrolling by remember { mutableStateOf(false) }
    LaunchedEffect(noteScroll.value) {
        if (followScrolling) return@LaunchedEffect
        val layout = textLayout ?: return@LaunchedEffect
        val top = runCatching { layout.getOffsetForPosition(androidx.compose.ui.geometry.Offset(0f, noteScroll.value.toFloat())) }.getOrNull()
        runCatching { collab?.presenceScroll(top) }
    }
    LaunchedEffect(noteScroll.isScrollInProgress) {
        if (noteScroll.isScrollInProgress && !followScrolling && collabState.followTarget != null) collabState.unfollow()
    }
    LaunchedEffect(collabState.followTarget?.top, collabState.followTarget?.item) {
        val target = collabState.followTarget ?: return@LaunchedEffect
        if (target.item != path) {
            target.item?.let { navigation.onOpenPath(it, null) }
            return@LaunchedEffect
        }
        val top = target.top ?: return@LaunchedEffect
        val layout = textLayout ?: return@LaunchedEffect
        val y = runCatching { layout.getLineTop(layout.getLineForOffset(top.coerceIn(0, layout.layoutInput.text.length))) }.getOrNull() ?: return@LaunchedEffect
        followScrolling = true
        try {
            noteScroll.animateScrollTo(y.toInt(), Motion.scroll.spec())
        } finally {
            followScrolling = false
        }
    }

    // A reminder typed or changed in the text (`(@2026-10-27 09:00)`) is scheduled once the note
    // has saved; only the picker used to schedule, so typed reminders waited for the next restart.
    val reminderMarks = remember(value.text) { REMINDER_MARK.findAll(value.text).joinToString("|") { it.value } }
    val openedMarks = remember(session) { reminderMarks }
    LaunchedEffect(reminderMarks) {
        if (reminderMarks == openedMarks) return@LaunchedEffect
        delay(NoteSession.SAVE_DELAY_MS + 1500)
        Reminders.reschedule(context)
    }

    // Spans come from the core, off the main thread; the field shows the last ones until then.
    val indexLive = settings.lumen.markdown && view == NoteView.Live && editorMode == EditorMode.Advanced
    LaunchedEffect(value.text, indexLive) {
        val text = value.text
        val (parsed, document) = withContext(Dispatchers.Default) {
            val result = runCatching { repository.core.markdownSpans(text) }.getOrDefault(emptyList())
            result to if (indexLive) LiveDocument(text, result) else null
        }
        spans = parsed
        if (document != null) liveDocument = document
    }
    val properties = remember(value.text) {
        runCatching { repository.core.noteProperties(value.text) }.getOrDefault(emptyList())
    }
    // Lumen's reading style (LumenFlags.markdown); empty while the flag is off.
    val readingCss = if (settings.lumen.markdown) org.inkstead.app.lumen.markdown.LumenMarkdownText.readingCss(ink) else ""
    LaunchedEffect(view, value.text, dark, readingCss) {
        if (view != NoteView.Reading) return@LaunchedEffect
        val text = value.text
        // Diagrams are cached per theme: the plain call keys them by the light theme, so a dark
        // reading view would show the light SVG (MD-14 step 4).
        val body = withContext(Dispatchers.Default) {
            runCatching { repository.knowledge.markdownHtmlThemed(text, path, if (dark) "dark" else "light") }.getOrNull()
                ?.let(ReadingRender::uniqueDiagramIds)
                ?: runCatching { repository.core.markdownHtml(text, path) }.getOrDefault("")
        }
        page = readingPage(body, ink, dark, readingCss)
        // Formulas and diagrams the cache does not have yet: draw them once, then show them.
        val kb = KnowledgeSettings.forApp(context)
        val filled = runCatching {
            ReadingRender.fill(
                context, body, runCatching { repository.knowledge }.getOrNull(), blockEnv.macros, ReadingRender.mermaidTheme(ink),
                kb.bool(KnowledgeSettings.RENDER_MATH), kb.bool(KnowledgeSettings.RENDER_DIAGRAMS),
            )
        }.getOrNull()
        if (filled != null) page = readingPage(filled, ink, dark, readingCss)
    }
    val query = if (view != NoteView.Reading && value.selection.collapsed) {
        MarkdownEditing.wikilinkQuery(value.text, value.selection.start)
    } else {
        null
    }
    val queryText = query?.let { value.text.substring(it) }
    // Cancel closes the picker for this link; a new `[[` opens it again.
    var dismissedAt by remember { mutableStateOf(-1) }
    LaunchedEffect(query) { if (query == null) dismissedAt = -1 }
    LaunchedEffect(queryText) {
        if (queryText == null) {
            suggestions = emptyList()
            return@LaunchedEffect
        }
        delay(60)
        suggestions = runCatching { repository.io { quickSwitch(queryText, 8) } }.getOrDefault(emptyList())
            .filter { it.path != path }
    }
    LaunchedEffect(session) {
        if (shouldAutoFocusOnOpen(session.text, line, view)) {
            androidx.compose.runtime.withFrameNanos { }
            runCatching { focus.requestFocus() }
        }
    }
    // A note opened from the graph shows its graph too.
    LaunchedEffect(session) {
        if (GraphFollow.pending) {
            GraphFollow.pending = false
            infoTab = InfoTab.Graph
            infoOpen = true
        }
    }

    fun refreshHistory() {
        canUndo = session.canUndo
        canRedo = session.canRedo
    }

    // Edits from other devices land in the open text; the cursor stays on the same words.
    DisposableEffect(session) {
        val listener: (String?) -> Unit = { changed ->
            if (changed == null || changed == path) {
                session.applyRemote(value.selection.start, value.selection.end)?.let { r ->
                    value = TextFieldValue(r.text, TextRange(r.selStart, r.selEnd))
                    refreshHistory()
                }
            }
        }
        repository.addDocumentListener(listener)
        onDispose { repository.removeDocumentListener(listener) }
    }

    // The app wrote in this note from another screen (the slides' choice beside it): the open text takes it in.
    // Only the Lumen slides write there; with them off the classic editor keeps taking remote edits through its listener.
    LaunchedEffect(repository.revision) {
        if (!settings.lumen.slides) return@LaunchedEffect
        val before = value
        if (session.takeCoreEdit()) {
            val change = MarkdownEditing.diff(before.text, session.text)
            fun move(p: Int) = (if (change != null && p >= change.start + change.len) p + change.inserted.length - change.len else p).coerceIn(0, session.text.length)
            value = TextFieldValue(session.text, TextRange(move(before.selection.start), move(before.selection.end)))
            refreshHistory()
        }
    }

    cells.text = { value.text }
    cells.apply = { change ->
        val t = value.text
        val end = change.start + change.len
        val delta = change.inserted.length - change.len
        fun move(p: Int) = if (p >= end) p + delta else p.coerceAtMost(change.start)
        val next = t.substring(0, change.start) + change.inserted + t.substring(end)
        if (next != t) session.edit(next)
        value = TextFieldValue(next, TextRange(move(value.selection.start), move(value.selection.end)))
        refreshHistory()
    }
    cells.refused = { scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.lumen_md_cell_refused)) } }
    // A cell still open when the app goes to the background or the note closes is written first, before the note saves.
    androidx.lifecycle.compose.LifecycleEventEffect(Lifecycle.Event.ON_PAUSE) { cells.flush(keep = true) }
    DisposableEffect(cells) { onDispose { cells.flush() } }

    fun apply(edit: TextEdit) {
        val next = TextFieldValue(edit.text, TextRange(edit.selStart, edit.selEnd))
        if (next.text != value.text) session.edit(next.text)
        value = next
        refreshHistory()
    }

    fun current() = TextEdit(value.text, value.selection.start, value.selection.end)

    /** A button of the formatting bar or a shortcut: in an open cell it works on the cell's words. */
    fun act(action: (TextEdit) -> TextEdit) {
        val cell = cells.active ?: return apply(action(current()))
        val before = TextEdit(cell.field.text, cell.field.selection.start, cell.field.selection.end)
        val after = action(before)
        val inserted = MarkdownEditing.diff(before.text, after.text)?.inserted.orEmpty()
        when {
            '\n' in inserted -> {
                // A block cannot stand in a cell: it goes under the table.
                // The table's end is read before the cell is written: words with a pipe or a line break leave the
                // table unparsed until the core has seen it. The cell's edit lies inside, so the end moves by its size.
                val textBefore = value.text
                val tableEnd = noteTables.forText(textBefore).tables.firstOrNull { t -> t.rows.any { row -> row.cells.any { cells.isActive(it, textBefore) != null } } }?.end
                cells.flush()
                val end = tableEnd?.let { (it + value.text.length - textBefore.length).coerceIn(0, value.text.length) } ?: value.text.length
                apply(action(TextEdit(value.text, end)))
            }
            // Headings, lists and quotes mark a line; a cell has none.
            LINE_MARK.containsMatchIn(inserted) && after.text.startsWith(inserted) -> Unit
            else -> cell.field = TextFieldValue(after.text, TextRange(after.selStart, after.selEnd))
        }
    }

    fun onValueChange(new: TextFieldValue) {
        var next = new
        if (new.text != value.text && copyUndoOpen) {
            // AUD-23: the copy's Undo goes at the next edit.
            copyUndoOpen = false
            snackbar.currentSnackbarData?.dismiss()
        }
        if (new.text != value.text) {
            val change = MarkdownEditing.diff(value.text, new.text)
            // M9 (Ali 2026-11-26): "/" at the start of a line opens Insert, in the Advanced editor; the "/" isn't kept.
            if (change != null && change.len == 0 && change.inserted == "/" && new.selection.collapsed &&
                editorMode == EditorMode.Advanced && view != NoteView.Reading &&
                (change.start == 0 || value.text[change.start - 1] == '\n')
            ) {
                slashInsert = true
                value = TextFieldValue(value.text, TextRange(change.start))
                return
            }
            if (change != null && change.len == 0 && change.inserted == "\n" && new.selection.collapsed) {
                MarkdownEditing.continueList(TextEdit(new.text, new.selection.start))?.let { e ->
                    next = TextFieldValue(e.text, TextRange(e.selStart))
                }
            }
            session.edit(next.text)
            refreshHistory()
        }
        value = next
    }

    // UI-28: Look up and Search the web in the text's menu, after the system's own items (a translation app there may
    // replace the selection, which is the person's own text). Search the web asks first.
    var selectionTool by remember { mutableStateOf<SelectionToolCall?>(null) }
    val toolLabels = rememberSelectionMenuLabels()
    val toolsMenu = Modifier.selectionTools(toolLabels, { SelectionText.selected(value) }) { kind, text ->
        val at = value
        selectionTool = SelectionToolCall(kind, text) { translated -> onValueChange(SelectionText.replaced(at, translated)) }
    }

    // DOC-16 (f4-m12 "Web page as a note"): "Refresh from the web" on a note saved from a web page; the page is
    // fetched again only on that tap and compared before anything changes.
    var refreshingWeb by remember { mutableStateOf(false) }
    var webRefresh by remember { mutableStateOf<WebRefreshResult?>(null) }
    fun refreshFromWeb() {
        if (refreshingWeb) return
        refreshingWeb = true
        val saved = value.text
        scope.launch {
            val result = runCatching { WebNoteSaver.merged(repository, path) }
            refreshingWeb = false
            result.onSuccess { merged ->
                if (merged.paragraphsDiffer == 0 || merged.text == saved) {
                    snackbar.showSnackbar(uiResources.getString(R.string.web_not_changed))
                } else {
                    webRefresh = merged
                }
            }.onFailure { e ->
                val offline = WebNoteText.failure(e.message.orEmpty()) == WebNoteText.Failure.Offline
                snackbar.showSnackbar(uiResources.getString(if (offline) R.string.web_offline_refresh else R.string.toast_action_failed))
            }
        }
    }

    /** "Update the note": the core's merge, part by part, one undo step; the old text stays as a version. */
    fun applyWebUpdate(merged: String) {
        if (!session.setTextInParts(merged)) return
        val t = session.text
        value = TextFieldValue(t, TextRange(value.selection.start.coerceAtMost(t.length), value.selection.end.coerceAtMost(t.length)))
    }

    fun renameNote(rename: NoteRename) {
        scope.launch {
            runCatching { repository.io { renameItem(path, rename.newName) } }
                .onSuccess { item ->
                    repository.changed()
                    val text = if (rename.links == 0) {
                        uiResources.getString(R.string.md_renamed)
                    } else {
                        context.resources.getQuantityString(R.plurals.md_renamed_links, rename.links, rename.links, rename.sourceNotes)
                    }
                    NoteNotices.post(Notice(item.path, text, uiResources.getString(R.string.undo)) {
                        runCatching { repository.io { renameItem(item.path, rename.oldName) } }.onSuccess { back ->
                            repository.changed()
                            navigation.onOpenPath(back.path, null)
                        }
                    })
                    navigation.onOpenPath(item.path, null)
                }
                .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
        }
    }

    /** Move to… (`f3_md_more`): the note goes to [target] and reopens there; Undo moves it back. */
    fun moveNote(target: String) {
        val from = LibraryPaths.parentOf(path)
        if (target == from) return
        scope.launch {
            runCatching { repository.io { moveItem(path, target) } }
                .onSuccess { item ->
                    repository.changed()
                    val place = if (target.isEmpty()) uiResources.getString(R.string.collab_my_library) else LibraryPaths.fileName(target)
                    NoteNotices.post(Notice(item.path, uiResources.getString(R.string.toast_moved_to, isolate(title), isolate(place)), uiResources.getString(R.string.undo)) {
                        runCatching { repository.io { moveItem(item.path, from) } }.onSuccess { back ->
                            repository.changed()
                            navigation.onOpenPath(back.path, null)
                        }
                    })
                    navigation.onOpenPath(item.path, null)
                }
                .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
        }
    }

    /** Move to trash (`f3_md_more`): the note closes; the library says so, with Undo. */
    fun trashNote() {
        saveNow()
        scope.launch {
            runCatching { repository.io { trashItem(path) } }
                .onSuccess { entry ->
                    repository.changed()
                    AppNotices.post(Notice(path, uiResources.getString(R.string.toast_moved_to_trash, isolate(title)), uiResources.getString(R.string.undo)) {
                        runCatching { repository.io { restoreTrash(entry.id) } }
                        repository.changed()
                    })
                    navigation.onBack()
                }
                .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
        }
    }

    fun step(action: () -> Int?) {
        // An open cell is the last edit: it is written first, so this takes that one back.
        cells.flush()
        val before = value
        action()?.let { cursor ->
            val text = session.text
            val selection = org.inkstead.app.lumen.markdown.selectionAfterStep(
                before, text, cursor, if (drawsTables) noteTables else null,
            )
            value = TextFieldValue(text, selection)
        }
        refreshHistory()
    }

    fun undo() = step(session::undo)

    fun redo() = step(session::redo)

    fun setView(new: NoteView) {
        cells.flush()
        if (editorMode == EditorMode.Simple && new != NoteView.Live) {
            // Source or Reading asked for in Simple (Note info › Edit as YAML): this note goes to
            // Advanced, which has them (#184).
            settings.editorModes.choose(EditorMode.Advanced, path, forEveryNote = false)
            editorMode = EditorMode.Advanced
        }
        if (new != NoteView.Reading) lastEditView = new
        view = new
        settings.setNoteView(path, new)
    }

    /** The choice from the mode sheet (#184); Advanced comes back in the view last used for this note. */
    fun setEditorMode(mode: EditorMode, forEveryNote: Boolean) {
        settings.editorModes.choose(mode, path, forEveryNote)
        editorMode = mode
        view = if (mode == EditorMode.Simple) NoteView.Live else settings.noteView(path)
        if (view != NoteView.Reading) lastEditView = view
    }

    /**
     * A time link (`[[Biology.ink/audio/r_….m4a#t=754|12:34]]`, AUD-02) opens its notebook,
     * which plays from that moment. False when [target] is not one.
     */
    fun openTimeLink(target: String): Boolean {
        val link = org.inkstead.app.audio.AudioBridge.support?.parseTimeLink(target) ?: return false
        org.inkstead.app.audio.PendingPlayback.link = link
        navigation.onOpenPath(link.notebook, null)
        return true
    }

    /** Opens a wikilink target, or makes the note in this note's folder when it is missing. */
    fun openTarget(target: String) {
        if (openTimeLink(target)) return
        scope.launch {
            val resolved = runCatching { repository.io { resolveLink(target, path) } }.getOrNull()
            if (resolved != null) {
                // `[[File.pdf#page=12]]` keeps its page (Q-DOC-5).
                val fragment = target.substringBefore('|').substringAfter('#', "")
                navigation.onOpenPath(if (fragment.isNotEmpty() && DocFiles.isDocument(resolved)) "$resolved#$fragment" else resolved, null)
                return@launch
            }
            val name = LibraryPaths.cleanName(target) ?: return@launch
            runCatching { repository.io { createNote(LibraryPaths.parentOf(path), name) } }
                .onSuccess {
                    repository.changed()
                    navigation.onOpenPath(it.path, null)
                }
                .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
        }
    }

    fun complete(target: String) {
        val q = query ?: return
        apply(MarkdownEditing.completeWikilink(current(), q, target))
        suggestions = emptyList()
    }

    fun linkName(item: LibraryItem): String =
        if (item.kind == ItemKind.File) LibraryPaths.fileName(item.path) else item.name

    /**
     * Opens a node of the local graph: a note with its graph shown, other items in their viewers,
     * and a link to a note that doesn't exist yet makes that note first, like tapping the link.
     */
    fun openGraphNode(node: GraphNode) {
        if (node.depth == 0 && (!settings.lumen.knowledge || node.path == path)) return
        graphFullScreen = false
        when (node.kind) {
            GraphNodeKind.Note -> {
                GraphFollow.pending = true
                navigation.onOpenPath(node.path, null)
            }
            GraphNodeKind.Missing -> {
                GraphFollow.pending = true
                openTarget(node.path)
            }
            GraphNodeKind.Notebook, GraphNodeKind.File -> navigation.onOpenPath(node.path, null)
        }
    }

    /** Turns an unlinked mention into a wikilink in the other note. */
    fun linkMention(ref: LinkRef) {
        scope.launch {
            runCatching {
                repository.io {
                    val other = openNote(ref.sourcePath)
                    val text = other.text()
                    val start = MarkdownEditing.offsetOfLine(text, ref.line)
                    val end = MarkdownEditing.lineEnd(text, start)
                    val at = text.substring(start, end).indexOf(title, ignoreCase = true)
                    if (at >= 0) {
                        other.replace(start + at, title.length, "[[${text.substring(start + at, start + at + title.length)}]]")
                        other.save()
                    }
                }
            }.onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
            repository.changed()
        }
    }

    // #873: the note's side panel (Listen, Make cards from this note): beside the text on a tablet (sharing the place
    // with Note info), a sheet on a phone.
    var noteSide by remember { mutableStateOf<org.inkstead.app.study.NoteSide?>(null) }
    BackHandler {
        when {
            viewsOpen -> viewsOpen = false
            noteSide != null -> noteSide = null
            infoOpen -> infoOpen = false
            outlineOpen -> outlineOpen = false
            else -> navigation.onBack()
        }
    }

    val shortcuts = Modifier.onPreviewKeyEvent { e ->
        if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
        if (e.key == Key.Tab && cells.active != null) return@onPreviewKeyEvent false
        if (e.key == Key.Tab && view != NoteView.Reading && !e.isCtrlPressed) {
            val edit = current()
            val lineStart = MarkdownEditing.lineStart(edit.text, edit.selMin)
            val onList = Regex("^[ \\t]*([-*+]|\\d+[.)]) ").containsMatchIn(edit.text.substring(lineStart, MarkdownEditing.lineEnd(edit.text, lineStart)))
            if (onList || e.isShiftPressed) {
                apply(MarkdownEditing.indent(edit, outdent = e.isShiftPressed))
                return@onPreviewKeyEvent true
            }
            return@onPreviewKeyEvent false
        }
        if (!e.isCtrlPressed) return@onPreviewKeyEvent false
        when {
            e.key == Key.Z && e.isShiftPressed -> { redo(); true }
            e.key == Key.Z -> { undo(); true }
            e.key == Key.Y -> { redo(); true }
            e.key == Key.E && editorMode == EditorMode.Advanced -> { setView(if (view == NoteView.Reading) lastEditView else NoteView.Reading); true }
            view == NoteView.Reading -> false
            e.key == Key.B -> { act { MarkdownEditing.wrap(it, "**") }; true }
            e.key == Key.I -> { act { MarkdownEditing.wrap(it, "*") }; true }
            e.key == Key.K -> { act { MarkdownEditing.insertLink(it) }; true }
            e.key == Key.L -> { act { MarkdownEditing.insertWikilink(it) }; true }
            else -> false
        }
    }

    // M5: summaries and questions (AUD-16, AUD-17); hidden when AI is off or missing.
    val aiSheets = org.inkstead.app.ai.rememberAiSheets(repository.library)
    // AUD-23 (provisional, not on a board: as the notebook has them): the note's views beside the text on a tablet,
    // a sheet on a phone. Note info and the views share the place beside the text: opening one closes the other.
    val noteViews = remember(aiSheets, path) { aiSheets.service?.let { org.inkstead.app.ai.NoteViewsState(it, repository.library, path) } }

    /** Copy to notes appended the view as a callout, one undo step in the note: the editor takes the text. */
    fun viewCopied(done: org.inkstead.app.ai.CopiedView) {
        if (session.takeCoreEdit()) {
            val t = session.text
            value = TextFieldValue(t, TextRange(value.selection.start.coerceAtMost(t.length), value.selection.end.coerceAtMost(t.length)))
        }
        copyUndoOpen = true
        scope.launch {
            val r = snackbar.showSnackbar(
                uiResources.getString(R.string.ai_views_copied_note, done.viewName),
                actionLabel = uiResources.getString(R.string.undo),
                duration = androidx.compose.material3.SnackbarDuration.Long,
            )
            // The toast's Undo is the note's own: it goes at the next edit, so it only ever takes back the copy.
            if (r == androidx.compose.material3.SnackbarResult.ActionPerformed && copyUndoOpen) undo()
            copyUndoOpen = false
        }
    }

    /** A source in another note opens it; one in this note is here already. */
    fun openViewSource(sourcePath: String) {
        if (sourcePath.isEmpty() || sourcePath == path) return
        saveNow()
        viewsOpen = false
        navigation.onOpenPath(sourcePath, null)
    }
    fun openSide(side: org.inkstead.app.study.NoteSide) {
        infoOpen = false
        viewsOpen = false
        noteSide = side
    }

    /** Listen to this note (AUD-26); a recording of it is kept next to the note. */
    fun listenToNote() {
        val service = aiSheets.service ?: return
        saveNow()
        openSide(
            org.inkstead.app.study.NoteSide.Listen(
                org.inkstead.app.listen.ListenModel(
                    context = context,
                    service = service,
                    audio = runCatching { org.inkstead.app.audio.AudioBridge.support?.library(repository.library) }.getOrNull(),
                    path = path,
                    title = title,
                    notebookId = null,
                    conversationOn = runCatching {
                        service.aiState.shows(org.inkstead.app.ai.AiSwitch.Listen) &&
                            service.engineConfig(org.inkstead.app.ai.AiFeature.Summarize).engine != org.inkstead.app.ai.EngineKind.Off
                    }.getOrDefault(false),
                    key = { runCatching { org.inkstead.app.ai.AiKeyStore(context).key(service.keyId(service.engineConfig(org.inkstead.app.ai.AiFeature.Summarize))) }.getOrNull() },
                ),
            ),
        )
    }

    /** "Make cards from this note" (LRN-16): the deck named like its folder, the drafts made at once. */
    fun makeCardsFromThisNote(view: org.inkstead.app.ai.SavedView? = null) {
        val service = aiSheets.service ?: return
        saveNow()
        scope.launch {
            // From a note view (LRN-16): the view's file is the source; the deck still follows the note's folder.
            val item = view?.let { org.inkstead.app.study.CardDraftText.viewItem(it.path, it.name) }
                ?: runCatching { repository.io { item(path) } }.getOrNull() ?: return@launch
            val key = runCatching { org.inkstead.app.ai.AiKeyStore(context).key(service.keyId(service.engineConfig(org.inkstead.app.ai.AiFeature.Quiz))) }.getOrNull()
            openSide(org.inkstead.app.study.NoteSide.Cards(org.inkstead.app.study.CardsFromNoteModel(service, repository, org.inkstead.app.study.cardDecks(repository), key, note = item, startAtOnce = true)))
        }
    }

    val info = if (infoOpen) rememberNoteInfo(repository, path, properties, value.text, spans, settings.lumen.markdown) else null
    val headings = remember(value.text, spans) { MarkdownEditing.outline(value.text, spans) }
    fun jump(offset: Int) {
        outlineOpen = false
        if (view == NoteView.Reading) setView(lastEditView)
        value = value.copy(selection = TextRange(offset.coerceIn(0, value.text.length)))
        runCatching { focus.requestFocus() }
    }

    /** Sets one property in the front matter as one undo step; the cursor stays where it was in the text. */
    fun setProperty(key: String, newValue: String) {
        val t = value.text
        val next = FrontMatter.set(t, key, newValue)
        val delta = next.length - t.length
        val end = BlockSegments.frontMatterEnd(t) ?: -1
        fun move(p: Int) = if (p > end) (p + delta).coerceIn(0, next.length) else p
        apply(TextEdit(next, move(value.selection.start), move(value.selection.end)))
    }

    // Flow 3: the formatting bar's image button. The picked image is copied into the note's
    // folder, as a dropped one is, and embedded at the cursor.
    val imagePicker = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia(),
    ) { uri: android.net.Uri? ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            val embed = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                runCatching {
                    val dir = java.io.File(context.cacheDir, "pick").apply { deleteRecursively(); mkdirs() }
                    val file = org.inkstead.app.workspace.copyToFile(context, uri, dir, 0)
                    val item = repository.library.importFile(file.path, LibraryPaths.parentOf(path))
                    dir.deleteRecursively()
                    "![[" + LibraryPaths.fileName(item.path) + "]]"
                }.getOrNull()
            }
            if (embed == null) {
                snackbar.showSnackbar(uiResources.getString(R.string.toast_action_failed))
            } else {
                repository.changed()
                val c = current()
                val atLineStart = c.selMin == 0 || c.text[c.selMin - 1] == '\n'
                val insert = (if (atLineStart) "" else "\n") + embed + "\n"
                apply(TextEdit(c.text.substring(0, c.selMin) + insert + c.text.substring(c.selMax), c.selMin + insert.length))
            }
        }
    }

    /** Note info's "Add tag": the tag joins the `tags` property's list. */
    fun addTag(tag: String) {
        val now = properties.firstOrNull { it.key == "tags" }?.let { propertyValues(it.value) }.orEmpty()
        if (now.any { it.equals(tag, ignoreCase = true) }) return
        setProperty("tags", (now + tag).joinToString(",", "[", "]") { "\"" + it.replace("\"", "\\\"") + "\"" })
    }

    var tagSheetTag by remember { mutableStateOf<String?>(null) }
    var renamingTag by remember { mutableStateOf<String?>(null) }
    var mergingTag by remember { mutableStateOf<String?>(null) }
    var allTags by remember { mutableStateOf<List<org.inkstead.app.library.TagCount>>(emptyList()) }
    LaunchedEffect(tagSheetTag, mergingTag, repository.revision) {
        if (tagSheetTag != null || mergingTag != null) {
            allTags = runCatching { repository.io { tags() } }.getOrDefault(emptyList())
        }
    }

    fun reloadNoteAfterTagEdit() {
        scope.launch {
            val reloaded = if (session.takeCoreEdit()) {
                session.text
            } else {
                runCatching { repository.io { openNote(session.path).text() } }.getOrNull()
            }
            if (reloaded != null && reloaded != value.text) {
                value = TextFieldValue(
                    reloaded,
                    TextRange(value.selection.start.coerceAtMost(reloaded.length), value.selection.end.coerceAtMost(reloaded.length)),
                )
            }
            repository.changed()
        }
    }

    /** Flow 3: the status chip goes Planned, Draft, In review, Done, and says so ("Status: Draft"). */
    fun cycleStatus(current: String) {
        val next = BaseLook.nextStatus(current)
        setProperty("status", next)
        scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.f3_status_toast, next)) }
    }

    /** "Edit as YAML": the source view, at the front matter. */
    fun editYaml() {
        infoOpen = false
        setView(NoteView.Source)
        jump(0)
    }

    BoxWithConstraints(
        modifier
            .fillMaxSize()
            .background(ink.surface)
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .then(shortcuts)
            .testTag("markdownEditor"),
    ) {
        val width = WidthClass.of(maxWidth)
        val wide = width == WidthClass.Expanded
        // A fold across the editor (a half-open foldable): the title bar takes its phone form, so its buttons
        // keep to the halves (InkFold.kt).
        val fold = rememberFoldWatch()
        // The Lumen design of this editor while its flag is on (LumenFlags.markdown); off, everything as it was.
        val lumenLook = if (settings.lumen.markdown) org.inkstead.app.lumen.markdown.LumenMarkdownLook(wide = !(width.isCompact || fold.split)) else null
        val lumen = lumenLook != null
        // maxWidth already excludes the shell rail or drawer and safe insets. Keep enough
        // space for the editor beside Info, including when the outline is also open.
        val infoWidth = 340.dp
        val outlineWidth = if (wide && outlineOpen) 281.dp else 0.dp
        val sideInfo = if (lumen) {
            val textScale = LocalDensity.current.fontScale.coerceAtLeast(1f)
            !fold.split && maxWidth - outlineWidth >= infoWidth + 1.dp + 340.dp * textScale
        } else wide
        CompositionLocalProvider(org.inkstead.app.lumen.markdown.LocalLumenMarkdown provides lumenLook) {
        // Lumen: the panels beside the note (outline, views, note info) sit on the grouped canvas, the note on the page.
        val panel = if (lumen) Modifier.background(ink.surfaceGrouped) else Modifier
        Column(Modifier.fillMaxSize().then(fold.modifier)) {
            val phoneBar = width.isCompact || fold.split
            NoteTitleBar(
                compact = phoneBar,
                title = title,
                folder = LibraryPaths.parentOf(path),
                view = view,
                canUndo = canUndo || cellChanged,
                canRedo = canRedo,
                outlineOpen = outlineOpen,
                infoOpen = infoOpen,
                onBack = navigation.onBack,
                onOutline = { outlineOpen = !outlineOpen },
                onInfo = {
                    infoOpen = !infoOpen
                    if (infoOpen) viewsOpen = false
                    if (infoOpen) noteSide = null
                },
                onUndo = ::undo,
                onRedo = ::redo,
                onView = ::setView,
                showsViews = editorMode == EditorMode.Advanced,
                // `f3_md_live`: Share after Note info, the note's text to another app.
                onShare = {
                    val send = android.content.Intent(android.content.Intent.ACTION_SEND)
                        .setType("text/plain")
                        .putExtra(android.content.Intent.EXTRA_SUBJECT, title)
                        .putExtra(android.content.Intent.EXTRA_TEXT, value.text)
                    val chooser = android.content.Intent.createChooser(send, null).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                    org.inkstead.app.encryption.AppLockController.of(context).runOrDeferWhileLocked {
                        runCatching { context.startActivity(chooser) }
                    }
                },
                insert = {
                    if (view != NoteView.Reading && editorMode == EditorMode.Advanced) {
                        InsertMenuButton(
                            env = blockEnv,
                            notePath = path,
                            onAction = ::act,
                            onTemplate = { insertingTemplate = true },
                            onEmbed = { embedding = true },
                            openNow = slashInsert,
                            onOpened = { slashInsert = false },
                        )
                    }
                },
                extra = {
                    // AUD-23: Views, as in the notebook's title bar, while AI and its Note views switch are on.
                    if (noteViews != null && aiSheets.showsNoteViews) {
                        org.inkstead.app.ai.ViewsBarButton(viewsOpen, phoneBar) {
                            viewsOpen = !viewsOpen
                            if (viewsOpen) {
                                saveNow()
                                infoOpen = false
                                noteSide = null
                            }
                        }
                    }
                    NoteMoreMenu(
                        onInsertTemplate = if (view != NoteView.Reading) ({ insertingTemplate = true }) else null,
                        onPresent = {
                            saveNow()
                            KnowledgeNav.openDoc(OpenDoc.Knowledge(KnowledgeRoutes.SLIDES, path))
                        },
                        // M8: Export as PDF is in Present; M12: one AI item, "Summarize and ask".
                        aiItems = { close ->
                            org.inkstead.app.ai.AiSummarizeAndAskItem(aiSheets, path, close)
                            // #873: Listen (not an AI feature) and Make cards from this note (AI and its card switch on).
                            if (aiSheets.service != null) {
                                androidx.compose.material3.DropdownMenuItem(
                                    text = { Text(stringResource(R.string.listen_title)) },
                                    leadingIcon = { Icon(painterResource(R.drawable.ic_play), contentDescription = null) },
                                    onClick = { close(); listenToNote() },
                                    modifier = Modifier.testTag("noteListen"),
                                )
                            }
                            if (aiSheets.makesCards) {
                                androidx.compose.material3.DropdownMenuItem(
                                    text = { Text(stringResource(R.string.cfn_from_this_note)) },
                                    leadingIcon = { Icon(painterResource(R.drawable.ic_lasso), contentDescription = null) },
                                    onClick = { close(); makeCardsFromThisNote() },
                                    modifier = Modifier.testTag("noteCardsFromNote"),
                                )
                            }
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text(stringResource(R.string.share_copy_link_item)) },
                                leadingIcon = { Icon(painterResource(R.drawable.ic_link), contentDescription = null) },
                                onClick = {
                                    close()
                                    val link = org.inkstead.app.core.ItemLink.forPath(path)
                                    if (org.inkstead.app.core.ItemLink.copy(context, link)) {
                                        scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.share_link_copied)) }
                                    }
                                },
                                modifier = Modifier.testTag("noteCopyLink"),
                            )
                        },
                        onHistory = { openHistory(null) },
                        editorLabel = stringResource(if (editorMode == EditorMode.Simple) R.string.md_editor_simple else R.string.md_editor_advanced),
                        onEditor = { editorSheet = true },
                        onRename = { saveNow(); renaming = true },
                        onMove = {
                            saveNow()
                            scope.launch { moving = runCatching { repository.io { item(path) } }.getOrNull() }
                        },
                        onGraph = { graphFullScreen = true },
                        onTrash = ::trashNote,
                        // M2: on a phone the views and the outline are here.
                        phoneItems = if (phoneBar) { close ->
                            if (lumen) {
                                DropdownMenuItem(
                                    text = { Text(stringResource(R.string.undo)) }, enabled = canUndo || cellChanged,
                                    onClick = { close(); undo() }, modifier = Modifier.testTag("noteUndo"),
                                )
                                DropdownMenuItem(
                                    text = { Text(stringResource(R.string.redo)) }, enabled = canRedo,
                                    onClick = { close(); redo() }, modifier = Modifier.testTag("noteRedo"),
                                )
                            }
                            if (editorMode == EditorMode.Advanced) {
                                listOf(NoteView.Live to R.string.view_live, NoteView.Source to R.string.view_source, NoteView.Reading to R.string.view_reading)
                                    .forEach { (mode, label) ->
                                        DropdownMenuItem(
                                            text = { Text(stringResource(label)) },
                                            trailingIcon = { if (mode == view) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                                            onClick = { close(); setView(mode) },
                                            modifier = Modifier.semantics { role = Role.RadioButton; selected = mode == view }.testTag("view-${mode.name}"),
                                        )
                                    }
                            }
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.outline)) },
                                trailingIcon = { if (outlineOpen) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                                onClick = { close(); outlineOpen = !outlineOpen },
                                modifier = Modifier.testTag("toggleOutline"),
                            )
                            HorizontalDivider()
                        } else null,
                    )
                },
            )
            // Lumen: the bar and the page are one surface, with no line between them (board `Markdown`).
            if (!lumen) HorizontalDivider(color = ink.outline)
            org.inkstead.app.collab.CollabBar(collab, peersHere, allPeers, collabState, Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2))
            dailyDate?.let { date -> DailyNoteHeader(repository, path, date) { navigation.onOpenPath(it, null) } }
            Row(Modifier.weight(1f)) {
                AnimatedVisibility(wide && outlineOpen, enter = inkSlideIn(InkEdge.Start, Motion.panel), exit = inkSlideOut(InkEdge.Start, Motion.panel)) {
                    Row(Modifier.fillMaxHeight()) {
                        OutlinePanel(headings, ::jump, Modifier.width(280.dp).fillMaxHeight().then(panel), cursor = value.selection.start)
                        Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                    }
                }
                Column(Modifier.weight(1f).fillMaxHeight()) {
                    // Lumen on a tablet: the open notes as tabs over the page (board Tablet-Markdown).
                    if (lumen) org.inkstead.app.lumen.markdown.LocalNoteTabStrip.current?.invoke()
                    if (checklist && view == NoteView.Live && !checklistAsText) {
                        ChecklistView(value.text, onText = ::apply, onShowText = { checklistAsText = true }, modifier = Modifier.weight(1f))
                    } else if (view == NoteView.Reading) {
                        if (properties.isNotEmpty()) {
                            // M1: a chip opens Note info, a tag chip its tag; status cycles only in bases.
                            if (lumen) {
                                org.inkstead.app.lumen.markdown.LumenPropertiesCard(
                                    properties,
                                    onEdit = { infoTab = InfoTab.Info; infoOpen = true },
                                    onTag = navigation.onTag,
                                    onAdd = null,
                                    modifier = Modifier.padding(horizontal = Spacing.s6, vertical = Spacing.s3).widthIn(max = 720.dp),
                                )
                            } else {
                                PropertyChipLine(
                                    properties,
                                    onStatus = null,
                                    onEdit = { infoTab = InfoTab.Info; infoOpen = true },
                                    onTag = navigation.onTag,
                                    modifier = Modifier.padding(horizontal = Spacing.s6, vertical = Spacing.s3).widthIn(max = 720.dp).testTag("propertyChips"),
                                )
                            }
                        }
                        page?.let { html ->
                            ReadingView(
                                page = html,
                                baseUrl = repository.fileOf("")?.toURI()?.toString(),
                                background = ink.surface,
                                onLink = { link ->
                                    when (link) {
                                        // `[[File.pdf#page=12]]` keeps its page (Q-DOC-5).
                                        is ReadingLink.Open -> if (link.anchor?.startsWith("t=") != true || !openTimeLink("${link.path}#${link.anchor}")) navigation.onOpenPath(
                                            if (link.anchor != null && DocFiles.isDocument(link.path)) "${link.path}#${link.anchor}" else link.path,
                                            null,
                                        )
                                        is ReadingLink.Create -> openTarget(link.name)
                                        is ReadingLink.Tag -> navigation.onTag(link.tag)
                                    }
                                },
                                modifier = Modifier.fillMaxSize(),
                            )
                        }
                    } else {
                        val colors = MarkdownColors.from(ink, dark)
                        val selection = minOf(value.selection.start, value.selection.end)..maxOf(value.selection.start, value.selection.end)
                        val live = indexLive
                        var taskBoxes = emptyList<org.inkstead.app.lumen.markdown.LiveTaskBox>()
                        var headings = emptyList<org.inkstead.app.lumen.markdown.LiveHeading>()
                        val styled = if (live) {
                            val styler = remember(session, colors, phoneBar) { LiveMarkdownStyler(colors, wide = !phoneBar) }
                            val lines = remember(value.text, liveDocument) { liveDocument.forText(value.text) }
                            val active = MarkdownEditing.lineStart(value.text, selection.first)..MarkdownEditing.lineEnd(value.text, selection.last)
                            taskBoxes = remember(lines, active) { org.inkstead.app.lumen.markdown.LiveTasks.boxes(lines, active) }
                            headings = remember(lines) { org.inkstead.app.lumen.markdown.LiveGutter.headings(lines) }
                            remember(styler, lines, active) { styler.style(lines, active) }
                        } else remember(value.text, spans, view, selection, colors, editorMode, lumen) {
                            styleMarkdown(value.text, spans, colors, live = view == NoteView.Live, selection = selection, hideMarks = editorMode == EditorMode.Simple, lumen = lumen)
                        }
                        val tables = if (live && noteTables.tables.isNotEmpty()) {
                            val lines = remember(value.text, liveDocument) { LiveLines(liveDocument.forText(value.text)) }
                            remember(noteTables, lines, colors, cells) { LiveTables(noteTables.tables, lines, colors, cells) }
                        } else null
                        val base = MarkdownBodyStyle.copy(color = ink.onSurface)
                        val bodyStyle = when {
                            live -> org.inkstead.app.lumen.markdown.LumenMarkdownText.liveBody(base, wide = !phoneBar)
                            lumen -> org.inkstead.app.lumen.markdown.LumenMarkdownText.body(base)
                            else -> base
                        }
                        val pagePadding = if (live) Modifier.padding(
                            horizontal = if (phoneBar) 18.dp else 20.dp, vertical = if (phoneBar) 4.dp else 8.dp,
                        ) else Modifier.padding(horizontal = Spacing.s6, vertical = Spacing.s4)
                        val liveCursor = value.selection.start.takeIf { live && value.selection.collapsed }
                        // Tablet: H1 and H2 in the page margin (board `.md-gut`), where the column leaves room for them:
                        // the column is at most 720 dp with 20 dp padding, so the screen must be 2 × 34 dp wider.
                        var gutterRoom by remember { mutableStateOf(false) }
                        val gutterDensity = androidx.compose.ui.platform.LocalDensity.current
                        val gutterMeasurer = androidx.compose.ui.text.rememberTextMeasurer()
                        val gutterHeadings = if (live && !phoneBar && gutterRoom) headings else emptyList()
                        val taskColors = org.inkstead.app.lumen.markdown.LiveTaskColors(
                            ring = ink.onSurfaceMuted,
                            fill = if (org.inkstead.app.design.LocalEink.current) ink.onSurface else ink.accent,
                            check = if (org.inkstead.app.design.LocalEink.current) ink.surface else ink.onAccent,
                        )
                        val checkLabel = stringResource(R.string.lumen_md_task_check)
                        val uncheckLabel = stringResource(R.string.lumen_md_task_uncheck)
                        val taskAction: (org.inkstead.app.lumen.markdown.LiveTaskBox) -> String = { box ->
                            String.format(if (box.done) uncheckLabel else checkLabel, box.label)
                        }
                        // A tap on a drawn box: the one character between its brackets, one undo step; the caret stays.
                        val toggleTask: (Int) -> Unit = { box ->
                            cells.flush()
                            org.inkstead.app.lumen.markdown.LiveTasks.toggled(value.text, box)?.let { text ->
                                apply(TextEdit(text, value.selection.start, value.selection.end))
                            }
                        }
                        // Inline `$…$` drawn as formulas off the cursor's lines (MD-13 step 2).
                        val formulas = rememberInlineFormulas(
                            text = value.text,
                            spans = spans,
                            selection = selection,
                            enabled = view == NoteView.Live && blockEnv.settings.bool(KnowledgeSettings.RENDER_MATH),
                            color = ink.onSurface,
                            macros = blockEnv.macros,
                            library = blockEnv.library,
                        )
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxWidth()
                                // M9: text, images and lasso selections dragged from the other side of the workspace.
                                .noteDropTarget(repository, path, onInsert = { insert ->
                                    val t = value.text
                                    val start = minOf(value.selection.start, value.selection.end)
                                    val end = maxOf(value.selection.start, value.selection.end)
                                    apply(TextEdit(t.substring(0, start) + insert + t.substring(end), start + insert.length, start + insert.length))
                                }) { scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.ws_drop_failed)) } }
                                // No stretch overscroll: it draws the column into an offscreen
                                // layer, and a math WebView inside a layer crashes HWUI's GL
                                // pipeline (GLFunctorDrawable) at the end of the note.
                                .verticalScroll(noteScroll, overscrollEffect = null)
                                .onSizeChanged { gutterRoom = it.width >= with(gutterDensity) { (720 + 2 * 34).dp.toPx() } },
                        ) {
                            val blocks = noteBlocks.forText(value.text)
                            // Flow 3: in the live view the properties are a line of chips under the title.
                            // #184: Simple has no chips; the properties stay in Note info.
                            val chipLine = view == NoteView.Live && properties.isNotEmpty() && editorMode == EditorMode.Advanced
                            if (view == NoteView.Live && (blocks.isNotEmpty() || chipLine || tables != null)) {
                                CompositionLocalProvider(LocalBlockEnv provides blockEnv) {
                                    LiveBlocksField(
                                        value = value,
                                        liveCursor = liveCursor,
                                        lumenLive = live,
                                        tables = tables,
                                        noteFocus = if (live) noteFocus else null,
                                        onTableSource = { table ->
                                            cells.flush()
                                            // The caret inside is what opens a block's text, here as everywhere.
                                            value = value.copy(selection = TextRange(value.text.offsetByCodePoints(table.start, 1)))
                                            scope.launch {
                                                androidx.compose.runtime.withFrameNanos { }
                                                runCatching { focus.requestFocus() }
                                            }
                                        },
                                        onValueChange = ::onValueChange,
                                        styled = styled,
                                        taskBoxes = taskBoxes,
                                        headings = gutterHeadings,
                                        gutterColor = colors.mark,
                                        gutterMeasurer = gutterMeasurer,
                                        taskColors = taskColors,
                                        taskAction = taskAction,
                                        onToggleTask = toggleTask,
                                        formulas = formulas,
                                        blocks = blocks,
                                        env = blockEnv,
                                        textStyle = bodyStyle,
                                        cursorBrush = SolidColor(ink.accent),
                                        focus = focus,
                                        properties = if (chipLine) {
                                            if (lumen) {
                                                { _ ->
                                                    org.inkstead.app.lumen.markdown.LumenPropertiesCard(
                                                        properties,
                                                        onEdit = { infoTab = InfoTab.Info; infoOpen = true },
                                                        onTag = navigation.onTag,
                                                        onAdd = { infoTab = InfoTab.Info; infoOpen = true },
                                                    )
                                                }
                                            } else {
                                                { _ -> PropertyChipLine(properties, onStatus = null, onEdit = { infoTab = InfoTab.Info; infoOpen = true }, onTag = navigation.onTag) }
                                            }
                                        } else {
                                            null
                                        },
                                        modifier = Modifier
                                            .widthIn(max = 720.dp)
                                            .fillMaxWidth()
                                            .then(pagePadding)
                                            .then(toolsMenu),
                                    )
                                }
                            } else {
                                val transformation = MarkdownTransformation(styled, formulas)
                                // Other people's cursors sit on the laid-out text, so their offsets go through
                                // the same mapping as the field's (inline formulas take less room).
                                val withCursors = peersHere.any { it.cursor != null } || authorSpans.isNotEmpty()
                                val mapping = remember(transformation, value.text, withCursors) {
                                    if (!withCursors) {
                                        androidx.compose.ui.text.input.OffsetMapping.Identity
                                    } else {
                                        transformation.filter(androidx.compose.ui.text.AnnotatedString(value.text)).offsetMapping
                                    }
                                }
                                if (live) {
                                    val carries = remember { noteFocus.held }
                                    LaunchedEffect(Unit) { if (carries) runCatching { focus.requestFocus() } }
                                }
                                BasicTextField(
                                value = value,
                                onValueChange = ::onValueChange,
                                textStyle = bodyStyle,
                                cursorBrush = SolidColor(ink.accent),
                                visualTransformation = transformation,
                                onTextLayout = { textLayout = it },
                                decorationBox = { inner ->
                                    Box(
                                        Modifier
                                            .liveCursorBlock(value.text, liveCursor, formulas, ink.outlineStrong, dark) { textLayout }
                                            .liveTaskBoxes(taskBoxes, value.text.length, formulas, taskColors, taskAction, { textLayout }, toggleTask)
                                            .liveHeadingGutter(gutterHeadings, value.text.length, formulas, colors.mark, gutterMeasurer) { textLayout }
                                            .authorTint(if (collabState.showAuthors) authorSpans else emptyList(), value.text.length, mapping) { textLayout }
                                            .peerCursors(peersHere, value.text.length, mapping) { textLayout },
                                    ) {
                                        if (value.text.isEmpty()) {
                                            Text(stringResource(if (editorMode == EditorMode.Advanced) R.string.md_placeholder_slash else R.string.editor_placeholder), style = MarkdownBodyStyle, color = ink.onSurfaceMuted)
                                        }
                                        Box(Modifier.padding(end = if (cardMarks.isEmpty()) 0.dp else CardMarkGutter).inlineFormulas(formulas) { textLayout }) { inner() }
                                        // M7: the card icon after each flashcard's first line.
                                        CardMarkIcons(cardMarks, textLayout) { mark ->
                                            reviewingCard = org.inkstead.app.study.reviewRequestFor(path, mark)
                                        }
                                    }
                                },
                                modifier = Modifier
                                    .widthIn(max = 720.dp)
                                    .fillMaxWidth()
                                    .then(pagePadding)
                                    .focusRequester(focus)
                                    .onFocusChanged { noteFocus.held = it.isFocused }
                                    .then(toolsMenu)
                                    .testTag("noteText"),
                                )
                            }
                            // Lumen: the board's empty note under a note with nothing in it yet.
                            if (lumen && org.inkstead.app.lumen.markdown.LumenMarkdownText.isEmptyNote(value.text)) {
                                org.inkstead.app.lumen.markdown.LumenEmptyNote(
                                    title = title,
                                    advanced = editorMode == EditorMode.Advanced,
                                    onStart = {
                                        val end = value.text.length
                                        val text = if (value.text.isEmpty() || value.text.endsWith("\n")) value.text else value.text + "\n"
                                        if (text != value.text) onValueChange(TextFieldValue(text, TextRange(text.length))) else value = value.copy(selection = TextRange(end))
                                        runCatching { focus.requestFocus() }
                                    },
                                    onTemplate = if (editorMode == EditorMode.Advanced) ({ insertingTemplate = true }) else null,
                                    modifier = Modifier.widthIn(max = 720.dp),
                                )
                            }
                            // DOC-16: under a note saved from the web, Refresh from the web and how it was kept.
                            if (WebNoteText.isWebNote(value.text)) {
                                WebNoteRefreshBar(
                                    refreshing = refreshingWeb,
                                    onRefresh = ::refreshFromWeb,
                                    modifier = Modifier
                                        .widthIn(max = 720.dp)
                                        .fillMaxWidth()
                                        .padding(horizontal = Spacing.s6, vertical = Spacing.s4),
                                )
                            }
                        }
                        AnimatedVisibility(
                            visible = (suggestions.isNotEmpty() || queryText != null) && query?.first != dismissedAt,
                            enter = inkSlideIn(InkEdge.Bottom),
                            exit = inkSlideOut(InkEdge.Bottom),
                        ) {
                            LinkSuggestions(
                                query = queryText.orEmpty(),
                                folder = LibraryPaths.parentOf(path),
                                items = suggestions,
                                onCancel = { dismissedAt = query?.first ?: -1 },
                                onPick = { complete(linkName(it)) },
                                onCreate = { name ->
                                    scope.launch {
                                        runCatching { repository.io { createNote(LibraryPaths.parentOf(path), name) } }
                                            .onSuccess {
                                                repository.changed()
                                                complete(it.name)
                                            }
                                    }
                                },
                            )
                        }
                        if (editorMode == EditorMode.Simple) {
                            SimpleBar(
                                text = value.text,
                                cursor = value.selection.start,
                                onAction = ::act,
                                onPhoto = {
                                    imagePicker.launch(
                                        androidx.activity.result.PickVisualMediaRequest(androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia.ImageOnly),
                                    )
                                },
                                onHandwriting = InkBlockHost.create?.let { create ->
                                    {
                                        val embed = runCatching { create(path) }.getOrNull()
                                        if (embed != null) apply(BlockInsert.inkBlock(current(), embed))
                                    }
                                },
                                modifier = Modifier.imePadding(),
                            )
                        } else FormattingBar(
                            onAction = ::act,
                            link = MarkdownEditing.wikilinkAt(value.text, value.selection.start),
                            tag = tagAt(value.text, spans, value.selection.start),
                            onOpenLink = ::openTarget,
                            onTag = navigation.onTag,
                            headingLevel = headingLevelAt(value.text, value.selection.start),
                            onTask = taskLine != null,
                            // `f3_md_live`: Bold and Italic show as on while the caret is in bold or italic text.
                            bold = spans.any { it.kind == org.inkstead.app.library.MdSpanKind.Bold && value.selection.start in it.start..it.end },
                            italic = spans.any { it.kind == org.inkstead.app.library.MdSpanKind.Italic && value.selection.start in it.start..it.end },
                            onList = MarkdownEditing.lineStart(value.text, value.selection.start).let { at ->
                                val line = value.text.substring(at, MarkdownEditing.lineEnd(value.text, at)).trimStart()
                                (line.startsWith("- ") || line.startsWith("* ")) && !line.startsWith("- [")
                            },
                            linking = queryText != null,
                            modifier = Modifier.imePadding(),
                            // M3: on a phone Insert (+) ends the format bar.
                            insert = if ((lumen || phoneBar) && view != NoteView.Reading) {
                                {
                                    InsertMenuButton(
                                        env = blockEnv,
                                        notePath = path,
                                        onAction = ::act,
                                        onTemplate = { insertingTemplate = true },
                                        onEmbed = { embedding = true },
                                        openNow = slashInsert,
                                        onOpened = { slashInsert = false },
                                    )
                                }
                            } else null,
                            context = {
                                org.inkstead.app.workspace.TextDragHandle(value.text.substring(minOf(value.selection.start, value.selection.end), maxOf(value.selection.start, value.selection.end)))
                                // M9: an image embedded at the caret drags out as the image itself.
                                org.inkstead.app.workspace.ImageDragHandle(imageFile, imageFile?.let { org.inkstead.app.ink.NoteImages.mimeType(it.name) })
                                natural?.let { nd -> NaturalDateChip(nd) { apply(applyNaturalDate(current(), nd, taskSyntaxDataview)) } }
                            },
                            extra = { tiles, done ->
                                RichFormatButtons(
                                    env = blockEnv,
                                    notePath = path,
                                    onAction = { action ->
                                        act(action)
                                        done()
                                    },
                                    onTaskDate = if (taskLine != null) ({
                                        taskSheet = true
                                        done()
                                    }) else null,
                                    onImage = {
                                        imagePicker.launch(
                                            androidx.activity.result.PickVisualMediaRequest(androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia.ImageOnly),
                                        )
                                        done()
                                    },
                                    tiles = tiles,
                                )
                            },
                        )
                    }
                }
                if (wide && viewsOpen && noteViews != null) {
                    Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                    org.inkstead.app.ai.NoteViewsPanel(
                        noteViews,
                        sheet = false,
                        onClose = { viewsOpen = false },
                        modifier = Modifier.width(380.dp).fillMaxHeight().then(panel),
                        onCopied = ::viewCopied,
                        onOpenSource = { ref -> openViewSource(ref.path) },
                        show = { t, _ -> scope.launch { snackbar.showSnackbar(t) } },
                        onMakeCards = if (aiSheets.makesCards) { v -> makeCardsFromThisNote(v) } else null,
                    )
                }
                noteSide?.takeIf { wide }?.let { side ->
                    Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                    org.inkstead.app.study.NoteSidePanel(side, beside = true, onClose = { noteSide = null }, modifier = Modifier.width(380.dp).fillMaxHeight())
                }
                if (sideInfo && infoOpen && info != null) {
                    Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                    Column(Modifier.width(infoWidth).fillMaxHeight().then(panel)) {
                        InfoTabs(infoTab, onTab = { infoTab = it }, onClose = { infoOpen = false }, lumen = settings.lumen.markdown)
                        if (settings.lumen.markdown && infoTab == InfoTab.Versions) {
                            InspectorVersions(repository, path, showsHistory, ::openHistory, Modifier.weight(1f))
                        } else if (infoTab == InfoTab.Graph) {
                            GraphPanel(
                                repository, path, onOpen = ::openGraphNode, onExpand = { graphFullScreen = true },
                                modifier = Modifier.weight(1f),
                            )
                        } else {
                            InfoPanel(
                                info = info,
                                onOpenRef = { navigation.onOpenPath(it.sourcePath, it.line) },
                                onTag = navigation.onTag,
                                onLinkMention = ::linkMention,
                                onEditYaml = ::editYaml,
                                onAddProperty = ::setProperty,
                                onAddTag = ::addTag,
                                onTagSheet = { tagSheetTag = it },
                                modifier = Modifier.weight(1f),
                                section = infoTab,
                            )
                        }
                    }
                }
            }
        }
        }
        SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter).padding(bottom = 72.dp))
        reviewingCard?.let { request ->
            org.inkstead.app.study.ReviewSessionDialog(
                repository = repository,
                request = request,
                onDismiss = { reviewingCard = null },
                onOpen = { targetPath, targetLine ->
                    reviewingCard = null
                    navigation.onOpenPath(targetPath, targetLine)
                },
            )
        }
        SelectionToolsHost(selectionTool, onDone = { selectionTool = null }, onMessage = { scope.launch { snackbar.showSnackbar(it) } })
        webRefresh?.let { refresh ->
            WebNoteChangesSheet(
                savedOn = WebNoteText.saved(value.text),
                refresh = refresh,
                onKeep = { webRefresh = null },
                onUpdate = {
                    // Merged by the core; the old text stays in version history.
                    applyWebUpdate(refresh.text)
                    webRefresh = null
                },
            )
        }

        if (showsHistory) {
            VersionHistoryDialog(
                history = HistoryBridge.of(repository.library),
                initialVersion = initialVersion,
                path = path,
                onClose = { showsHistory = false },
                onRestored = { version ->
                    showsHistory = false
                    val text = session.reload()
                    value = TextFieldValue(text, TextRange(value.selection.start.coerceAtMost(text.length)))
                    refreshHistory()
                    val moment = versionMoment(version.timeMs, uiLocale)
                    scope.launch {
                        val result = snackbar.showSnackbar(
                            uiResources.getString(R.string.history_restored_toast, moment),
                            actionLabel = uiResources.getString(R.string.undo),
                        )
                        if (result == SnackbarResult.ActionPerformed) undo()
                    }
                },
                onCopied = { copy ->
                    showsHistory = false
                    repository.changed()
                    navigation.onOpenPath(copy.path, null)
                    scope.launch {
                        snackbar.showSnackbar(uiResources.getString(R.string.history_copied_toast, copy.name))
                    }
                },
            )
        }
        if (embedding) {
            EmbedPicker(repository, path, onDismiss = { embedding = false }) { item ->
                embedding = false
                apply(BlockInsert.embed(current(), item.path))
            }
        }
        if (insertingTemplate) {
            InsertTemplateFlow(repository, path, title, noteText = { value.text }, onDismiss = { insertingTemplate = false }) { result ->
                insertingTemplate = false
                val edit = current()
                val at = edit.selMin
                val text = edit.text.substring(0, at) + result.text + edit.text.substring(edit.selMax)
                apply(TextEdit(text, at + (result.cursor ?: result.text.length).coerceIn(0, result.text.length)))
            }
        }
        if (renaming) {
            org.inkstead.app.ui.NameDialog(
                title = stringResource(R.string.rename_note),
                initial = noteRenameName(path),
                confirmLabel = stringResource(R.string.action_rename),
                onDismiss = { renaming = false },
                placeholder = stringResource(R.string.name_placeholder_note),
            ) { name ->
                renaming = false
                scope.launch {
                    runCatching { repository.io { prepareNoteRename(path, name) { backlinks(path) } } }
                        .onSuccess { rename ->
                            if (rename != null) {
                                if (rename.requiresConfirmation) pendingRename = rename else renameNote(rename)
                            }
                        }
                        .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
                }
            }
        }
        pendingRename?.let { rename ->
            InkAlertDialog(
                onDismissRequest = { pendingRename = null },
                title = { Text(stringResource(R.string.md_update_links)) },
                text = { Text(stringResource(R.string.md_update_links_body)) },
                confirmButton = {
                    InkButton(stringResource(R.string.md_update_links), {
                        pendingRename = null
                        renameNote(rename)
                    }, style = InkButtonStyle.Quiet)
                },
                dismissButton = {
                    InkButton(stringResource(R.string.cancel), { pendingRename = null }, style = InkButtonStyle.Quiet)
                },
            )
        }
        moving?.let { item ->
            org.inkstead.app.ui.MoveDialog(repository, item, onDismiss = { moving = null }) { target ->
                moving = null
                moveNote(target)
            }
        }
        if (editorSheet) {
            EditorModeSheet(
                current = editorMode,
                compact = width.isCompact,
                onChoose = { mode, forEveryNote ->
                    editorSheet = false
                    setEditorMode(mode, forEveryNote)
                },
                onDismiss = { editorSheet = false },
            )
        }
        if (taskSheet && taskLine != null) {
            TaskDatePicker(
                title = taskLine.text,
                kind = org.inkstead.app.tasks.TaskPickerModel.Kind.Markdown,
                initial = taskLine.fields,
                anchor = null,
                markedDays = emptySet(),
                preview = { fields -> TaskLine.write(taskLine, fields, taskSyntaxDataview) },
                previewLabel = stringResource(R.string.kb_written_to_file),
                notebookNote = null,
                otherTime = org.inkstead.app.tasks.TaskDates.parseTime(knowledgeSettings[KnowledgeSettings.TASKS_REMINDER_TIME]) ?: java.time.LocalTime.of(16, 0),
                onDismiss = { taskSheet = false },
                onDone = { fields ->
                    taskSheet = false
                    apply(replaceLine(current(), cursorLine.first, TaskLine.write(taskLine, fields, taskSyntaxDataview)))
                    if (fields.reminder != null) Reminders.onReminderAdded(context, repository)
                },
            )
        }

        if (!wide && outlineOpen) {
            InkBottomSheet(onDismissRequest = { outlineOpen = false }) {
                // The sheet sits outside the editor's Lumen scope; the phone's outline takes the Lumen look too.
                CompositionLocalProvider(
                    org.inkstead.app.lumen.markdown.LocalLumenMarkdown provides
                        if (settings.lumen.markdown) org.inkstead.app.lumen.markdown.LumenMarkdownLook(wide = false) else null,
                ) {
                    OutlinePanel(headings, ::jump, Modifier.heightIn(max = 520.dp), cursor = value.selection.start)
                }
            }
        }
        if (!wide && viewsOpen && noteViews != null) {
            org.inkstead.app.ai.NoteViewsPanel(
                noteViews,
                sheet = true,
                onClose = { viewsOpen = false },
                onCopied = ::viewCopied,
                onOpenSource = { ref -> openViewSource(ref.path) },
                show = { t, _ -> scope.launch { snackbar.showSnackbar(t) } },
                onMakeCards = if (aiSheets.makesCards) { v -> makeCardsFromThisNote(v) } else null,
            )
        }
        noteSide?.takeIf { !wide }?.let { side ->
            org.inkstead.app.study.NoteSidePanel(side, beside = false, onClose = { noteSide = null })
        }
        if (!sideInfo && infoOpen && info != null) {
            // Fully open, so the graph's 480dp fit on a phone (M9).
            InkBottomSheet(
                onDismissRequest = { infoOpen = false },
                sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                containerColor = if (lumen) ink.sheetSurface else null,
            ) {
                // The modal lives outside the editor's composition local.
                CompositionLocalProvider(org.inkstead.app.lumen.markdown.LocalLumenMarkdown provides lumenLook) {
                    InfoTabs(infoTab, onTab = { infoTab = it }, onClose = { infoOpen = false }, lumen = settings.lumen.markdown, sheet = true)
                    if (settings.lumen.markdown && infoTab == InfoTab.Versions) {
                        InspectorVersions(repository, path, showsHistory, ::openHistory, Modifier.height(480.dp))
                    } else if (infoTab == InfoTab.Graph) {
                        GraphPanel(
                            repository, path,
                            onOpen = {
                                infoOpen = false
                                openGraphNode(it)
                            },
                            onExpand = { graphFullScreen = true },
                            modifier = Modifier.height(480.dp),
                        )
                    } else {
                        InfoPanel(
                            info = info,
                            onOpenRef = {
                                infoOpen = false
                                navigation.onOpenPath(it.sourcePath, it.line)
                            },
                            onTag = navigation.onTag,
                            onLinkMention = ::linkMention,
                            onEditYaml = ::editYaml,
                            onAddProperty = ::setProperty,
                            onAddTag = ::addTag,
                            onTagSheet = { tagSheetTag = it },
                            modifier = Modifier.heightIn(max = 560.dp).then(
                                if (lumen && infoTab == InfoTab.Links) Modifier.background(ink.sheetSurface).padding(horizontal = 12.dp) else Modifier,
                            ),
                            section = infoTab,
                        )
                    }
                }
            }
        }
        if (graphFullScreen) {
            GraphDialog(repository, path, title, onOpen = ::openGraphNode, onClose = { graphFullScreen = false })
        }
        tagSheetTag?.let { activeTag ->
            val canMerge = org.inkstead.app.library.TagActions.mergeTargets(activeTag, allTags).isNotEmpty()
            org.inkstead.app.ui.TagActionSheet(
                tag = activeTag,
                canMerge = canMerge,
                onDismiss = { tagSheetTag = null },
                onViewNotes = {
                    tagSheetTag = null
                    infoOpen = false
                    navigation.onTag(activeTag)
                },
                onBoardView = {
                    tagSheetTag = null
                    infoOpen = false
                    navigation.onTagBoard?.invoke(activeTag) ?: navigation.onTag(activeTag)
                },
                onRename = {
                    tagSheetTag = null
                    renamingTag = activeTag
                },
                onMerge = {
                    tagSheetTag = null
                    mergingTag = activeTag
                },
                onRemoveFromNote = {
                    tagSheetTag = null
                    scope.launch {
                        session.flush()
                        runCatching { repository.io { removeTagFromNote(session.path, activeTag) } }
                            .onSuccess { changed ->
                                if (changed) reloadNoteAfterTagEdit()
                            }
                            .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
                    }
                },
            )
        }
        renamingTag?.let { oldTag ->
            org.inkstead.app.ui.RenameTagDialog(
                initialTag = oldTag,
                onDismiss = { renamingTag = null },
                onConfirm = { newTag ->
                    renamingTag = null
                    scope.launch {
                        session.flush()
                        runCatching { repository.io { renameTag(oldTag, newTag) } }
                            .onSuccess { report ->
                                reloadNoteAfterTagEdit()
                                if (report.skippedLockedNotes > 0) {
                                    snackbar.showSnackbar(uiResources.getString(R.string.tag_op_skipped_locked, report.skippedLockedNotes))
                                }
                            }
                            .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
                    }
                },
            )
        }
        mergingTag?.let { sourceTag ->
            org.inkstead.app.ui.MergeTagSheet(
                sourceTag = sourceTag,
                allTags = allTags,
                onDismiss = { mergingTag = null },
                onMerge = { targetTag ->
                    mergingTag = null
                    scope.launch {
                        session.flush()
                        runCatching { repository.io { mergeTags(sourceTag, targetTag) } }
                            .onSuccess { report ->
                                reloadNoteAfterTagEdit()
                                if (report.skippedLockedNotes > 0) {
                                    snackbar.showSnackbar(uiResources.getString(R.string.tag_op_skipped_locked, report.skippedLockedNotes))
                                }
                            }
                            .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
                    }
                },
            )
        }
        org.inkstead.app.ai.AiSheetsHost(
            aiSheets,
            onOpen = { p ->
                // A spot in this note moves the cursor there; anything else opens in the app.
                if (p.path == path && p.anchor.kind == org.inkstead.app.ai.AnchorKind.Line) {
                    jump(MarkdownEditing.offsetOfLine(value.text, p.anchor.line))
                } else if (p.anchor.kind == org.inkstead.app.ai.AnchorKind.DocPage) {
                    navigation.onOpenPath("${p.path}#page=${p.anchor.page + 1}", null)
                } else {
                    navigation.onOpenPath(org.inkstead.app.ai.AiLogic.linkOf(p).path, p.anchor.line.takeIf { p.anchor.kind == org.inkstead.app.ai.AnchorKind.Line })
                }
            },
            // "Insert" goes through the editor, so it is one undo step and saves like typing.
            insertInEditor = { markdown ->
                val text = value.text
                val at = org.inkstead.app.ai.AiLogic.insertOffset(text)
                val block = org.inkstead.app.ai.AiLogic.insertBlock(markdown, text, at)
                apply(TextEdit(text.substring(0, at) + block + text.substring(at), at + block.length))
            },
        )
    }
}

/** The level of the heading on the cursor's line, 0 when it is no heading. */
private fun headingLevelAt(text: String, offset: Int): Int {
    val start = MarkdownEditing.lineStart(text, offset.coerceIn(0, text.length))
    var n = 0
    while (start + n < text.length && text[start + n] == '#') n++
    return if (n in 1..6 && start + n < text.length && text[start + n] == ' ') n else 0
}

/** The tag under the cursor ("a/b"), for the formatting bar's chip. */
private fun tagAt(text: String, spans: List<MdSpan>, offset: Int): String? =
    spans.firstOrNull { it.kind == MdSpanKind.Tag && offset in it.start..it.end && it.end <= text.length }
        ?.let { text.substring(it.start, it.end).removePrefix("#") }

@Composable
private fun rememberNoteInfo(
    repository: InkRepository,
    path: String,
    properties: List<NoteProperty>,
    text: String,
    spans: List<MdSpan>,
    lumen: Boolean,
): NoteInfo {
    val encryption = if (lumen) org.inkstead.app.encryption.LocalEncryption.current?.model?.status
        ?: org.inkstead.app.encryption.EncryptionStatus.NONE else null
    // Drop cached excerpts immediately on lock, before the next IO result arrives.
    var refs by remember(repository, path, encryption) { mutableStateOf(MentionSources()) }
    LaunchedEffect(repository, path, repository.revision, repository.indexRevision, encryption) {
        // Mentions come from the index: read again once the core has finished filling it.
        val filling = repository.indexFilling()
        refs = runCatching {
            repository.io {
                val linked = backlinks(path)
                val unlinked = unlinkedMentions(path)
                if (encryption == null) MentionSources(linked, unlinked)
                else visibleSources(linked, unlinked, encryption) { item(it) }
            }
        }.getOrDefault(MentionSources())
        if (filling) repository.awaitIndex()
    }
    // Tags from the core's spans and the "tags" property; the app does not parse Markdown itself.
    val tags = remember(text, spans, properties) {
        val inText = spans.filter { it.kind == MdSpanKind.Tag && it.end <= text.length }
            .map { text.substring(it.start, it.end).removePrefix("#") }
        val inProperties = properties.filter { it.key == "tags" }
            .flatMap { propertyText(it.value).split(',') }
            .map { it.trim().removePrefix("#") }
        (inText + inProperties).filter { it.isNotEmpty() }.distinct()
    }
    // Details: words outside the front matter, tasks and links out, from the core's spans.
    val counts = remember(text, spans) {
        val front = spans.firstOrNull { it.kind == MdSpanKind.FrontMatter && it.end <= text.length }
        val body = if (front != null) text.removeRange(front.start, front.end) else text
        val words = body.split(Regex("\\s+")).count { w -> w.any { it.isLetterOrDigit() } }
        val done = spans.count { it.kind == MdSpanKind.TaskDone }
        val open = spans.count { it.kind == MdSpanKind.TaskOpen }
        val links = spans.count { it.kind == MdSpanKind.Link || it.kind == MdSpanKind.Wikilink || it.kind == MdSpanKind.Embed }
        intArrayOf(words, done, done + open, links)
    }
    var created by remember(path) { mutableStateOf(0L) }
    var modified by remember(path) { mutableStateOf(0L) }
    LaunchedEffect(path, text) {
        runCatching { repository.io { item(path) } }.getOrNull()?.let { created = it.createdMs; modified = it.modifiedMs }
    }
    return NoteInfo(properties, tags, refs.linked, refs.unlinked, path, counts[0], counts[1], counts[2], counts[3], created, modified, refs.icons)
}

@Composable
private fun NoteTitleBar(
    compact: Boolean,
    title: String,
    folder: String,
    view: NoteView,
    canUndo: Boolean,
    canRedo: Boolean,
    outlineOpen: Boolean,
    infoOpen: Boolean,
    onBack: () -> Unit,
    onOutline: () -> Unit,
    onInfo: () -> Unit,
    onUndo: () -> Unit,
    onRedo: () -> Unit,
    onView: (NoteView) -> Unit,
    showsViews: Boolean = true,
    onShare: (() -> Unit)? = null,
    insert: @Composable () -> Unit = {},
    extra: @Composable () -> Unit = {},
) {
    if (org.inkstead.app.lumen.markdown.LocalLumenMarkdown.current != null) {
        org.inkstead.app.lumen.markdown.LumenNoteTitleBar(
            compact, title, folder, view, canUndo, canRedo, outlineOpen, infoOpen,
            onBack, onOutline, onInfo, onUndo, onRedo, onView, showsViews, onShare, extra,
        )
        return
    }
    val ink = LocalInkColors.current
    val context = LocalContext.current
    var viewMenu by remember { mutableStateOf(false) }
    val views = listOf(
        NoteView.Live to R.string.view_live,
        NoteView.Source to R.string.view_source,
        NoteView.Reading to R.string.view_reading,
    )
    // On a phone (M9) the outline is in the view menu, redo shows once there is something to
    // redo and the buttons sit closer, so the title keeps some room.
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(if (compact) 0.dp else 6.dp),
        modifier = Modifier
            .fillMaxWidth()
            // 64 high (M3 top app bar), taller when the text size needs it.
            .heightIn(min = 64.dp)
            .background(ink.surface)
            .padding(horizontal = if (compact) Spacing.s1 else Spacing.s3),
    ) {
        BarButton(R.drawable.ic_back, R.string.note_back, onClick = onBack, tag = "noteBack")
        // The title, then where the note is ("Physics / Lab notes") under it (`f3_md_live`); a phone shows the title alone.
        Column(Modifier.weight(1f).padding(start = 4.dp)) {
            Text(
                title,
                style = MaterialTheme.typography.titleLarge,
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.testTag("noteTitle"),
            )
            if (!compact) {
                Text(
                    if (folder.isEmpty()) folderLabel(context, folder) else folder.replace("/", " / "),
                    style = MaterialTheme.typography.labelMedium,
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.testTag("noteFolder"),
                )
            }
        }
        // Outline follows the title (`f3_md_live`).
        if (!compact) {
            BarButton(R.drawable.ic_sidebar, R.string.outline, pressed = outlineOpen, onClick = onOutline, tag = "toggleOutline")
        }
        BarButton(R.drawable.ic_undo, R.string.undo, enabled = canUndo, onClick = onUndo, tag = "noteUndo")
        if (!compact || canRedo) {
            BarButton(R.drawable.ic_redo, R.string.redo, enabled = canRedo, onClick = onRedo, tag = "noteRedo")
        }
        // The views as a menu on a phone and at the largest text sizes, where the track would
        // push the title out of the bar.
        if (compact) {
            // A phone (Ali 2026-11-26, M2): Views, Editor and Outline are in More; Insert ends the format bar (M3).
        } else if (!showsViews) {
            // Simple (#184): no views.
        } else if (LocalDensity.current.fontScale < 1.5f) {
            BarDivider()
            // The views as a Material 3 segmented button (`f3_md_live`: Live, Source, Reading).
            Box(Modifier.testTag("viewMode")) {
                org.inkstead.inkdesign.InkSegmented(
                    options = views.map { (_, label) -> stringResource(label) },
                    selected = views.indexOfFirst { it.first == view }.coerceAtLeast(0),
                    onSelect = { onView(views[it].first) },
                    tags = views.map { (mode, _) -> "view-${mode.name}" },
                )
            }
        } else {
            Box {
                BarButton(
                    when (view) {
                        NoteView.Source -> R.drawable.ic_code
                        NoteView.Live -> R.drawable.ic_text
                        NoteView.Reading -> R.drawable.ic_eye
                    },
                    R.string.view_mode,
                    onClick = { viewMenu = true },
                    tag = "viewMode",
                )
                InkDropdownMenu(expanded = viewMenu, onDismissRequest = { viewMenu = false }) {
                    views.forEach { (mode, label) ->
                        DropdownMenuItem(
                            text = { Text(stringResource(label)) },
                            trailingIcon = { if (mode == view) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                            onClick = {
                                viewMenu = false
                                onView(mode)
                            },
                            modifier = Modifier.testTag("view-${mode.name}"),
                        )
                    }
                    if (compact) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.outline)) },
                            trailingIcon = { if (outlineOpen) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                            onClick = {
                                viewMenu = false
                                onOutline()
                            },
                            modifier = Modifier.testTag("toggleOutline"),
                        )
                    }
                }
            }
        }
        if (!compact) insert()
        BarButton(R.drawable.ic_info, R.string.note_info, pressed = infoOpen, onClick = onInfo, tag = "toggleInfo")
        if (!compact && onShare != null) BarButton(R.drawable.ic_share, R.string.nb_share, onClick = onShare, tag = "noteShare")
        if (!compact) BarDivider()
        extra()
    }
}

@Composable
private fun BarButton(icon: Int, label: Int, enabled: Boolean = true, pressed: Boolean? = null, tag: String? = null, onClick: () -> Unit) {
    val modifier = if (tag != null) Modifier.testTag(tag) else Modifier
    org.inkstead.app.a11y.LargeToolbarLabel(stringResource(label)) {
        if (pressed != null) InkToolbarToggle(painterResource(icon), stringResource(label), pressed, { onClick() }, modifier = modifier, enabled = enabled)
        else InkToolbarButton(painterResource(icon), stringResource(label), onClick, modifier = modifier, enabled = enabled)
    }
}

/**
 * The embed picker shares the editor's link suggestions and inserts only after a selection.
 */
@Composable
private fun EmbedPicker(
    repository: InkRepository,
    path: String,
    onDismiss: () -> Unit,
    onPick: (LibraryItem) -> Unit,
) {
    var query by remember { mutableStateOf("") }
    var matches by remember { mutableStateOf<List<LibraryItem>?>(null) }
    val folder = LibraryPaths.parentOf(path)
    LaunchedEffect(query, repository, path) {
        delay(60)
        matches = runCatching {
            repository.io {
                val found = if (query.isBlank()) {
                    quickSwitch("", 20) + listFolder(folder, org.inkstead.app.library.SortOrder.Default)
                } else {
                    quickSwitch(query, 20)
                }
                found.asSequence().filter {
                    it.path != path && (it.kind == ItemKind.Note || it.kind == ItemKind.File)
                }.distinctBy { it.path }.take(8).toList()
            }
        }.getOrDefault(emptyList())
    }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.md_insert_embed)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                InkTextField(
                    query,
                    onValueChange = { input ->
                        query = input
                        matches = null
                    },
                    label = stringResource(R.string.md_embed_search),
                    modifier = Modifier.fillMaxWidth(),
                )
                matches?.let { items ->
                    if (items.isEmpty()) {
                        Text(stringResource(R.string.md_embed_no_matches))
                    } else {
                        LinkSuggestions(query, folder, items, onPick, onCreate = null, onCancel = null)
                    }
                }
            }
        },
        confirmButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

@Composable
private fun LinkSuggestions(
    query: String,
    folder: String,
    items: List<LibraryItem>,
    onPick: (LibraryItem) -> Unit,
    onCreate: ((String) -> Unit)?,
    onCancel: (() -> Unit)?,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val name = LibraryPaths.cleanName(query)
    val rowShape = RoundedCornerShape(10.dp)
    Box(Modifier.fillMaxWidth().padding(horizontal = Spacing.s3), contentAlignment = Alignment.Center) {
        Surface(
            color = ink.surfaceRaised,
            shape = RoundedCornerShape(16.dp),
            border = androidx.compose.foundation.BorderStroke(1.dp, ink.outline),
            shadowElevation = 8.dp,
            modifier = Modifier.widthIn(max = 420.dp).fillMaxWidth().testTag("linkSuggestions"),
        ) {
            Column(Modifier.heightIn(max = 320.dp).verticalScroll(rememberScrollState()).padding(6.dp)) {
                // No header: the rows start at once (Ali 2026-11-26, M4).
                items.forEachIndexed { index, item ->
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(rowShape)
                            .background(if (index == 0) LinkSuggestionsTokens.readyFill(ink) else Color.Transparent, rowShape)
                            .clickable(role = Role.Button) { onPick(item) }
                            .heightIn(min = 44.dp)
                            .padding(horizontal = 10.dp),
                    ) {
                        Icon(painterResource(iconFor(item.kind, item.path)), contentDescription = null, tint = if (index == 0) ink.accent else ink.onSurfaceMuted)
                        Text(
                            matched(item.name, query, ink.accent),
                            style = MaterialTheme.typography.bodyLarge,
                            color = ink.onSurface,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                        Text(folderLabel(context, item.parent), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                    }
                }
                if (onCreate != null && name != null && items.none { it.name.equals(name, ignoreCase = true) }) {
                    HorizontalDivider(color = ink.outline, modifier = Modifier.padding(horizontal = 4.dp, vertical = 6.dp))
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(rowShape)
                            .clickable(role = Role.Button) { onCreate(name) }
                            .heightIn(min = 44.dp)
                            .padding(horizontal = 10.dp)
                            .testTag("createLinked"),
                    ) {
                        Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.onSurfaceMuted)
                        Text(
                            stringResource(R.string.create_note_named, isolate(name)),
                            style = MaterialTheme.typography.bodyLarge,
                            color = ink.onSurface,
                            modifier = Modifier.weight(1f),
                        )
                        Text(
                            stringResource(R.string.link_create_in, folderLabel(context, folder)),
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.onSurfaceMuted,
                            maxLines = 1,
                        )
                    }
                }
                if (onCancel != null) Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth().padding(start = 10.dp, end = 4.dp),
                ) {
                    // M4: the keys only with a hardware keyboard; on touch, Cancel alone.
                    val keyboard = androidx.compose.ui.platform.LocalConfiguration.current.keyboard == android.content.res.Configuration.KEYBOARD_QWERTY
                    Text(
                        if (keyboard) stringResource(R.string.md_link_keys) else "",
                        style = MaterialTheme.typography.labelMedium,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.weight(1f),
                    )
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .heightIn(min = 44.dp)
                            .clickable(role = Role.Button, onClick = onCancel)
                            .padding(horizontal = 4.dp)
                            .testTag("linkCancel"),
                    ) {
                        Text(
                            stringResource(R.string.cancel),
                            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                            color = ink.onSurface,
                            modifier = Modifier
                                .background(LinkSuggestionsTokens.hover(ink), RoundedCornerShape(8.dp))
                                .padding(horizontal = 8.dp, vertical = 4.dp),
                        )
                    }
                }
            }
        }
    }
}

/** [name] with the first match of [query] in bold [accent]. */
private fun matched(name: String, query: String, accent: Color): androidx.compose.ui.text.AnnotatedString {
    val q = query.trim()
    val at = if (q.isEmpty()) -1 else name.indexOf(q, ignoreCase = true)
    return androidx.compose.ui.text.buildAnnotatedString {
        append(name)
        if (at >= 0) addStyle(androidx.compose.ui.text.SpanStyle(color = accent, fontWeight = FontWeight.Bold), at, at + q.length)
    }
}

/**
 * The floating formatting bar (MD-01, flow 3): heading, bold, italic and link to a note; list,
 * task and quote; then [extra] (the blocks). Strikethrough, highlight, code, web link and
 * numbered list are under "More formatting" at the end. The link and tag chips come first.
 */
@Composable
private fun FormattingBar(
    onAction: ((TextEdit) -> TextEdit) -> Unit,
    link: String?,
    tag: String?,
    onOpenLink: (String) -> Unit,
    onTag: (String) -> Unit,
    headingLevel: Int,
    onTask: Boolean,
    linking: Boolean,
    modifier: Modifier = Modifier,
    bold: Boolean = false,
    italic: Boolean = false,
    onList: Boolean = false,
    insert: (@Composable () -> Unit)? = null,
    /** What the caret is on and can be used now: the drag handles and a natural date. It stays in the bar. */
    context: @Composable () -> Unit = {},
    /** The blocks: as tiles that call `done` after acting in the Lumen phone's More sheet, else bar buttons. */
    extra: @Composable (tiles: Boolean, done: () -> Unit) -> Unit = { _, _ -> },
) {
    val ink = LocalInkColors.current
    // A Material 3 floating toolbar (`.fbar`): full corners, raised, no outline.
    val shape = RoundedCornerShape(28.dp)
    var more by remember { mutableStateOf(false) }
    var headings by remember { mutableStateOf(false) }
    val lumen = org.inkstead.app.lumen.markdown.LocalLumenMarkdown.current
    // `f3_md_heading`: Heading opens the level menu (the keyboard still cycles them).
    val headingButton: @Composable () -> Unit = {
        Box {
            FormatButton(if (headingLevel > 0) "H$headingLevel" else "H", R.string.format_heading, pressed = headingLevel > 0, family = ReadingFont) {
                headings = true
            }
            InkDropdownMenu(expanded = headings, onDismissRequest = { headings = false }, modifier = Modifier.testTag("headingMenu")) {
                Text(
                    stringResource(R.string.md_heading_level),
                    style = MaterialTheme.typography.labelLarge,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                )
                (0..4).forEach { level ->
                    DropdownMenuItem(
                        text = { Text(if (level == 0) stringResource(R.string.md_heading_body) else stringResource(R.string.md_heading_n, level)) },
                        trailingIcon = { if (level == headingLevel) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                        onClick = {
                            headings = false
                            onAction { MarkdownEditing.setHeading(it, level) }
                        },
                        modifier = Modifier.semantics { role = Role.RadioButton; selected = level == headingLevel }.testTag("heading-$level"),
                    )
                }
                if (headingLevel > 0) {
                    Text(
                        stringResource(R.string.md_heading_hint, headingLevel, "#".repeat(headingLevel)),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                    )
                }
            }
        }
    }
    val frame: @Composable (@Composable () -> Unit) -> Unit = if (lumen != null) {
        { buttons ->
            // On a tablet the capsule hugs its buttons, so none is cut under Hide keyboard (LumenFormatBarFrame).
            org.inkstead.app.lumen.markdown.LumenFormatBarFrame(modifier, testTag = "formattingBar", hug = lumen.wide) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                    modifier = Modifier.weight(1f, fill = !lumen.wide).horizontalScroll(rememberScrollState()).testTag("formattingBarButtons"),
                ) { buttons() }
                if (lumen.wide) org.inkstead.app.lumen.markdown.LumenHideKeyboardButton()
            }
        }
    } else {
        { buttons ->
            Box(modifier.fillMaxWidth().padding(horizontal = Spacing.s3, vertical = Spacing.s2), contentAlignment = Alignment.Center) {
                Surface(
                    color = ink.surfaceRaised,
                    shape = shape,
                    shadowElevation = 3.dp,
                    modifier = Modifier.testTag("formattingBar"),
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(2.dp),
                        modifier = Modifier
                            .horizontalScroll(rememberScrollState())
                            .padding(horizontal = Spacing.s2, vertical = 6.dp),
                    ) { buttons() }
                }
            }
        }
    }
    frame {
        if (lumen == null) {
            if (link != null) Chip(stringResource(R.string.open_link, isolate(link))) { onOpenLink(link) }
            if (tag != null) Chip(isolate("#$tag")) { onTag(tag) }
            headingButton()
        }
        FormatButton("B", R.string.format_bold, pressed = bold, weight = FontWeight.ExtraBold) { onAction { MarkdownEditing.wrap(it, "**") } }
        FormatButton("I", R.string.format_italic, pressed = italic, family = ReadingFont, italic = true) { onAction { MarkdownEditing.wrap(it, "*") } }
        if (lumen != null) {
            // Lumen (board `mk-fbar`): Strikethrough, Highlight and Code next to Bold and Italic instead of in More.
            RichButton(R.drawable.ic_strikethrough, stringResource(R.string.format_strike), "fmtStrike") { onAction { MarkdownEditing.wrap(it, "~~") } }
            RichButton(R.drawable.ic_highlighter, stringResource(R.string.format_highlight), "fmtHighlight") { onAction { MarkdownEditing.wrap(it, "==") } }
            RichButton(R.drawable.ic_code, stringResource(R.string.format_code), "fmtCode") { onAction { MarkdownEditing.wrap(it, "`") } }
        }
        BarDivider()
        // List and Checklist: what kind of line this is, one at a time (`f3_md_live`).
        Row(Modifier.selectableGroup()) {
            RichButton(R.drawable.ic_list, stringResource(R.string.format_bullets), "fmtBullets", pressed = onList, role = Role.RadioButton) {
                onAction { MarkdownEditing.toggleLinePrefix(it, "- ") }
            }
            RichButton(R.drawable.ic_kb_checklist, stringResource(R.string.format_task), "fmtTask", pressed = onTask, role = Role.RadioButton) {
                onAction { MarkdownEditing.toggleLinePrefix(it, "- [ ] ") }
            }
        }
        if (lumen == null) BarDivider()
        RichButton(R.drawable.ic_link, stringResource(R.string.format_wikilink), "fmtLink", pressed = linking) {
            onAction(MarkdownEditing::insertWikilink)
        }
        if (lumen != null) {
            insert?.invoke()
            if (!lumen.wide) org.inkstead.app.lumen.markdown.LumenHideKeyboardButton()
            headingButton()
        }
        RichButton(R.drawable.ic_callout_quote, stringResource(R.string.format_quote), "fmtQuote") {
            onAction { MarkdownEditing.toggleLinePrefix(it, "> ") }
        }
        if (lumen != null) {
            if (link != null) Chip(stringResource(R.string.open_link, isolate(link))) { onOpenLink(link) }
            if (tag != null) Chip(isolate("#$tag")) { onTag(tag) }
        }
        context()
        if (lumen == null) extra(false) {}
        Box {
            RichButton(R.drawable.ic_more, stringResource(R.string.format_more), "fmtMore") { more = true }
            if (lumen != null) {
                if (more) LumenFormatSheet(onAction, extra) { more = false }
            } else InkDropdownMenu(expanded = more, onDismissRequest = { more = false }) {
                listOf<Pair<Int, (TextEdit) -> TextEdit>>(
                    R.string.format_strike to { e: TextEdit -> MarkdownEditing.wrap(e, "~~") },
                    R.string.format_highlight to { e: TextEdit -> MarkdownEditing.wrap(e, "==") },
                    R.string.format_code to { e: TextEdit -> MarkdownEditing.wrap(e, "`") },
                    R.string.format_link to { e: TextEdit -> MarkdownEditing.insertLink(e) },
                    R.string.format_numbers to { e: TextEdit -> MarkdownEditing.toggleLinePrefix(e, "1. ") },
                ).forEach { (label, action) ->
                    DropdownMenuItem(
                        text = { Text(stringResource(label)) },
                        onClick = {
                            more = false
                            onAction(action)
                        },
                    )
                }
            }
        }
        if (lumen == null) insert?.invoke()
    }
}

@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class, androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun LumenFormatSheet(
    onAction: ((TextEdit) -> TextEdit) -> Unit,
    extra: @Composable (tiles: Boolean, done: () -> Unit) -> Unit,
    done: () -> Unit,
) {
    val ink = LocalInkColors.current
    InkBottomSheet(
        onDismissRequest = done,
        modifier = Modifier.testTag("fmtMoreSheet"),
        // Open in full: half open, the last row would sit under the edge of the screen.
        sheetState = androidx.compose.material3.rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        // Large text makes the tiles taller than the screen, so they scroll.
        Column(Modifier.verticalScroll(rememberScrollState())) {
            Text(
                stringResource(R.string.format_more),
                style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold),
                color = ink.onSurface,
                modifier = Modifier.padding(horizontal = Spacing.s5, vertical = Spacing.s2).semantics { heading() },
            )
            androidx.compose.foundation.layout.FlowRow(Modifier.fillMaxWidth().padding(horizontal = Spacing.s3)) {
                listOf<Triple<Int, Int, (TextEdit) -> TextEdit>>(
                    Triple(R.drawable.ic_globe, R.string.format_link) { e -> MarkdownEditing.insertLink(e) },
                    Triple(R.drawable.ic_list, R.string.format_numbers) { e -> MarkdownEditing.toggleLinePrefix(e, "1. ") },
                ).zip(listOf("fmtWebLink", "fmtNumbers")).forEach { (item, testTag) ->
                    val (icon, label, action) = item
                    org.inkstead.app.lumen.markdown.LumenSheetAction(icon, stringResource(label), testTag) {
                        onAction(action)
                        done()
                    }
                }
            }
            Box(
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = Spacing.s3)
                    .padding(bottom = Spacing.s5)
                    .windowInsetsPadding(WindowInsets.navigationBars),
            ) { extra(true, done) }
        }
    }
}

/** A text button of the formatting bar: 40 high with 11 corners, on the accent container while it applies. */
@Composable
private fun FormatButton(
    symbol: String,
    label: Int,
    pressed: Boolean = false,
    family: FontFamily? = null,
    weight: FontWeight = FontWeight.SemiBold,
    italic: Boolean = false,
    onClick: () -> Unit,
) {
    val ink = LocalInkColors.current
    val description = stringResource(label)
    val target = if (org.inkstead.app.lumen.markdown.LocalLumenMarkdown.current != null) 48.dp else 44.dp
    val shape = RoundedCornerShape(11.dp)
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .heightIn(min = target)
            .widthIn(min = target)
            .clip(shape)
            .background(if (pressed) ink.accentContainer else Color.Transparent, shape)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {
                contentDescription = description
                selected = pressed
            }
            .padding(horizontal = 6.dp),
    ) {
        if (org.inkstead.app.lumen.markdown.LocalLumenMarkdown.current != null && (symbol == "B" || symbol == "I")) {
            val glyph = if (symbol == "B") MarkdownGlyph.Bold else MarkdownGlyph.Italic
            Icon(glyph.painter(), contentDescription = null, modifier = Modifier.size(24.dp),
                tint = if (pressed) ink.onAccentContainer else ink.onSurfaceMuted)
        } else Text(
            symbol,
            style = MaterialTheme.typography.titleMedium.copy(
                fontFamily = family,
                fontWeight = weight,
                fontStyle = if (italic) FontStyle.Italic else FontStyle.Normal,
            ),
            color = if (pressed) ink.onAccentContainer else ink.onSurface,
        )
    }
}

@Composable
private fun Chip(text: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.accentContainer,
        contentColor = ink.onAccentContainer,
        shape = MaterialTheme.shapes.small,
        modifier = Modifier
            .padding(end = Spacing.s2)
            .clickable(role = Role.Button, onClick = onClick)
            .testTag("linkChip"),
    ) {
        Text(text, style = MaterialTheme.typography.labelLarge, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis, modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp))
    }
}

/** The reminder field of a task line, as in docs/formats/tasks-format.md. */
private val REMINDER_MARK = Regex("\\(@\\d{4}-\\d{2}-\\d{2}[^)]*\\)")
