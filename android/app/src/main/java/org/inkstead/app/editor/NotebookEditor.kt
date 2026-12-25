// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.inkdesign.clearOfFold
import org.inkstead.inkdesign.rememberFoldWatch
import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.absolutePadding
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.layout.layout
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.key.utf16CodePoint
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.encryption.CoverableAndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.capture.LocalCaptureLocked
import org.inkstead.app.capture.LocalQuickCapturePhotoCanvas
import org.inkstead.app.audio.AudioOverlays
import org.inkstead.app.canvas.CanvasSelectionBar
import org.inkstead.app.canvas.EraserFilterBar
import org.inkstead.app.canvas.Minimap
import org.inkstead.app.canvas.ReadModeBar
import org.inkstead.app.canvas.RestyleBar
import org.inkstead.app.canvas.SelectionActions
import org.inkstead.app.canvas.ShapePanel
import org.inkstead.app.canvas.StickersSheet
import org.inkstead.app.canvas.TapeBar
import org.inkstead.app.canvas.TextBoxEditor
import org.inkstead.app.canvas.ZoomWindowPane
import org.inkstead.app.canvas.noticeText
import org.inkstead.app.canvas.zoomFrameGuide
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkEdge
import org.inkstead.app.design.InkPen
import org.inkstead.app.design.inkAwaitPenUp
import org.inkstead.app.design.inkToastHold
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.PopsIn
import org.inkstead.app.design.inkFadeIn
import org.inkstead.app.design.inkFadeOut
import org.inkstead.app.design.inkSlideIn
import org.inkstead.app.design.inkSlideOut
import org.inkstead.app.display.ToolbarPlacement
import org.inkstead.app.lumen.notebook.LumenHintRoom
import org.inkstead.app.lumen.notebook.LumenInspectorPanel
import org.inkstead.app.lumen.notebook.LumenInspectorSheet
import org.inkstead.app.lumen.notebook.LumenInspectorWidth
import org.inkstead.app.lumen.notebook.LumenPageActions
import org.inkstead.app.lumen.notebook.LumenToolTray
import org.inkstead.app.lumen.notebook.LumenWriteHint
import org.inkstead.app.lumen.notebook.lumenTools
import org.inkstead.app.lumen.notebook.LumenTrayBridge
import org.inkstead.app.lumen.notebook.LumenTrayDeviceClass
import org.inkstead.app.lumen.notebook.LumenTrayDock
import org.inkstead.app.lumen.notebook.LumenTrayLayer
import org.inkstead.app.lumen.notebook.LumenTrayLayout
import org.inkstead.app.lumen.notebook.LumenTrayState
import org.inkstead.app.lumen.whiteboard.boardBarDots
import org.inkstead.app.lumen.whiteboard.BoardControls
import org.inkstead.app.lumen.whiteboard.exportAreas
import org.inkstead.app.lumen.whiteboard.FrameControls
import org.inkstead.app.lumen.whiteboard.frameJson
import org.inkstead.app.lumen.whiteboard.orderedFrames
import org.inkstead.app.lumen.whiteboard.stepZoom
import org.inkstead.app.lumen.whiteboard.EmptyBoard
import org.inkstead.app.history.pageId
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorMessage
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.PagePaper
import org.inkstead.app.ui.KeyNavigation
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.WidthClass
import org.inkstead.app.ui.guardActivationKeys
import org.inkstead.app.ui.trackKeyNavigation
import org.inkstead.app.workspace.findActivity
import org.inkstead.app.workspace.notebookDropTarget
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkToolbarButton
import org.inkstead.inkdesign.InkToolbarToggle
import org.inkstead.inkdesign.TipTokens

/** What the paper sheet is open for. */
private data class PaperRequest(
    val forNewPage: Boolean,
    val pageIndex: Int,
    val defaults: Boolean = false,
    /** More pages to change with [pageIndex] (the overview's Paper). */
    val more: List<Int> = emptyList(),
)

/**
 * The notebook editor: title bar, the page with the low-latency ink surface, the pen tray, the
 * pen box, the pages panel and the paper sheet. All state lives in [controller].
 */
@Composable
fun NotebookEditorScreen(
    controller: EditorController,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    /** Quick Capture can route a camera photo without giving the editor a library repository. */
    photoLibraryRoot: String? = null,
    onOpenLink: (org.inkstead.app.ink.LinkTarget) -> Unit = {},
    notebookPath: String? = null,
) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val ink = LocalInkColors.current
    val captureOnly = LocalCaptureLocked.current
    val repository = LocalInkRepository.current
    val photoLibrary = photoLibraryRoot ?: repository?.libraryRoot
    androidx.compose.runtime.SideEffect { EditorCompositions.screen++ }
    // An autosave only bumps savedVersions. They live apart from [state], so a save does not
    // recompose the whole editor; read them from [saved], never from state.savedVersions.
    var state by remember(controller) { mutableStateOf(controller.state) }
    var saved by remember(controller) { mutableStateOf(controller.state.savedVersions) }
    // The open page changes with every page a scroll passes. It lives apart from [state] too, and
    // only small scopes read it (FollowPage), so a page change composes neither this screen nor
    // its body; read it from [page], never from state.currentIndex or state.currentPage here.
    var page by remember(controller) { mutableStateOf(OpenPage.of(controller.state)) }
    // TalkBack hears "Saved" after an autosave, at most once a minute (UI-20).
    val view = androidx.compose.ui.platform.LocalView.current
    LaunchedEffect(controller) {
        androidx.compose.runtime.snapshotFlow { saved.values.sum() }.collect { saves ->
            if (saves > 0) org.inkstead.app.a11y.Announcer.saved(view)
        }
    }
    // ...and the tool that is picked, when it changes (UI-20 item 11).
    val spokenTool = remember(controller) { arrayOfNulls<EditorTool>(1) }
    val announceSettings = LocalAppSettings.current
    LaunchedEffect(state.tool) {
        if (announceSettings?.announceToolChanges != false &&
            org.inkstead.app.a11y.AnnouncementPolicy.announcesTool(spokenTool[0], state.tool)
        ) {
            org.inkstead.app.a11y.Announcer.say(view, view.context.getString(state.tool.label))
        }
        spokenTool[0] = state.tool
    }
    // ...and "New content from …" when another device's ink lands on the page on screen (UI-20).
    LaunchedEffect(state.remoteArrivals) {
        if (state.remoteArrivals == 0 || announceSettings?.announceRemoteChanges == false) return@LaunchedEffect
        org.inkstead.app.a11y.Announcer.newContent(view, {
            repository?.let { repo -> org.inkstead.app.library.SyncWays.lastChangeFrom(repo.syncStatus, repo.io { devices() })?.name }
        })
    }
    // Phase 5 (M3 sizes, 3.1): open panels survive a fold, a split or a rotation (each recreates the activity).
    var penBoxOpen by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    var panelOpen by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    // Flow 2: Notebook info and Find in notebook open beside the page, on the trailing side.
    var infoOpen by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    var findOpen by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    // Flow 5: what the find bar found; its matches are boxed on the page and counted in the strip.
    val find = remember(controller) { NotebookFind() }
    // A page recognized from More goes into search at once, so find sees it without a restart.
    val findScope = rememberCoroutineScope()
    androidx.compose.runtime.DisposableEffect(controller, repository) {
        val l: (org.inkstead.app.ink.PageRecognition) -> Unit = { e ->
            if (e is org.inkstead.app.ink.PageRecognition.Finished && repository != null) {
                val path = controller.notebookPath.let { if (it.isEmpty()) "" else "$it/" } + e.pageId + ".text.json"
                findScope.launch { runCatching { repository.io { org.inkstead.app.math.SearchMathBridge.search?.search(this)?.refreshSearchSources(path) } } }
            }
        }
        controller.addRecognitionListener(l)
        onDispose { controller.removeRecognitionListener(l) }
    }
    var paper by remember { mutableStateOf<PaperRequest?>(null) }
    var notebookSettings by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    var showsHistory by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    // The page overview (PAG-08, `e2-overview`), full screen.
    var showsOverview by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    // Lumen supplies the notebook chrome and the whiteboard shares its draggable tray.
    val flags = LocalAppSettings.current?.lumen
    val isBoard by remember(controller) { androidx.compose.runtime.derivedStateOf { page.summary.isWhiteboard } }
    val lumenBoard = flags?.whiteboard == true && isBoard
    val lumen = lumenBoard || flags?.notebook == true
    var moreToolsOpen by remember { mutableStateOf(false) }
    var inspectorOpen by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    // Live math settings from the page menu (A1).
    var mathSettingsOpen by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    // Replay strokes (flow 2 `e2-replay`): null when not replaying.
    var strokeReplay by remember { mutableStateOf<StrokeReplayState?>(null) }
    var toast by remember { mutableStateOf<String?>(null) }
    // The toast's one action, such as Undo after Delete page (Material 3 Snackbar).
    var toastAction by remember { mutableStateOf<Pair<String, () -> Unit>?>(null) }
    var toastSerial by remember { mutableStateOf(0) }
    // M10: the chip next to a held finger (PEN-31) and what live math shows (AUD-21).
    var fingerChip by remember { mutableStateOf<FingerChip?>(null) }
    val liveUi = remember(controller) { LiveMathUi() }
    var fillGap by remember(controller) { mutableStateOf(controller.fillGapMm) }
    val focus = remember { FocusRequester() }
    // The M4 canvas (PEN-11 to PEN-29, PAG-11 to PAG-22); null keeps the M1 editor.
    val cv = rememberCanvasScreen(controller)
    var boardFrames by remember(controller) { mutableStateOf(false) }
    var boardExport by remember(controller) { mutableStateOf(false) }
    // The canvas's state changes with the page too: this function reads only the parts it needs.
    val reading by remember(cv) { androidx.compose.runtime.derivedStateOf { cv?.state?.readMode == true } }
    val capturePhotoCanvas = LocalQuickCapturePhotoCanvas.current
    if (capturePhotoCanvas != null && cv != null && !reading && !captureOnly) {
        DisposableEffect(capturePhotoCanvas, cv) {
            capturePhotoCanvas.value = cv
            onDispose { if (capturePhotoCanvas.value === cv) capturePhotoCanvas.value = null }
        }
    }
    val canvasNotice by remember(cv) { androidx.compose.runtime.derivedStateOf { cv?.state?.notice } }
    val canvasEditing by remember(cv) { androidx.compose.runtime.derivedStateOf { cv?.state?.editing != null } }
    // Focus mode (LRN-10) hides the title bar and the pages panel; the pens stay.
    val focused = org.inkstead.app.study.FocusMode.active
    // Read mode keeps the title bar (Ali 2026-11-26, A5); focus mode still clears the screen.
    val bare = focused
    ImmersiveWhile(bare)

    val messages = MessageTexts.load(context)
    fun show(text: String, action: Pair<String, () -> Unit>? = null) {
        toast = text
        toastAction = action
        toastSerial++
    }
    // The camera result belongs to this editor even when rotation replaces the toolbar that launched it.
    val pickers = cv?.let { rememberCanvasPickers(it, photoLibrary) { show(uiResources.getString(R.string.toast_edit_failed)) } }
    // Messages for this notebook from elsewhere, such as the pages a scan added (flow 10, Result A1).
    val notice = EditorNotices.pending.value
    LaunchedEffect(notice, controller.notebookPath) {
        EditorNotices.takeFor(controller.notebookPath)?.let { show(it) }
    }
    // M7: cards from handwriting, occlusion cards and their marks (LRN-06, LRN-07).
    val cards = remember(controller, repository) { repository?.let { org.inkstead.app.study.NotebookCards(it, controller) } }
    val cardScope = rememberCoroutineScope()
    // Flow 6, Tape A3: "Study them now" runs a session of just the cards the tape made.
    var tapeSession by remember { mutableStateOf<org.inkstead.app.study.StudySessionRequest?>(null) }
    // The tool the Tape pill goes back to when the tape is put away.
    var beforeTape by remember { mutableStateOf(EditorTool.Ballpoint) }
    // M5: recording and playback (AUD-01 to AUD-06); null without the audio core.
    val audio = if (captureOnly) null else {
        org.inkstead.app.audio.rememberNotebookAudio(controller) { text, action -> show(text, action) }
    }
    // Phase 5 (late frames): the editor needs which recording is loaded, not its position 30 times a second.
    val audioPlayer by org.inkstead.app.audio.PlayerReaders.state(0)
    // Flow 5: "Make flashcard" in the long-press menu on recorded ink makes a card from that ink.
    if (audio != null) {
        audio.makeCard = cards?.let { c ->
            {
                cardScope.launch {
                    if (!c.startFlashcard()) show(uiResources.getString(R.string.study_nothing_selected))
                }
            }
        }
    }
    // M5: summaries and questions (AUD-16, AUD-17); hidden when AI is off or missing.
    val libraryForFeatures = controller.libraryHandle.takeUnless { captureOnly }
    val aiSheets = org.inkstead.app.ai.rememberAiSheets(libraryForFeatures)
    // Flow 14 (S1): "Turn on AI features" in More while AI is off, also after the library card's Not now.
    val aiTurnOn = org.inkstead.app.ai.rememberAiTurnOn(libraryForFeatures)
    // Flow 14: Ask about the selection, and where its answer goes on the page (right of the selection).
    var selectionAsk by remember { mutableStateOf<org.inkstead.app.ai.AskState?>(null) }
    var askAnswerAt by remember { mutableStateOf<Pair<Float, Float>?>(null) }
    val askScope = rememberCoroutineScope()
    // UI-28: Look up, Translate or Search the web asked from the lasso.
    var selectionTool by remember { mutableStateOf<org.inkstead.app.selection.SelectionToolCall?>(null) }
    var convertToText by remember { mutableStateOf<ConvertToTextRequest?>(null) }
    // AUD-26: Listen to the notebook (f5-m12), with the device's voices.
    var listen by remember { mutableStateOf<org.inkstead.app.listen.ListenModel?>(null) }
    fun listenModel(markdown: String? = null, viewName: String? = null): org.inkstead.app.listen.ListenModel? {
        val service = aiSheets.service ?: return null
        return org.inkstead.app.listen.ListenModel(
            context = context,
            service = service,
            audio = runCatching { org.inkstead.app.audio.AudioBridge.support?.library(controller.libraryHandle) }.getOrNull(),
            path = controller.notebookPath,
            title = state.notebookTitle,
            notebookId = controller.notebookId,
            markdown = markdown,
            viewName = viewName,
            conversationOn = runCatching {
                service.aiState.shows(org.inkstead.app.ai.AiSwitch.Listen) &&
                    service.engineConfig(org.inkstead.app.ai.AiFeature.Summarize).engine != org.inkstead.app.ai.EngineKind.Off
            }.getOrDefault(false),
            key = { runCatching { org.inkstead.app.ai.AiKeyStore(context).key(service.keyId(service.engineConfig(org.inkstead.app.ai.AiFeature.Summarize))) }.getOrNull() },
        )
    }
    // AUD-25 (f5-m12 "Ask during the recording"): while this notebook records and AI and its switch are on.
    var askRecording by remember { mutableStateOf<org.inkstead.app.ai.AskRecordingModel?>(null) }
    val recordingHere = org.inkstead.app.audio.AudioRecorder.live.collectAsState().value?.takeIf { it.notebookId == controller.notebookId }
    val askRecordingShown = aiSheets.service?.let { s ->
        org.inkstead.app.ai.AiSwitchEvents.version
        runCatching {
            s.aiState.shows(org.inkstead.app.ai.AiSwitch.AskRecording) &&
                s.engineConfig(org.inkstead.app.ai.AiFeature.Ask).engine != org.inkstead.app.ai.EngineKind.Off
        }.getOrDefault(false)
    } == true
    LaunchedEffect(audio, askRecordingShown, recordingHere?.id) {
        val service = aiSheets.service
        audio?.onAsk = if (askRecordingShown && service != null && recordingHere != null) {
            {
                val rec = org.inkstead.app.audio.AudioRecorder.live.value
                if (rec != null) {
                    val item = runCatching { controller.libraryHandle.item(controller.notebookPath) }.getOrNull()
                    askRecording = org.inkstead.app.ai.AskRecordingModel(
                        service = service,
                        context = context,
                        notePath = controller.notebookPath,
                        recording = rec.id,
                        recordingId = rec.id,
                        // Unknown counts as private: its questions then stay in memory.
                        isPrivate = item?.encrypted ?: true,
                        key = { runCatching { org.inkstead.app.ai.AiKeyStore(context).key(service.keyId(service.engineConfig(org.inkstead.app.ai.AiFeature.Ask))) }.getOrNull() },
                    )
                }
            }
        } else {
            null
        }
    }
    // AUD-25: a recording here feeds the live transcript while Ask can be shown and the setting is on.
    val liveWanted = org.inkstead.app.audio.NotebookLiveTranscript.wanted(
        recording = !captureOnly && recordingHere != null,
        askShown = askRecordingShown,
        liveSetting = remember(recordingHere?.id, askRecording?.liveTurnedOn) { org.inkstead.app.speech.SpeechPrefs(context).load().liveTranscript },
        voiceNoteRecording = org.inkstead.app.speech.VoiceNoteRecorder.live.collectAsState().value != null,
    )
    LaunchedEffect(liveWanted) {
        val speech = if (liveWanted) runCatching { org.inkstead.app.speech.SpeechBridge.support?.library(controller.libraryHandle) }.getOrNull() else null
        val lang = org.inkstead.app.speech.SpeechPrefs(context).load().language.takeIf { it != "auto" } ?: java.util.Locale.getDefault().language
        org.inkstead.app.audio.NotebookLiveTranscript.update(context, liveWanted, speech, lang)
    }
    // Flow 14: the note's views (S5, S6), beside the page on a tablet, a sheet on a phone.
    var viewsOpen by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    // #873: the note's side panel (Listen, Make cards from this note): beside the page on a tablet, a sheet on a phone.
    // One panel at a time: it and the views close each other.
    var noteSide by remember { mutableStateOf<org.inkstead.app.study.NoteSide?>(null) }
    val noteCardDrafts = (noteSide as? org.inkstead.app.study.NoteSide.Cards)?.model
    if (noteCardDrafts != null) {
        DisposableEffect(noteCardDrafts) { onDispose { noteCardDrafts.stop() } }
    }
    fun openSide(side: org.inkstead.app.study.NoteSide) {
        viewsOpen = false
        noteSide = side
    }

    /** "Make cards from this note" (LRN-16 from the note): the deck named like its folder, the drafts at once. */
    fun makeCardsFromThisNote(view: org.inkstead.app.ai.SavedView? = null) {
        val service = aiSheets.service ?: return
        val repo = repository ?: return
        askScope.launch {
            runCatching { controller.saveAll() }
            // From a note view (LRN-16): the view's file is the source; the deck still follows the notebook's folder.
            val item = view?.let { org.inkstead.app.study.CardDraftText.viewItem(it.path, it.name) } ?: kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                runCatching { controller.libraryHandle.item(controller.notebookPath) }.getOrNull()
            } ?: return@launch
            val key = runCatching { org.inkstead.app.ai.AiKeyStore(context).key(service.keyId(service.engineConfig(org.inkstead.app.ai.AiFeature.Quiz))) }.getOrNull()
            openSide(org.inkstead.app.study.NoteSide.Cards(org.inkstead.app.study.CardsFromNoteModel(service, repo, org.inkstead.app.study.cardDecks(repo), key, note = item, startAtOnce = true)))
        }
    }
    // The panel on top while the end panels lie over the page (600–839 dp): the last one opened.
    var overlayTop by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf("") }
    val noteViews = remember(aiSheets, controller.notebookPath) {
        aiSheets.service?.let { org.inkstead.app.ai.NoteViewsState(it, controller.libraryHandle, controller.notebookPath) }
    }
    // Flow 14 "Copy to notes": the view went on the page in view (or a new page after it); Undo is that page's own undo,
    // the one step the core added, or, on a new page, the page goes again (to Deleted pages).
    fun viewCopied(done: org.inkstead.app.ai.CopiedView) {
        val copy = done.copy
        if (copy == null) {
            show(uiResources.getString(R.string.ai_views_copied_note, done.viewName))
            return
        }
        controller.reloadPages(copy.pageId)
        if (controller.state.currentPage.id == copy.pageId) controller.reloadPage()
        val number = controller.state.pages.indexOfFirst { it.id == copy.pageId } + 1
        show(
            uiResources.getString(R.string.ai_views_copied_page, done.viewName, number),
            uiResources.getString(R.string.undo) to {
                runCatching {
                    if (copy.newPage) {
                        controller.deletePages(listOf(copy.pageId))
                    } else {
                        controller.goToPageId(copy.pageId)
                        controller.undo()
                    }
                }.onFailure { show(uiResources.getString(R.string.toast_edit_failed)) }
                Unit
            },
        )
    }

    // A numbered source of a view: its page in this notebook, or its recording.
    fun openViewSource(ref: org.inkstead.app.ai.ViewSourceRef) {
        val pageId = ref.pageId
        if (pageId != null && controller.goToPageId(pageId)) return
        val file = ref.path.substringAfterLast('/')
        audio?.let { a -> a.recordings.firstOrNull { it.file == file }?.let { a.load(it, null, play = false) } }
    }
    var surface by remember { mutableStateOf<InkSurfaceView?>(null) }

    // M8: presence (SYN-26). The page on screen and the pen go to the others; their pens on this
    // page are drawn over it.
    val collab = repository?.let { org.inkstead.app.collab.rememberCollabService(it) }
    FollowPage({ page.summary.id }) { id -> org.inkstead.app.collab.PresenceView(collab, controller.notebookPath, id) }
    val peers = repository?.let { org.inkstead.app.collab.rememberPeers(it, collab) }.orEmpty()
    val peersHere = org.inkstead.app.collab.CollabText.peersOn(peers, controller.notebookPath)
    val penPresence = remember(collab) { collab?.let { org.inkstead.app.collab.ServicePenPresence(it) } }
    var pageTransform by remember { mutableStateOf<org.inkstead.app.ink.ViewTransform?>(null) }
    // M8: Follow and "Show authors" (SYN-26).
    val collabState = repository?.let { org.inkstead.app.collab.rememberCollabViewState(it, collab) }
        ?: remember { org.inkstead.app.collab.CollabViewState(null) }
    val follow = remember(collab) { org.inkstead.app.collab.NotebookFollow(collab) }
    var authorColors by remember { mutableStateOf(emptyMap<String, Int>()) }
    FollowPage({ page.summary.id }) { pageId ->
        LaunchedEffect(collab, collabState.showAuthors, pageId, repository?.revision) {
            authorColors = if (collab == null || !collabState.showAuthors) {
                emptyMap()
            } else {
                kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { collab.strokeAuthorColors(pageId) }
            }
        }
    }
    LaunchedEffect(collabState.followTarget) {
        val target = collabState.followTarget ?: return@LaunchedEffect follow.stopped()
        if (target.item != controller.notebookPath) return@LaunchedEffect
        val page = target.page
        if (page != null && page != controller.state.currentPage.id) controller.goToPageId(page)
        val view = surface ?: return@LaunchedEffect
        val rect = target.viewport ?: return@LaunchedEffect
        if (target.page == null || target.page == controller.state.currentPage.id) {
            follow.target(rect, view.width.toFloat(), view.height.toFloat())?.let { view.showTransform(it) }
        }
    }

    // The app's tips, for live math's one-time "Turn on live math?" in the message handler below.
    val liveMathTips = LocalAppSettings.current?.tips
    DisposableEffect(controller) {
        val listener: (EditorState) -> Unit = { next ->
            saved = next.savedVersions
            page = OpenPage.of(next)
            if (state.differsBeyondThePage(next)) state = next
        }
        controller.addStateListener(listener)
        // Live math's one-time tip (owner, 2026-11-27): look for a written sum only while it may still show.
        controller.offSumCheck = liveMathTips?.let { it.on && org.inkstead.app.ui.TipId.LiveMathOff !in it.seen } == true
        controller.onMessage = handler@{ message ->
            // Delete page asks nothing: the page goes to Deleted pages and Undo brings it back (#274).
            val deleted = controller.lastDeletedPage.takeIf { message == EditorMessage.PageDeleted }
            if (message == EditorMessage.LiveMathOffSum) {
                controller.offSumCheck = false
                // "Turn on live math? Answers appear after = as you write." with Turn on (this page); once per device.
                if (liveMathTips?.once(org.inkstead.app.ui.TipId.LiveMathOff) == true) {
                    show(
                        uiResources.getString(R.string.live_math_off_tip),
                        uiResources.getString(R.string.live_math_turn_on) to {
                            controller.setLiveMathMode(org.inkstead.app.inktools.LiveMathMode.Page)
                        },
                    )
                }
                return@handler
            }
            show(
                // Flow 2 (`e2_toast`): "Page 48 deleted".
                if (deleted != null && controller.lastDeletedPageNumber > 0) {
                    uiResources.getString(R.string.toast_page_n_deleted, controller.lastDeletedPageNumber)
                } else {
                    messages.getValue(message)
                },
                deleted?.let { id ->
                    uiResources.getString(R.string.undo) to {
                        runCatching { controller.restorePage(id) }
                            .onFailure { show(uiResources.getString(R.string.toast_edit_failed)) }
                        Unit
                    }
                } ?: if (message == EditorMessage.Undone) {
                    // `e2_undo_toast`: Undone, with Redo.
                    uiResources.getString(R.string.redo) to { controller.redo(); Unit }
                } else {
                    null
                },
            )
        }
        state = controller.state
        saved = controller.state.savedVersions
        page = OpenPage.of(controller.state)
        onDispose {
            controller.removeStateListener(listener)
            controller.onMessage = {}
        }
    }

    // Flow 11: the writing hand moves the panel and the pop-ups; tips and the first-open hint.
    val appSettings = LocalAppSettings.current
    val hand = appSettings?.writingHand
    val rtl = androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Rtl
    val panelAtEnd = org.inkstead.app.ui.HandSides.panelAtEnd(hand, rtl)
    val popover = org.inkstead.app.ui.HandSides.popover(hand)
    val tips = appSettings?.tips
    // Changes with every stroke: read it only in derived states and effects, never in this
    // function's body, or each stroke recomposes the whole editor.
    var strokeCount by remember(controller) { androidx.compose.runtime.mutableIntStateOf(controller.scene.size) }
    var hasObjects by remember(controller) { mutableStateOf(controller.scene.objectCount > 0) }
    DisposableEffect(controller, tips, appSettings) {
        val scene: () -> Unit = {
            strokeCount = controller.scene.size
            hasObjects = controller.scene.objectCount > 0
        }
        controller.addSceneListener(scene)
        // After the first eraser stroke: a two-finger tap undoes (when that gesture is on).
        controller.onErased = {
            if (appSettings?.twoFingerTap == org.inkstead.app.ui.TapAction.Undo) tips?.offer(org.inkstead.app.ui.TipId.TwoFingerUndo)
        }
        onDispose {
            controller.removeSceneListener(scene)
            controller.onErased = {}
            tips?.dismiss()
        }
    }
    LaunchedEffect(state.tool) {
        if (state.tool == EditorTool.Lasso) tips?.offer(org.inkstead.app.ui.TipId.LassoDrag)
    }
    // A tip goes once its gesture is done: the lasso selected something, or an undo happened.
    FollowPage({ page.canRedo }) { canRedo ->
        LaunchedEffect(state.selection != null, canRedo) {
            when (tips?.showing) {
                org.inkstead.app.ui.TipId.LassoDrag -> if (state.selection != null) tips.dismiss()
                org.inkstead.app.ui.TipId.TwoFingerUndo -> if (canRedo) tips.dismiss()
                org.inkstead.app.ui.TipId.WriteHint, org.inkstead.app.ui.TipId.BaseCellEdit, org.inkstead.app.ui.TipId.LiveMathOff, null -> Unit
            }
        }
    }
    val noStrokes by remember(controller) { androidx.compose.runtime.derivedStateOf { strokeCount == 0 } }
    var firstHintShown by remember(controller) { mutableStateOf(false) }
    val firstHint = appSettings != null && appSettings.firstNotebookHint && appSettings.tips.on &&
        state.pages.size == 1 && noStrokes && (firstHintShown || controller.scene.size == 0)
    LaunchedEffect(firstHint) { if (firstHint) firstHintShown = true }
    LaunchedEffect(noStrokes) { if (firstHintShown && !noStrokes) appSettings?.finishFirstNotebookHint() }
    // Flow 11: the first notebook, left with ink under its first name, says where it went.
    androidx.compose.runtime.DisposableEffect(controller) {
        onDispose {
            val turning = context.findActivity()?.isChangingConfigurations == true
            if (!turning) org.inkstead.app.ui.FirstNotebook.closed(controller.notebookPath, controller.scene.size)
        }
    }
    // Flow 2: "Write on the page. Tap the active pen again for its settings." as a tip: at most one
    // tip each time the app opens, never again once seen, and none with Show tips off.
    val hintStrokes = remember(controller) { controller.scene.size }
    val wroteSinceHint by remember(controller) { androidx.compose.runtime.derivedStateOf { strokeCount != hintStrokes } }
    LaunchedEffect(controller) {
        if (!firstHint && !reading) tips?.offer(org.inkstead.app.ui.TipId.WriteHint)
    }
    LaunchedEffect(wroteSinceHint, penBoxOpen) {
        if (tips?.showing == org.inkstead.app.ui.TipId.WriteHint && (penBoxOpen || wroteSinceHint)) tips.dismiss()
    }
    val toolCentres = remember { androidx.compose.runtime.mutableStateMapOf<EditorTool, Float>() }

    // Save when the app goes to the background (PEN-01: never lose ink).
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, controller) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE) controller.saveAll()
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }

    // "Serif" text boxes draw in Inkstead Text, "handwriting" ones in Caveat (PAG-15).
    // Loaded once, before the first page draws; the value only says it was done.
    @Suppress("UNUSED_VARIABLE")
    val typefacesLoaded = remember {
        if (CanvasPainter.serifTypeface == null) {
            CanvasPainter.serifTypeface = runCatching { androidx.core.content.res.ResourcesCompat.getFont(context, R.font.inkstead_text_regular) }.getOrNull()
            CanvasPainter.handwritingTypeface = runCatching { androidx.core.content.res.ResourcesCompat.getFont(context, R.font.caveat) }.getOrNull()
        }
        true
    }

    // Links on the page (PAG-12): web addresses open in the browser, a missing target says so,
    // and pages, notes and documents elsewhere in the library go to the app.
    DisposableEffect(cv?.canvas, captureOnly) {
        val canvas = cv?.canvas
        canvas?.onOpenLink = open@{ target ->
            if (captureOnly) return@open
            when (target.kind) {
                "web" -> target.url?.let { url ->
                    runCatching {
                        context.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(url)))
                    }.onFailure { show(uiResources.getString(R.string.toast_cannot_open)) }
                }
                "missing" -> show(uiResources.getString(R.string.cv_link_missing))
                else -> onOpenLink(target)
            }
        }
        onDispose { canvas?.onOpenLink = {} }
    }

    LaunchedEffect(canvasNotice) {
        val st = cv?.state ?: return@LaunchedEffect
        val n = st.notice ?: return@LaunchedEffect
        // Cut and Duplicate can be undone from the toast (flow 2, `e2_lasso_cut`).
        val undoable = n == org.inkstead.app.canvas.CanvasNotice.Cut || n == org.inkstead.app.canvas.CanvasNotice.Duplicated
        show(
            noticeText(context, n, st.noticeCount, st.noticeStrokes),
            if (undoable) uiResources.getString(R.string.undo) to { controller.undo(); Unit } else null,
        )
        // The circle to lasso tip counts per device (PEN-35 T15).
        if (n == org.inkstead.app.canvas.CanvasNotice.CircleSelectTip) org.inkstead.app.canvas.CanvasPrefsStore(context).save(st.prefs)
        cv.canvas.noticeShown()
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
            toastAction = null
        }
    }
    // Replay strokes runs once a frame while playing, and ends with another page.
    LaunchedEffect(strokeReplay?.playing, strokeReplay?.timeline) {
        var last = 0L
        while (strokeReplay?.playing == true) {
            androidx.compose.runtime.withFrameNanos { now ->
                val r = strokeReplay
                if (r != null && last != 0L) {
                    val t = (r.time + (now - last) / 1e9 * r.speed).coerceAtMost(r.timeline.total)
                    strokeReplay = r.copy(time = t, playing = t < r.timeline.total)
                }
                last = now
            }
        }
    }
    FollowPage({ page.summary.id }) { id -> LaunchedEffect(id) { strokeReplay = null } }
    // The canvas hides the ink not reached yet; it redraws only when another stroke appears.
    val replayAccent = ink.accent.toArgb()
    val replayShown = strokeReplay?.let { r -> r.timeline.items.count { it.start <= r.time } }
    LaunchedEffect(replayShown, surface) {
        surface?.replay = strokeReplay?.frame(replayAccent)
    }
    // The editor holds the keyboard focus (also after a sheet closes), so Enter never presses Back.
    val keyNav = remember { KeyNavigation() }
    LaunchedEffect(paper) {
        keyNav.navigated = false
        if (paper == null) runCatching { focus.requestFocus() }
    }
    // Back to the library: the first notebook, left with ink, says where it went (flow 11).
    val exit = rememberCanvasExit {
        org.inkstead.app.ui.FirstNotebook.closed(controller.notebookPath, controller.scene.size)
        onBack()
    }
    FollowPage({ page.summary }) { open ->
        LaunchedEffect(cards, open.id, open.modifiedMs) {
            cards?.refreshMarks()
        }
    }
    // The card marks change with the page: watched here, not read in this function.
    LaunchedEffect(cards) { androidx.compose.runtime.snapshotFlow { cards?.pageMarks }.collect { surface?.refresh() } }
    LaunchedEffect(state.selection) {
        val c = cards ?: return@LaunchedEffect
        if (state.selection != null) c.lassoMade()
    }
    // Flow 6: "Make cards" on the Study overview opens the notebook with the lasso picking cards.
    val lassoOn = stringResource(R.string.study_lasso_on)
    fun pickCards(on: Boolean) {
        val c = cards ?: return
        c.picking = on
        if (on) {
            controller.selectTool(EditorTool.Lasso)
            show(lassoOn)
        }
    }
    LaunchedEffect(cards) {
        if (cards != null && org.inkstead.app.study.CardPicking.take(controller.notebookPath)) pickCards(true)
    }

    // Back first closes what is open over the page; with nothing open it leaves the notebook,
    // and a swipe shows the predictive back preview on the way (P7; M3 Gestures, Predictive back).
    val backCloses = audio?.menu != null ||
        (audio != null && (audio.optionsOpen || audio.listOpen || audio.recCardOpen)) ||
        canvasEditing || cv?.dialog == CanvasDialog.InkBlockScratch || reading || focused ||
        cv?.shapePanel == true || penBoxOpen || state.selection != null || findOpen || infoOpen || panelOpen
    BackHandler(enabled = backCloses) {
        when {
            audio?.menu != null -> audio.menu = null
            audio != null && (audio.optionsOpen || audio.listOpen || audio.recCardOpen) -> {
                audio.optionsOpen = false
                audio.listOpen = false
                audio.recCardOpen = false
            }
            cv?.state?.editing != null -> cv.canvas.stopEditing()
            cv?.dialog == CanvasDialog.InkBlockScratch -> cv.dialog = CanvasDialog.None
            reading -> cv?.canvas?.setReadMode(false)
            focused -> org.inkstead.app.study.FocusMode.request(false)
            cv?.shapePanel == true -> cv.shapePanel = false
            penBoxOpen -> penBoxOpen = false
            state.selection != null -> controller.clearSelection()
            findOpen -> { findOpen = false; find.close(); surface?.refresh() }
            infoOpen -> infoOpen = false
            panelOpen -> panelOpen = false
        }
    }
    val backPreview = LocalBackPreview.current
    androidx.activity.compose.PredictiveBackHandler(enabled = !backCloses) { events ->
        exit.startPreview()
        backPreview?.exit = exit
        try {
            events.collect { event ->
                exit.progress = event.progress
                exit.fromLeft = event.swipeEdge == androidx.activity.BackEventCompat.EDGE_LEFT
            }
            // The shrunken page stays while the notebook closes; the app lets go of it then.
            exit.close()
        } catch (e: kotlin.coroutines.cancellation.CancellationException) {
            exit.cancelPreview()
            if (backPreview?.exit === exit) backPreview.exit = null
            throw e
        }
    }

    // The overview's Move to: the pages go, and the toast offers Undo.
    fun moveTo(ids: List<String>, to: String, title: String) {
        runCatching { controller.movePages(ids, to) }
            .onSuccess { copies ->
                show(
                    uiResources.getString(R.string.ov_moved_to, title),
                    uiResources.getString(R.string.undo) to {
                        runCatching { controller.undoMovePages(ids, to, copies) }.onFailure { show(uiResources.getString(R.string.toast_edit_failed)) }
                        Unit
                    },
                )
            }
            .onFailure { show(uiResources.getString(R.string.toast_edit_failed)) }
    }

    // Rotate left and Rotate right (PAG-28): the pages turn, and the snackbar's Undo turns them back.
    fun rotatePages(ids: List<String>, quarters: Int) {
        runCatching { controller.rotatePages(ids, quarters) }
            .onSuccess { turned ->
                if (turned.isEmpty()) return@onSuccess
                val text = if (turned.size == 1) {
                    uiResources.getString(R.string.m12_page_turned, controller.state.pages.indexOfFirst { it.id == turned[0] } + 1)
                } else {
                    uiResources.getString(R.string.m12_pages_turned, turned.size)
                }
                show(
                    text,
                    uiResources.getString(R.string.undo) to {
                        runCatching { controller.rotatePages(turned, -quarters) }.onFailure { show(uiResources.getString(R.string.toast_edit_failed)) }
                        Unit
                    },
                )
            }
            .onFailure { show(uiResources.getString(R.string.toast_edit_failed)) }
    }

    fun guarded(action: () -> Unit) {
        try {
            action()
        } catch (e: Exception) {
            show(uiResources.getString(R.string.toast_edit_failed))
        }
    }

    // The page the page flow is on and when it was last shown (PAG-09).
    var flowPageShown by remember { mutableStateOf<Pair<String, Long>?>(null) }
    // Draw with finger in the bar (#195): the same setting as Settings › Pen and handwriting; in
    // Automatic it goes off when the first pen is seen.
    var fingerDraws by remember { mutableStateOf(false) }
    val penSettings = remember(context) {
        PenPrefs(context) {
            // Flow 2 (`e2_pen_seen`): the first pen turns finger drawing off, with a way back.
            fingerDraws = false
            show(
                uiResources.getString(if (compactWindow(context)) R.string.toast_pen_found_phone else R.string.toast_pen_found_tablet),
                uiResources.getString(R.string.toast_turn_back_on) to {
                    val on = org.inkstead.app.ui.FingerDrawing.Always
                    appSettings?.updateFingerDrawing(on)
                        ?: org.inkstead.app.ui.AppSettings.prefs(context).edit().putString(org.inkstead.app.ui.AppSettings.KEY_FINGER, on.stored).apply()
                    fingerDraws = true
                },
            )
        }
    }
    LaunchedEffect(appSettings?.fingerDrawing) { fingerDraws = penSettings.fingerWrites }
    val toggleFingerDrawing = {
        val next = if (fingerDraws) org.inkstead.app.ui.FingerDrawing.Never else org.inkstead.app.ui.FingerDrawing.Always
        appSettings?.updateFingerDrawing(next)
            ?: org.inkstead.app.ui.AppSettings.prefs(context).edit().putString(org.inkstead.app.ui.AppSettings.KEY_FINGER, next.stored).apply()
        fingerDraws = !fingerDraws
        // Flow 2 (`e2_finger`): turning finger drawing on says how to scroll now, with Turn off.
        if (fingerDraws) {
            show(
                uiResources.getString(if (compactWindow(context)) R.string.toast_finger_on_phone else R.string.toast_finger_on_tablet),
                uiResources.getString(R.string.toast_turn_off) to {
                    val off = org.inkstead.app.ui.FingerDrawing.Never
                    appSettings?.updateFingerDrawing(off)
                        ?: org.inkstead.app.ui.AppSettings.prefs(context).edit().putString(org.inkstead.app.ui.AppSettings.KEY_FINGER, off.stored).apply()
                    fingerDraws = false
                },
            )
        }
    }
    // The open page's paper color: this scope reads it only when it changes, not with each page.
    val paperColor by remember(controller) {
        androidx.compose.runtime.derivedStateOf { state.papers[page.summary.id]?.color.orEmpty() }
    }
    val canvasColors = CanvasColors(
        desk = ink.surfaceSunken.toArgb(),
        // Connectors use their stored colors, including black. Keep the chosen paper under dark controls.
        page = ink.page.toArgb(),
        pageEdge = ink.outline.toArgb(),
        templateLine = (if (lumenBoard && paperColor.isEmpty()) ink.outlineStrong else ink.templateLine).toArgb(),
        lasso = ink.lasso.toArgb(),
        accent = ink.accent.toArgb(),
        handleFill = ink.surfaceRaised.toArgb(),
        rtl = state.direction == "rtl",
    ).onPaper(paperColor, org.inkstead.app.design.LocalEink.current)

    val pageActions = PageActions(
        onOpen = { i -> guarded { controller.goToPage(i) } },
        onDuplicate = { i -> guarded { controller.duplicatePage(i) } },
        onDelete = { i -> guarded { controller.deletePage(i) } },
        onRestore = { id -> guarded { controller.restorePage(id) } },
        onOverview = { showsOverview = true },
        onMove = { from, to -> guarded { controller.movePage(from, to) } },
        onToggleBookmark = { i -> guarded { controller.toggleBookmark(i) } },
        onChangePaper = { i -> paper = PaperRequest(forNewPage = false, pageIndex = i) },
        onAddPage = { paper = PaperRequest(forNewPage = true, pageIndex = controller.state.currentIndex) },
        loadSvg = { id -> controller.pageSvg(id) },
        assetFile = { src ->
            runCatching { org.inkstead.app.canvas.CanvasBridge.support.notebook(controller.notebookHandle)?.assetPath(src) }
                .getOrNull()?.let { java.io.File(it) }
        },
        // The page menu's canvas rows (flow 2 `e2-page-menu`, flow 12 `f12-toggle`). They act on the
        // open page, so a held page opens first.
        extra = cv?.let { screen ->
            { i, close ->
                val canvas = screen.canvas
                val open = { if (i != controller.state.currentIndex) guarded { controller.goToPage(i) } }
                val locked = state.pages.getOrNull(i)?.locked == true
                DropdownMenuItem(
                    text = { Text(stringResource(if (locked) R.string.cv_unlock_page else R.string.cv_lock_page)) },
                    onClick = { close(); open(); canvas.setPageLocked(!locked) },
                    modifier = Modifier.testTag("pageMenuLock"),
                )
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.cv_read_mode)) },
                    onClick = { close(); open(); canvas.setReadMode(true) },
                    modifier = Modifier.testTag("pageMenuRead"),
                )
                // "Open in read mode" is in Notebook settings (Ali 2026-11-26, A2).
                // `f12_toggle`: Insert math… and Graph… before Live math.
                if (org.inkstead.app.math.SearchMathBridge.math != null) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.math_insert_math_menu)) },
                        onClick = { close(); open(); screen.math = org.inkstead.app.math.MathRequest.Typed },
                        modifier = Modifier.testTag("pageMenuInsertMath"),
                    )
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.math_graph_menu)) },
                        onClick = { close(); open(); org.inkstead.app.math.MathActions.insertGraph(screen, emptyList()) },
                        modifier = Modifier.testTag("pageMenuGraph"),
                    )
                }
                // M10: Off, This page, Notebook (flow 12, switch A2).
                if (controller.inkTools.isNative) {
                    androidx.compose.material3.HorizontalDivider()
                    LiveMathMenuItem(controller, close)
                    // A1: decimals, angles and the answer color in one sheet.
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.math_settings_menu)) },
                        onClick = { close(); mathSettingsOpen = true },
                        modifier = Modifier.testTag("pageMenuMathSettings"),
                    )
                }
            }
        },
    )

    BoxWithConstraints(
        modifier
            .fillMaxSize()
            .background(ink.surface)
            .then(if (lumenBoard) boardBarDots(ink.outlineStrong) else Modifier)
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .focusRequester(focus)
            .focusable()
            .trackKeyNavigation(keyNav)
            .onPreviewKeyEvent { e ->
                if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                // Typing on the page starts a text box (PAG-14).
                if (!e.isCtrlPressed && cv != null && cv.state.editing == null && cv.state.prefs.typingStartsTextBox && !reading && !findOpen) {
                    val ch = e.utf16CodePoint
                    if (ch > 32 && !Character.isISOControl(ch)) {
                        val (x, y) = cv.viewCentre()
                        guarded { cv.canvas.addTextBox(x - 120f, y, String(Character.toChars(ch))) }
                        return@onPreviewKeyEvent true
                    }
                }
                // The find field types its own keys (also Ctrl+V and the rest).
                if (findOpen) return@onPreviewKeyEvent false
                if (!e.isCtrlPressed) return@onPreviewKeyEvent false
                when {
                    cv != null && e.key == Key.C && state.selection != null -> { cv.canvas.copy()?.let { copyToClipboard(context, it.first) }; true }
                    cv != null && e.key == Key.X && state.selection != null -> { cv.canvas.cut()?.let { copyToClipboard(context, it.first) }; true }
                    cv != null && e.key == Key.V -> {
                        val text = clipboardText(context)
                        val (x, y) = cv.viewCentre()
                        if (text != null && !cv.canvas.paste(text, x, y) && cv.state.prefs.typingStartsTextBox) guarded { cv.canvas.addTextBox(x - 120f, y, text) }
                        true
                    }
                    // Ctrl+Shift+F turns focus mode on and off.
                    e.key == Key.F && e.isShiftPressed -> { org.inkstead.app.study.FocusMode.toggle(); true }
                    e.key == Key.Z && e.isShiftPressed -> { guarded { controller.redo() }; true }
                    e.key == Key.Z -> { guarded { controller.undo() }; true }
                    e.key == Key.Y -> { guarded { controller.redo() }; true }
                    else -> false
                }
            }
            .testTag("notebookEditor"),
    ) {
        androidx.compose.runtime.SideEffect { EditorCompositions.body++ }
        val widthClass = WidthClass.of(maxWidth)
        val stackBoardControls = maxWidth < 860.dp
        val compact = widthClass.isCompact
        // A fold across the editor (a half-open foldable): the tool tray takes its phone form and moves into one
        // half, so no tool sits on the hinge (InkFold.kt).
        val fold = rememberFoldWatch()
        val recordingNotebook = org.inkstead.app.audio.AudioRecorder.live.collectAsState().value?.notebookId
        Column(Modifier.fillMaxSize().then(fold.modifier)) {
            if (!bare) FollowPage({ page }) { open ->
            TitleBar(
                boardContext = if (lumenBoard && cv != null) {
                    { FollowPage({ cv.transform }) { org.inkstead.app.lumen.whiteboard.BoardContext(it.scale) } }
                } else null,
                boardMinimap = if (lumenBoard && cv != null) {
                    cv.state.prefs.showMinimap to {
                        val next = cv.state.prefs.copy(showMinimap = !cv.state.prefs.showMinimap)
                        org.inkstead.app.canvas.CanvasPrefsStore(context).save(next)
                        cv.canvas.setPrefs(next)
                    }
                } else null,
                state = state.on(open),
                readOnly = reading,
                // Across a fold the bar takes its phone form; Draw with finger moves to the floating tray.
                compact = compact || fold.split,
                panelOpen = panelOpen,
                onBack = exit::close,
                onTogglePanel = { panelOpen = !panelOpen },
                onOverview = { showsOverview = true },
                fingerDrawing = fingerDraws to toggleFingerDrawing,
                onUndo = { guarded { controller.undo() } },
                onRedo = { guarded { controller.redo() } },
                onToggleBookmark = { guarded { controller.toggleBookmark() } },
                onAddPage = { paper = PaperRequest(forNewPage = true, pageIndex = controller.state.currentIndex) },
                onScan = org.inkstead.app.scan.LocalScan.current?.let { scan ->
                    {
                        controller.saveAll()
                        scan.start(
                            org.inkstead.app.scan.ScanOrigin.Notebook(controller.notebookId, controller.notebookPath, state.notebookTitle, state.pages.size),
                            controller,
                        )
                    }
                },
                onChangePaper = { paper = PaperRequest(forNewPage = false, pageIndex = controller.state.currentIndex) },
                onDuplicatePage = { guarded { controller.duplicatePage(controller.state.currentIndex) } },
                onDeletePage = { guarded { controller.deletePage(controller.state.currentIndex) } },
                canRecognizePage = { controller.canRecognizePage },
                onRecognizePage = { controller.recognizePage() },
                keyNav = keyNav,
                infoOpen = infoOpen,
                onInfo = { infoOpen = !infoOpen },
                onShare = cv?.let { screen ->
                    {
                        controller.saveAll()
                        if (!shareNotebookPdf(context, screen.canvas, screen.state.layers)) show(uiResources.getString(R.string.toast_edit_failed))
                    }
                },
                onFind = if (org.inkstead.app.math.SearchMathBridge.search != null && repository != null) {
                    {
                        findOpen = !findOpen
                        if (!findOpen) { find.close(); surface?.refresh() }
                    }
                } else {
                    null
                },
                onExport = cv?.let { screen -> { if (lumenBoard) boardExport = true else screen.dialog = CanvasDialog.Export } },
                onExportThisPage = cv?.let { screen -> { if (lumenBoard) boardExport = true else screen.dialog = CanvasDialog.ExportThisPage } },
                onCopyLink = {
                    val link = org.inkstead.app.core.ItemLink.forNotebook(controller.notebookId, controller.notebookPath)
                    if (org.inkstead.app.core.ItemLink.copy(context, link)) {
                        show(uiResources.getString(R.string.share_link_copied))
                    }
                },
                onNotebookSettings = { notebookSettings = true },
                lumen = lumen,
                folder = if (lumen) org.inkstead.app.library.LibraryPaths.parentOf(notebookPath ?: controller.notebookPath).substringAfterLast('/') else "",
                onInspector = { inspectorOpen = !inspectorOpen },
                canvasActions = if (cv != null && pickers != null) {
                    { CanvasTitleActions(cv, compact, pickers) }
                } else {
                    null
                },
                cardsButton = cards?.let { c ->
                    {
                        org.inkstead.app.study.LassoPicksButton(c.picking) { pickCards(!c.picking) }
                        // Flow 6, Main: the Tape pill, where the tray has the tape.
                        if (cv != null && EditorTool.Tape in trayToolsFor(LocalAppSettings.current?.display?.toolbar, hasCanvas = true, compact = compact)) {
                            val out = state.tool == EditorTool.Tape
                            org.inkstead.app.study.TapePill(out) {
                                if (out) {
                                    controller.selectTool(beforeTape)
                                } else {
                                    beforeTape = state.tool
                                    controller.selectTool(EditorTool.Tape)
                                }
                            }
                        }
                    }
                },
                onReadMode = cv?.let { screen -> { screen.canvas.setReadMode(true) } },
                onOpenSideBySide = LocalOpenBeside.current?.takeUnless { captureOnly }?.let { open -> { open(controller.notebookPath) } },
                onReplay = {
                    val strokes = controller.scene.strokes()
                    if (strokes.isEmpty()) show(uiResources.getString(R.string.replay_nothing))
                    else {
                        penBoxOpen = false
                        strokeReplay = StrokeReplayState(StrokeReplayTimeline(strokes))
                    }
                },
                // A planner's calendar (CanvasMoreItems keeps only what belongs to the page).
                pageItems = cv?.let { screen -> { close ->
                    if (lumenBoard && (compact || fold.split || reading)) {
                        MoreItem(R.drawable.ic_cv_fit, stringResource(R.string.cv_fit_content), "whiteboard.fit", close) { screen.view?.fitContent() }
                        MoreItem(R.drawable.ic_grid, stringResource(R.string.canvas_frames), "whiteboard.frames", close) { boardFrames = true }
                    }
                    CanvasMoreItems(screen, close)
                } },
                workItems = { close ->
                    if (lumen && !reading && (compact || fold.split) && cv != null && pickers != null) {
                        MoreItem(R.drawable.ic_more, stringResource(R.string.more_tools), "moreAllTools", close) { moreToolsOpen = true }
                    }
                    if (aiTurnOn.showsMenuRow) {
                        // `f14_notebook_menu_turn_on_ai_features_phone`: the note line over the row on phones.
                        if (compact) {
                            Text(
                                stringResource(R.string.ai_turn_on_card, org.inkstead.app.ai.thisDevice()),
                                style = MaterialTheme.typography.bodySmall,
                                color = LocalInkColors.current.onSurfaceMuted,
                                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2).widthIn(max = 320.dp),
                            )
                        }
                        MoreItem(R.drawable.ic_ai, stringResource(R.string.ai_turn_on_features), "moreTurnOnAi", close) {
                            aiTurnOn.turnOn()
                            org.inkstead.app.ui.SettingsRequests.open()
                        }
                    }
                    // Recordings and transcript (`e2-more`): the transcript left the title bar (#252).
                    audio?.takeIf { it.speech != null && it.recordings.isNotEmpty() }?.let { a ->
                        // `f5_ed_more`: Recordings and transcript opens the recordings in this notebook.
                        MoreItem(R.drawable.ic_transcript, stringResource(R.string.more_recordings_transcript), "moreTranscript", close) {
                            a.panelOpen = true
                            a.optionsOpen = false
                            a.listOpen = true
                        }
                    }
                    if (audio != null) {
                        MoreItem(R.drawable.ic_import, stringResource(R.string.audio_import), "importAudio", close) { audio.onImport() }
                    }
                    // AUD-26: the notebook read aloud (not an AI feature; "As a conversation" is).
                    if (aiSheets.service != null) {
                        MoreItem(R.drawable.ic_play, stringResource(R.string.listen_title), "moreListen", close) {
                            guarded { controller.saveAll() }
                            // #873: beside the page, not a sheet.
                            listenModel()?.let { openSide(org.inkstead.app.study.NoteSide.Listen(it)) }
                        }
                    }
                    // #873 (f6-m12 "Cards from this note"): while AI and its card switch are on.
                    if (aiSheets.makesCards) {
                        MoreItem(R.drawable.ic_lasso, stringResource(R.string.cfn_from_this_note), "moreCardsFromNote", close) { makeCardsFromThisNote() }
                    }
                    org.inkstead.app.ai.AiMenuItems(aiSheets, controller.notebookPath, R.string.ai_ask_notebook, close)
                    cards?.let { c ->
                        // On a phone the study pills of the bar live here (flow 6).
                        if (compact) {
                            MoreItem(R.drawable.ic_lasso, stringResource(R.string.study_lasso_picks), "lassoPicksCards", close, switch = c.picking) { pickCards(!c.picking) }
                            org.inkstead.app.study.PageCardItems(c, cardScope, close, ::show) { req ->
                                tapeSession = req.copy(title = req.title.ifEmpty { state.notebookTitle })
                            }
                        }
                    }
                },
                notebookItems = { close ->
                    if (controller.versionHistory != null) {
                        MoreItem(R.drawable.ic_history, stringResource(R.string.history_menu), "versionHistory", close) {
                            controller.saveAll()
                            showsHistory = true
                        }
                    }
                    // M9: "Lock now" in a locked notebook (PAG-25); it closes and asks again next time.
                    val encryption = org.inkstead.app.encryption.LocalEncryption.current
                    if (encryption != null && controller.notebookPath in encryption.model.status.lockedNotebooks) {
                        MoreItem(R.drawable.ic_lock_shield, stringResource(R.string.enc_lock_now), "lockNow", close) {
                            controller.saveAll()
                            encryption.launch { lockNotebooksNow() }
                            org.inkstead.app.a11y.Announcer.say(view, view.context.getString(R.string.a11y_notebook_locked))
                        }
                    }
                },
                recordCapsule = audio?.let { a -> { org.inkstead.app.audio.AudioCapsuleItem(a, compact = compact) } },
                micButton = audio?.let { a -> { org.inkstead.app.audio.AudioMicItem(a) } },
                insertGroup = if (cv != null || audio != null) {
                    {
                        InsertGroup(
                            screen = cv,
                            pickers = pickers,
                            tool = state.tool,
                            // R5 (Ali 2026-11-27): the microphone steps aside while this notebook records;
                            // the capsule then does its job.
                            mic = audio?.takeIf { recordingNotebook != controller.notebookId }?.let { a ->
                                {
                                    InsertButton(R.drawable.ic_mic, R.string.audio_record, tag = "record") { a.onMic() }
                                }
                            },
                        )
                    }
                } else {
                    null
                },
                onRecord = audio?.let { a -> { a.onMic() } },
                recordingHere = audio != null && recordingNotebook == controller.notebookId,
                // Flow 14: "Views" in the title bar while note views are on (labelled on a tablet).
                viewsButton = if (noteViews != null && aiSheets.showsNoteViews) {
                    {
                        org.inkstead.app.ai.ViewsBarButton(viewsOpen, compact) {
                            viewsOpen = !viewsOpen
                            if (viewsOpen) noteSide = null
                        }
                    }
                } else {
                    null
                },
                // Flow 5: "Audio" opens the recordings in this notebook, while it has any (Ali, flow 2).
                audioButton = audio?.takeIf { it.recordings.isNotEmpty() }?.let { a ->
                    {
                        BarButton(R.drawable.ic_waveform, R.string.audio_panel_title, pressed = a.listOpen, tag = "audioButton") {
                            a.panelOpen = true
                            a.optionsOpen = false
                            a.listOpen = !a.listOpen
                        }
                    }
                },
                // Flow 5: the transcript opens from the title bar, beside the microphone.
                transcriptButton = audio?.takeIf { it.speech != null && it.recordings.isNotEmpty() }?.let { a ->
                    {
                        BarButton(R.drawable.ic_transcript, R.string.transcript_title, pressed = a.transcriptOpen, tag = "transcriptButton") {
                            a.transcriptOpen = !a.transcriptOpen
                            if (a.transcriptOpen) a.panelOpen = true
                        }
                    }
                },
                findOpen = findOpen,
            )
            }
            if (!bare) HorizontalDivider(color = ink.outline)
            // Flow 5 (Main, Search A3): the find bar under the title bar.
            if (findOpen && !bare) {
                NotebookFindEffect(find, controller) { surface?.refresh() }
                NotebookFindBar(
                    find = find,
                    controller = controller,
                    hasAudio = audio?.recordings?.isNotEmpty() == true,
                    compact = compact,
                    onDone = { findOpen = false; find.close(); surface?.refresh() },
                    refresh = { surface?.refresh() },
                )
                HorizontalDivider(color = ink.outline)
            }
            // m3 sizes (side-panel width rule): at 600–839 dp the panels at the end lie over the page instead of beside it,
            // one at a time (the last one opened); from 840 dp they sit beside it. The player then goes in the
            // transcript panel's foot (flow 5 R3).
            val overlayPanels = !compact && widthClass != WidthClass.Expanded
            val speech = audio?.speech
            val transcriptRec = audio?.let { a -> a.ownPlayer(audioPlayer)?.recording ?: a.selected }
            val transcriptShown = !compact && !reading && audio != null && audio.transcriptOpen && speech != null && transcriptRec != null
            val cardsPanelOpen = cards?.draft?.let { !it.quick } == true
            LaunchedEffect(transcriptShown) { if (transcriptShown) overlayTop = "transcript" }
            LaunchedEffect(viewsOpen) { if (viewsOpen) overlayTop = "views" }
            LaunchedEffect(cardsPanelOpen) { if (cardsPanelOpen) overlayTop = "cards" }
            LaunchedEffect(infoOpen) { if (infoOpen) overlayTop = "info" }
            val openPanels = buildList {
                if (transcriptShown) add("transcript")
                if (!compact && !reading && viewsOpen && noteViews != null) add("views")
                if (!compact && cardsPanelOpen) add("cards")
                if (infoOpen && !bare) add("info")
            }
            val overlayShown = if (overlayTop in openPanels) overlayTop else openPanels.firstOrNull()
            fun shows(key: String) = !overlayPanels || overlayShown == key
            val playerInPanel = overlayPanels && overlayShown == "transcript"
            // The panels at the end of the page: transcript, note views, new flashcard, notebook info.
            val endPanels = @Composable {
                // Flow 5: the transcript beside the page on a tablet; a phone shows it as a sheet.
                if (transcriptShown && shows("transcript") && audio != null && speech != null && transcriptRec != null) {
                    Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                    org.inkstead.app.speech.TranscriptPanel(
                        controller = controller,
                        lib = speech,
                        recording = transcriptRec,
                        selection = state.selection,
                        onPlayFrom = { ms -> audio.panelOpen = true; audio.load(transcriptRec, ms, play = true) },
                        onDismiss = { audio.transcriptOpen = false },
                        show = { show(it) },
                        modifier = Modifier.width(420.dp),
                        recordings = audio.recordings,
                        onPick = { r -> audio.load(r, null, play = false) },
                        foot = if (playerInPanel) ({ org.inkstead.app.audio.AudioPlayerFoot(audio) }) else null,
                    )
                }
                // #873: the note's side panel beside the page (Listen, Cards from this note).
                noteSide?.takeIf { !compact && !reading }?.let { side ->
                    Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                    org.inkstead.app.study.NoteSidePanel(side, beside = true, onClose = { noteSide = null }, modifier = Modifier.width(380.dp).fillMaxHeight())
                }
                if (!compact && !reading && viewsOpen && noteViews != null && shows("views")) {
                    Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                    org.inkstead.app.ai.NoteViewsPanel(
                        noteViews,
                        sheet = false,
                        onClose = { viewsOpen = false },
                        modifier = Modifier.width(380.dp).fillMaxHeight(),
                        pageInView = { controller.state.currentPage.id },
                        onCopied = ::viewCopied,
                        onOpenSource = ::openViewSource,
                        show = { t, a -> show(t, a) },
                        onMakeCards = if (aiSheets.makesCards) { v -> makeCardsFromThisNote(v) } else null,
                        onListen = { md, name -> listen = listenModel(md, name) },
                    )
                }
                // M7: the "New flashcard" panel beside the page (on a phone, over its lower half).
                cards?.draft?.takeIf { !it.quick }?.let {
                    if (!compact && shows("cards")) {
                        Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                        org.inkstead.app.study.FlashcardPanel(cards, cardScope, ::show, Modifier.width(380.dp).fillMaxHeight())
                    }
                }
                // Flow 2: Notebook info and Find in notebook, 340 wide beside the page (a phone: the whole width).
                if (infoOpen && !bare && shows("info")) {
                    val sideModifier = if (compact) Modifier.fillMaxWidth() else Modifier.width(340.dp)
                    if (!compact) Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                    // Info shows the open page's paper: it follows the page apart from [state].
                    FollowPage({ page }) { open ->
                        NotebookInfo(controller, state.on(open), audio?.recordings?.size, cards != null, onClose = { infoOpen = false }, modifier = sideModifier)
                    }
                }
            }
            Box(Modifier.weight(1f)) {
            Row(Modifier.fillMaxSize()) {
                // Flow 11 (UI-06): the panel opens on the side away from the writing hand.
                val panelEdge = if (panelAtEnd) InkEdge.End else InkEdge.Start
                val sidePanel: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit = {
                    AnimatedVisibility(panelOpen && !bare && !reading, enter = inkSlideIn(panelEdge, Motion.panel), exit = inkSlideOut(panelEdge, Motion.panel)) {
                        val panelModifier = if (compact) Modifier.fillMaxWidth() else Modifier.width(300.dp)
                        FollowPage({ page }) { open ->
                        PagesPanel(
                            // The thumbnails reload with each save.
                            state = state.on(open).copy(savedVersions = saved),
                            actions = pageActions,
                            modifier = panelModifier,
                            outline = cv?.let { screen ->
                                PanelExtra(R.string.cv_tab_outline, onShow = { screen.canvas.refreshOutline(); controller.refreshHeadings() }) {
                                    org.inkstead.app.canvas.OutlinePanel(
                                        screen.canvas, screen.state,
                                        onAddHere = {
                                            val (_, y) = screen.viewCentre()
                                            guarded { screen.canvas.addOutline(uiResources.getString(R.string.cv_outline_new_heading, controller.state.currentIndex + 1), y) }
                                        },
                                        found = state.headings,
                                        currentPageId = open.summary.id,
                                        onFound = { h -> guarded { screen.canvas.openOutline(PageGroups.asOutline(h)) } },
                                    )
                                }
                            },
                            layers = cv?.let { screen ->
                                PanelExtra(R.string.cv_tab_layers, onShow = { screen.canvas.refreshLayers() }) {
                                    org.inkstead.app.canvas.LayersPanel(screen.canvas, screen.state)
                                }
                            },
                            headings = PageGroups.withHandwriting(cv?.state?.outline.orEmpty(), state.headings),
                        )
                        }
                        LaunchedEffect(Unit) {
                            cv?.canvas?.refreshOutline()
                            controller.refreshHeadings()
                        }
                        if (!compact) Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                    }
                    // The page strip stands in for the closed panel on a tablet (flow 2, Writing A3).
                    AnimatedVisibility(!lumen && !panelOpen && !bare && !compact && !reading, enter = inkFadeIn(Motion.panel), exit = inkFadeOut(Motion.panel)) {
                        Row {
                            if (panelAtEnd) Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                            FollowPage({ page }) { open ->
                                PageStrip(state = state.on(open).copy(savedVersions = saved), actions = pageActions, hitCounts = if (findOpen) find.perPage else emptyMap())
                            }
                            if (!panelAtEnd) Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                        }
                    }
                }
                if (!panelAtEnd) sidePanel()
                // On a phone the panel and the info sheet cover the page; read and focus mode hide them, so the page shows.
                if (!(compact && !bare && !reading && (panelOpen || infoOpen))) {
                    // M9: text, lasso selections and images dragged from the other side of the workspace.
                    Box(Modifier.weight(1f).fillMaxHeight().notebookDropTarget(cv) { show(uiResources.getString(R.string.ws_drop_failed)) }) {
                        val einkMode = org.inkstead.app.ui.LocalAppSettings.current?.display?.eink == true
                        CoverableAndroidView(
                            factory = { ctx ->
                                // In the system's overscroll stretch at the notebook's ends (M3 Gestures, Scroll and pan).
                                StretchFrame(ctx, InkSurfaceView(ctx, penSettings, fullBleed = lumen && (!isBoard || lumenBoard))).also { frame -> frame.ink.apply {
                                    bind(controller)
                                    // The pages around the open one, below it or beside it (PAG-09).
                                    flowPictureSource = FlowPictures({ id -> controller.pageSvg(id) }) { refreshFlowPictures() }
                                    onFlowPage = { id ->
                                        // Not on every scroll event: when the page changes, or twice a second.
                                        val now = android.os.SystemClock.uptimeMillis()
                                        val shown = flowPageShown
                                        if (shown == null || shown.first != id || now - shown.second > 500) flowPageShown = id to now
                                    }
                                    pageFlowEnabled = true
                                    onlyOnPage = true
                                    exit.view = this
                                    surface = this
                                    // With the player open, a finger on stamped ink plays it (AUD-02); the pen keeps writing.
                                    if (audio != null) {
                                        onTap = { x, y -> audio.tap(x, y) }
                                        onFingerLongPress = { x, y -> audio.longPress(x, y) }
                                    }
                                    cv?.let { screen ->
                                        bindCanvas(screen.canvas)
                                        screen.view = this
                                        onTap = { x, y -> audio?.tap(x, y) == true || canvasTap(screen, x, y, pen = false) }
                                        onPenTap = { x, y -> canvasTap(screen, x, y, pen = true) }
                                        // A long press on an empty spot: paste, text box, image or table there (#194).
                                        onLongPressMenu = { x, y -> if (!screen.state.readMode) screen.longPressAt = x to y }
                                        // A long press on an object: that object's menu at the spot (flow 2, decision 9).
                                        onObjectMenu = { x, y -> if (!screen.state.readMode) screen.objectMenuAt = x to y }
                                        // What a finger tap would act on, for the touch model (#193).
                                        hasTapTarget = { x, y -> canvasTapTarget(screen, x, y) }
                                        onTransformChanged = { t -> screen.transform = t; screen.viewW = width.toFloat(); screen.viewH = height.toFloat() }
                                        extraGuides = {
                                            (screen.state.zoomWindow?.let { zoomFrameGuide(it, canvasColors.accent) } ?: org.inkstead.app.canvas.Overlay.Empty) +
                                                // The words a search hit found on this page (AUD-14).
                                                org.inkstead.app.search.searchMarksOverlay(controller.state.currentPage.id) +
                                                // Strokes that became flashcards (LRN-06).
                                                org.inkstead.app.study.CardPageMarks.overlay(controller.state.currentPage.id)
                                        }
                                        onSideButtonClick = {
                                            // A click of the side button (PEN-06): the lasso, or back to the previous tool.
                                            when (screen.state.prefs.sideButtonClick) {
                                                "lasso" -> controller.selectTool(if (controller.state.tool == EditorTool.Lasso) EditorTool.of(controller.state.lastPen) else EditorTool.Lasso)
                                                "previous" -> controller.selectTool(EditorTool.of(controller.state.lastPen))
                                                // Z2: the color palette of the pen in hand (the pen box).
                                                "palette" -> {
                                                    if (controller.state.tool.pen == null) controller.selectTool(EditorTool.of(controller.state.lastPen))
                                                    penBoxOpen = !penBoxOpen
                                                }
                                            }
                                        }
                                    }
                                    // Other people's pens follow the page as it scrolls and zooms.
                                    val canvasTransform = onTransformChanged
                                    onTransformChanged = { t ->
                                        canvasTransform?.invoke(t)
                                        pageTransform = t
                                        follow.transformChanged(t, width.toFloat(), height.toFloat(), collabState, 24f * resources.displayMetrics.density)
                                    }
                                    presence = penPresence
                                    // M10: the chip next to a held finger, and taps on live math answers.
                                    onModifierChip = { b, x, y -> fingerChip = b?.let { FingerChip(it, x, y, controller.state.eraserMode) } }
                                    val fingerTap = onTap
                                    onTap = { x, y -> liveMathTap(liveUi, x, y) || fingerTap?.invoke(x, y) == true }
                                    val penTap = onPenTap
                                    if (penTap != null) onPenTap = { x, y -> liveMathTap(liveUi, x, y) || penTap(x, y) }
                                } }
                            },
                            update = { frame ->
                                val view = frame.ink
                                view.bind(controller)
                                view.setColors(canvasColors)
                                view.eInk = einkMode
                                view.presence = penPresence
                            },
                            onRelease = { frame ->
                                val view = frame.ink
                                view.presence = null
                                view.flowPictureSource?.shutdown()
                                view.flowPictureSource = null
                                view.bindCanvas(null)
                                view.bind(null)
                                exit.view = null
                                surface = null
                                cv?.view = null
                            },
                            modifier = Modifier
                                .fillMaxSize()
                                .testTag("inkSurface"),
                        )
                        if (lumenBoard && cv != null) {
                            var frames by remember(controller) { mutableStateOf(orderedFrames(controller.scene.objects())) }
                            DisposableEffect(controller) {
                                val refresh: () -> Unit = { frames = orderedFrames(controller.scene.objects()) }
                                controller.addSceneListener(refresh)
                                onDispose { controller.removeSceneListener(refresh) }
                            }
                            val hidden = cv.state.layers.filterNot { it.shown }.map { it.id }.toSet()
                            FollowPage({ cv.transform }) { transform ->
                                org.inkstead.app.lumen.whiteboard.BoardLabels(frames.filterNot { it.layer in hidden }, transform)
                            }
                        }
                        // The page moves with every scroll and zoom frame: only what follows it reads it (#180, #181).
                        FollowPage({ pageTransform }) { t ->
                            if (authorColors.isNotEmpty()) org.inkstead.app.collab.NotebookAuthorsOverlay(controller.scene.strokes(), authorColors, t)
                            org.inkstead.app.collab.NotebookPeersOverlay(
                                org.inkstead.app.collab.CollabText.peersOnPage(peers, controller.notebookPath, page.summary.id), t,
                            )
                            strokeReplay?.let { StrokeReplayOverlay(it, t) }
                            LiveMathLayer(controller, liveUi, t, onToast = { show(it) })
                        }
                        val editorContext = LocalContext.current
                        LaunchedEffect(editorContext) { org.inkstead.app.ui.FingerHintPrefs.load(editorContext) }
                        FingerChipLayer(fingerChip, showHint = org.inkstead.app.ui.FingerHintPrefs.showHint)
                        // The page number while the page flow moves (PAG-09): bottom right, gone 2 s after.
                        FollowPage({ flowPageShown }) { shown -> shown?.let { (id, at) ->
                            val number = state.pages.indexOfFirst { it.id == id } + 1
                            LaunchedEffect(at) {
                                kotlinx.coroutines.delay(2000)
                                if (flowPageShown?.second == at) flowPageShown = null
                            }
                            if (number > 0 && state.pages.size > 1) {
                                Text(
                                    stringResource(R.string.page_flow_number, number, state.pages.size),
                                    style = MaterialTheme.typography.labelMedium,
                                    color = ink.onSurface,
                                    modifier = Modifier
                                        .align(Alignment.BottomEnd)
                                        .padding(end = Spacing.s4, bottom = 136.dp)
                                        .background(ink.surfaceSunken, RoundedCornerShape(12.dp))
                                        .padding(horizontal = Spacing.s3, vertical = 4.dp)
                                        .testTag("flowPageNumber"),
                                )
                            }
                        } }
                        if (cv != null && !reading) {
                            // The long press menu at the finger (#194), over the page.
                            pickers?.let { LongPressMenu(cv, it) }
                            if (!lumenBoard) PageQuickActions(cv, Modifier.align(Alignment.TopEnd))
                            // Quick Capture shows all waiting photos together and retries here through the canvas above.
                            if (capturePhotoCanvas == null) {
                                NotebookWaitingPhotos(
                                    cv,
                                    photoLibrary,
                                    Modifier
                                        .align(Alignment.TopCenter)
                                        .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                                        .widthIn(max = 480.dp),
                                )
                            }
                            val clipObject = { pair: Pair<String, String>? -> pair?.let { copyToClipboard(context, it.first) }; Unit }
                            ObjectMenu(
                                cv,
                                ObjectMenuActions(
                                    onCut = { guarded { clipObject(cv.canvas.cut()) } },
                                    onCopy = { guarded { clipObject(cv.canvas.copy()) } },
                                    onDelete = {
                                        guarded { controller.deleteSelection() }
                                        show(
                                            context.resources.getQuantityString(R.plurals.cv_n_items_deleted, 1, 1),
                                            uiResources.getString(R.string.undo) to { controller.undo(); Unit },
                                        )
                                    },
                                    onEditLink = { cv.dialog = CanvasDialog.Link },
                                    onCrop = { id -> cv.cropId = id; cv.dialog = CanvasDialog.Crop },
                                ),
                            )
                        }
                        // A video playing in place (PAG-27).
                        if (cv != null) VideoOverlay(cv)
                        // Flow 2, Lasso A3: the count over the selection's top edge.
                        val selected = state.selection
                        if (cv != null && selected != null && !reading) {
                            FollowPage({ pageTransform }) { t ->
                                if (t != null) SelectionCountTag(selected.ids.size, selected.objects.size, selected.lockedSkipped, selected.bounds, t)
                            }
                        }
                        CanvasExitCover(exit, ink.surfaceSunken)
                        org.inkstead.app.collab.CollabBar(collab, peersHere, peers, collabState, Modifier.align(Alignment.TopStart).padding(Spacing.s3))
                        if (cv != null) {
                            if (!captureOnly) FollowPage({ page.summary.plannerDate }) { date -> PlannerCalendarLayer(cv, date) }
                            if (reading) ReadModeBar(onEdit = { cv.canvas.setReadMode(false) }, modifier = Modifier.align(Alignment.BottomCenter).padding(Spacing.s4))
                            FollowPage({ page.summary.isWhiteboard }) { whiteboard ->
                                if (whiteboard && !lumenBoard && cv.state.prefs.showMinimap && cv.viewW > 0f) {
                                    FollowPage({ cv.transform }) { t ->
                                        Minimap(
                                            cv.canvas, t, cv.viewW, cv.viewH,
                                            onCentre = { x, y -> cv.view?.centreOn(x, y) },
                                            modifier = Modifier.align(Alignment.BottomEnd).padding(Spacing.s3),
                                        )
                                    }
                                }
                            }
                        }
                        // M9: this device's toolbar, at the bottom, along the top or on a side.
                        val display = LocalAppSettings.current?.display
                        val trayCompact = compact || fold.split
                        val placement = if (trayCompact || display == null) ToolbarPlacement.Floating else display.toolbar.placement
                        val customTools = display != null && display.toolbar.tools != org.inkstead.app.display.DisplaySettings.TOOLBAR_CHOICES.defaults
                        val trayTools = if (lumen && !customTools) {
                            lumenTools(trayCompact, cv != null, state.tool)
                        } else {
                            trayToolsFor(display?.toolbar, hasCanvas = cv != null, compact = !lumen && trayCompact)
                        }
                        // Lumen: the tray's place from the core, one per device class; without one yet, the classic place.
                        val smallestWidth = androidx.compose.ui.platform.LocalConfiguration.current.smallestScreenWidthDp
                        val lumenTray = if (lumen) {
                            remember(controller.library, smallestWidth) {
                                LumenTrayState(
                                    LumenTrayBridge.store(controller.library),
                                    LumenTrayDeviceClass.of(smallestWidth),
                                    display?.toolbar?.placement ?: ToolbarPlacement.Floating,
                                )
                            }
                        } else {
                            null
                        }
                        // A place set on another tablet or phone arrives with the synced settings.
                        if (lumenTray != null) LaunchedEffect(lumenTray, repository?.settingsRevision) { lumenTray.refresh() }
                        val showsLumenTray = lumenTray != null && !reading && strokeReplay == null &&
                            (if (lumenBoard) state.tool != EditorTool.Lasso else !trayCompact || state.selection == null)
                        val onTrayTool: (EditorTool) -> Unit = { tool ->
                            when {
                                // The shape tool opens its panel (PEN-19).
                                tool == EditorTool.Shapes && cv != null -> {
                                    if (state.tool == tool) cv.shapePanel = !cv.shapePanel else { controller.selectTool(tool); cv.shapePanel = true }
                                    penBoxOpen = false
                                }
                                // Tap the active pen again for its settings (flow 2).
                                tool == state.tool && tool.pen != null -> penBoxOpen = !penBoxOpen
                                // Tap the active eraser to switch mode (PEN-10).
                                tool == state.tool && tool == EditorTool.Eraser -> controller.toggleEraserMode()
                                else -> {
                                    controller.selectTool(tool)
                                    if (tool == EditorTool.Lasso) penBoxOpen = false
                                }
                            }
                        }
                        // More tools at the end of the tray (flow 2 `e2-moretools`), with the canvas.
                        var editTray by remember { mutableStateOf(false) }
                        // The tools a narrow window's tray had no room for; More tools lists them (M3 sizes).
                        var trayOverflow by remember { mutableStateOf<List<EditorTool>>(emptyList()) }
                        val onTrayOverflow: (List<EditorTool>) -> Unit = { if (it != trayOverflow) trayOverflow = it }
                        val moreTools: (@Composable () -> Unit)? = if (cv != null && pickers != null) {
                            {
                                Box {
                                    if (!lumen || !trayCompact) MoreToolsButton(
                                        selected = state.tool !in trayTools(trayTools, state.tool) || state.tool in trayOverflow,
                                        vertical = lumenTray?.dock?.vertical ?: placement.vertical,
                                        lumen = lumen,
                                    ) { moreToolsOpen = !moreToolsOpen }
                                    MoreToolsPanel(
                                        open = moreToolsOpen,
                                        compact = compact,
                                        screen = cv,
                                        pickers = pickers,
                                        trayTools = trayTools,
                                        overflow = if (lumen) EditorTool.basic - trayTools.toSet() else trayOverflow,
                                        onTool = onTrayTool,
                                        onEditTray = display?.let { { editTray = true } },
                                        onDismiss = { moreToolsOpen = false },
                                    )
                                }
                            }
                        } else null
                        if (editTray && display != null) org.inkstead.app.display.ToolbarEditor(display, onClose = { editTray = false })
                        if (!lumen && !reading && strokeReplay == null && placement != ToolbarPlacement.Floating) {
                            ToolTray(
                                state = state,
                                compact = trayCompact,
                                tools = trayTools,
                                onTool = onTrayTool,
                                onColor = { controller.setColor(it) },
                                onOpenPenBox = { penBoxOpen = !penBoxOpen },
                                side = placement.takeIf { it.vertical },
                                moreTools = moreTools,
                                onOverflow = onTrayOverflow,
                                modifier = Modifier
                                    .align(
                                        when (placement) {
                                            ToolbarPlacement.Left -> Alignment.CenterStart
                                            ToolbarPlacement.Right -> Alignment.CenterEnd
                                            else -> Alignment.TopCenter
                                        },
                                    )
                                    .padding(Spacing.s3)
                                    .clearOfFold(),
                            )
                        }
                        // The pen box: over the page as it was, or (Lumen) as the card out of the tray and the inspector's Pen tab.
                        val penBox: @Composable (Boolean) -> Unit = { inPanel ->
                            PenBox(
                                extraPens = cv != null,
                                showPresets = !captureOnly,
                                state = state,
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
                                    onClose = { penBoxOpen = false },
                                    fingerDrawing = fingerDraws to toggleFingerDrawing,
                                    onMovePreset = { from, to -> controller.movePreset(from, to) },
                                    onRenamePreset = { id, name -> controller.renamePreset(id, name) },
                                    opacity = cv?.let { it.state.penOpacity[state.lastPen] ?: 1f },
                                    onOpacity = cv?.let { screen -> { o: Float -> screen.canvas.setPenOpacity(state.lastPen, o) } },
                                    onHighlighterFill = if (cv != null && controller.inkTools.isNative) { f: Boolean -> controller.setHighlighterFill(f) } else null,
                                    fillGapMm = fillGap,
                                    onFillGapMm = { mm -> controller.setFillGapMm(mm); fillGap = controller.fillGapMm },
                                    watercolorWetness = cv?.state?.prefs?.watercolorWetness ?: 0.5f,
                                    watercolorTexture = cv?.state?.prefs?.watercolorTexture ?: true,
                                    onWatercolorTexture = cv?.let { screen ->
                                        { on: Boolean ->
                                            val next = screen.state.prefs.copy(watercolorTexture = on)
                                            org.inkstead.app.canvas.CanvasPrefsStore(context).save(next)
                                            screen.canvas.setPrefs(next)
                                        }
                                    },
                                    onWatercolorWetness = cv?.let { screen ->
                                        { w: Float ->
                                            val next = screen.state.prefs.copy(watercolorWetness = w)
                                            org.inkstead.app.canvas.CanvasPrefsStore(context).save(next)
                                            screen.canvas.setPrefs(next)
                                        }
                                    },
                                ),
                                inPanel = inPanel,
                                lumen = lumen,
                            )
                        }
                        // A6 (Ali 2026-11-26): on a phone the tools dock across the bottom edge instead of floating.
                        val docked = compact && !fold.split
                        val showBoardActions = lumenBoard && !bare && !reading && !page.summary.locked &&
                            strokeReplay == null && pickers != null
                        val boardInset = if (showBoardActions) 72.dp else 0.dp
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                            modifier = Modifier
                                .align(Alignment.BottomCenter)
                                .padding(
                                    start = Spacing.s3,
                                    end = Spacing.s3,
                                    bottom = boardInset + when {
                                        // Lumen: above a tray docked at the bottom (or folded there).
                                        showsLumenTray && lumenTray.dock == LumenTrayDock.Bottom ->
                                            lumenTray.traySize.height.dp + LumenTrayLayout.margin(trayCompact).dp + Spacing.s3
                                        lumen -> 18.dp
                                        docked && !reading -> 0.dp
                                        else -> 18.dp
                                    },
                                ),
                        ) {
                            AnimatedVisibility(visible = toast != null && toastReady, enter = inkSlideIn(InkEdge.Bottom, Motion.toast), exit = inkSlideOut(InkEdge.Bottom, Motion.toast)) {
                                Toast(toast.orEmpty(), toastAction?.let { (label, act) ->
                                    label to {
                                        act()
                                        toast = null
                                        toastAction = null
                                    }
                                })
                            }
                            AnimatedVisibility(
                                visible = !lumen && tips?.showing == org.inkstead.app.ui.TipId.WriteHint && toast == null && !reading && !penBoxOpen,
                                enter = inkSlideIn(InkEdge.Bottom, Motion.toast),
                                exit = inkSlideOut(InkEdge.Bottom, Motion.toast),
                            ) {
                                WriteHintPill(onDone = { tips?.dismiss() })
                            }
                            if (cv != null && !reading) {
                                cv.state.restyle?.let { RestyleBar(cv.canvas, it) }
                                cv.state.editing?.let { target -> TextBoxEditor(cv.canvas, target, onClose = { cv.canvas.stopEditing() }) }
                                if (!captureOnly && cv.dialog == CanvasDialog.Stickers && pickers != null) {
                                    StickersSheet(
                                        cv.canvas,
                                        lang = androidx.compose.ui.platform.LocalConfiguration.current.locales[0].language,
                                        onPick = { pack, sticker ->
                                            cv.dialog = CanvasDialog.None
                                            val (x, y) = cv.viewCentre()
                                            guarded { cv.canvas.placeSticker(pack.id, sticker.id, x - org.inkstead.app.canvas.STICKER_SIZE / 2, y - org.inkstead.app.canvas.STICKER_SIZE / 2) }
                                        },
                                        onImportPack = pickers.stickerPack,
                                        onClose = { cv.dialog = CanvasDialog.None },
                                    )
                                }
                                if (state.tool == EditorTool.Shapes && cv.shapePanel) {
                                    AwayFromHand(popover) { ShapePanel(cv.canvas, cv.state, onClose = { cv.shapePanel = false }) }
                                }
                                if (state.tool == EditorTool.Eraser && state.selection == null) {
                                    EraserFilterBar(cv.canvas, cv.state) { f, n ->
                                        cv.eraseAll = f to n
                                        cv.dialog = CanvasDialog.EraseAll
                                    }
                                }
                                if (state.tool == EditorTool.Tape) TapeBar(cv.canvas, cv.state)
                            }
                            state.selection?.let { sel ->
                                // The lasso menu fades in once the pen has lifted (design/motion.md).
                                PopsIn(TransformOrigin(0.5f, 1f)) {
                                    // A column like the one around it: the drag handle above the menu.
                                    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                                        if (cv != null) {
                                            val clip = { pair: Pair<String, String>? -> pair?.let { copyToClipboard(context, it.first) }; Unit }
                                            org.inkstead.app.workspace.LassoDragHandle(cv)
                                            CanvasSelectionBar(
                                                canvas = cv.canvas,
                                                state = cv.state,
                                                count = sel.size,
                                                lockedSkipped = sel.lockedSkipped,
                                                pages = state.pages,
                                                // Shown only with a selection, which a page change clears.
                                                currentPage = page.index,
                                                // Lumen: the lasso bar in 26 dp corners.
                                                radius = if (lumen) 26.dp else 20.dp,
                                                actions = SelectionActions(
                                                    onDelete = {
                                                        guarded { controller.deleteSelection() }
                                                        // `e2_lasso_deleted`: "14 strokes deleted", with Undo.
                                                        show(
                                                            org.inkstead.app.canvas.selectionCount(context, sel.size, sel.objects.isEmpty(), R.plurals.cv_n_strokes_deleted, R.plurals.cv_n_items_deleted),
                                                            uiResources.getString(R.string.undo) to { controller.undo(); Unit },
                                                        )
                                                    },
                                                    // Ask leads the bar while AI and "Ask about a selection" are on (S2, S6).
                                                    onAsk = if (aiSheets.asksAboutSelections) {
                                                        {
                                                            // The page handle on the main thread; the reading off it.
                                                            val handle = controller.pageHandle
                                                            askScope.launch {
                                                                val text = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                                                                    if (sel.ids.isEmpty()) null else runCatching { handle.readStrokes(sel.ids) }.getOrNull()
                                                                }.orEmpty()
                                                                askAnswerAt = (sel.bounds.right + 12f) to sel.bounds.y
                                                                selectionAsk = aiSheets.askAboutSelection(controller.notebookPath, text)
                                                            }
                                                        }
                                                    } else {
                                                        null
                                                    },
                                                    askOn = selectionAsk != null,
                                                    // UI-28: the handwriting read on the device, as Ask reads it. It isn't typed text, so a
                                                    // translation has no Replace.
                                                    onSelectionTool = if (sel.ids.isEmpty()) {
                                                        null
                                                    } else {
                                                        { tool ->
                                                            val handle = controller.pageHandle
                                                            askScope.launch {
                                                                val text = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                                                                    runCatching { handle.readStrokes(sel.ids) }.getOrNull()
                                                                }.orEmpty().trim()
                                                                if (text.isEmpty()) {
                                                                    show(uiResources.getString(R.string.sel_no_handwriting))
                                                                } else {
                                                                    selectionTool = org.inkstead.app.selection.SelectionToolCall(tool, text)
                                                                }
                                                            }
                                                        }
                                                    },
                                                    onConvertToText = if (sel.ids.isEmpty()) {
                                                        null
                                                    } else {
                                                        {
                                                            val handle = controller.pageHandle
                                                            val bounds = sel.bounds
                                                            askScope.launch {
                                                                val text = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                                                                    runCatching { handle.readStrokes(sel.ids) }.getOrNull()
                                                                }.orEmpty().trim()
                                                                if (text.isEmpty()) {
                                                                    show(uiResources.getString(R.string.sel_no_handwriting))
                                                                } else {
                                                                    convertToText = ConvertToTextRequest(text, bounds)
                                                                }
                                                            }
                                                        }
                                                    },
                                                    onShareImage = {
                                                        if (!shareSelectionImage(context, controller)) show(uiResources.getString(R.string.toast_edit_failed))
                                                    },
                                                    onDone = { controller.clearSelection() },
                                                    onCopy = { guarded { clip(cv.canvas.copy()) } },
                                                    onCut = { guarded { clip(cv.canvas.cut()) } },
                                                    onCopyMermaid = { guarded { cv.canvas.mermaid()?.let { copyToClipboard(context, it, "mermaid") } } },
                                                    onLink = { cv.dialog = CanvasDialog.Link },
                                                    onCrop = { id -> cv.cropId = id; cv.dialog = CanvasDialog.Crop },
                                                    onMakeSticker = if (captureOnly) null else {
                                                        {
                                                            guarded {
                                                                val lib = controller.canvasLibrary
                                                                val packs = lib?.stickerPacks().orEmpty()
                                                                val mine = packs.firstOrNull { !it.builtin }?.id ?: packs.firstOrNull()?.id
                                                                if (lib != null && mine != null) {
                                                                    lib.stickerFromSelection(controller.notebookId, controller.state.currentPage.id, sel.canvas, uiResources.getString(R.string.cv_sticker_default_name), mine)
                                                                    show(uiResources.getString(R.string.cv_notice_sticker_made))
                                                                }
                                                            }
                                                        }
                                                    },
                                                    onEditText = sel.objects.singleOrNull()?.takeIf { id ->
                                                        controller.scene.objectOf(id)?.kind.let { it == org.inkstead.app.ink.ObjectKind.Text || it == org.inkstead.app.ink.ObjectKind.Table }
                                                    }?.let { id -> { controller.clearSelection(); cv.canvas.startEditing(id) } },
                                                    onMath = org.inkstead.app.math.MathActions.mathForSelection(cv, sel, allowTranscription = flags?.math == true),
                                                    editMath = org.inkstead.app.math.MathActions.editForSelection(cv, sel),
                                                    backToInk = org.inkstead.app.math.MathActions.backToInkForSelection(cv, sel),
                                                    onFlashcard = cards?.let { c ->
                                                        {
                                                            cardScope.launch {
                                                                if (!c.startFlashcard()) show(uiResources.getString(R.string.study_nothing_selected))
                                                            }
                                                        }
                                                    },
                                                    onOcclusion = cards?.let { c ->
                                                        {
                                                            cardScope.launch {
                                                                if (!c.startOcclusion()) show(uiResources.getString(R.string.study_nothing_selected))
                                                            }
                                                        }
                                                    },
                                                ),
                                            )
                                        } else {
                                            SelectionBar(
                                                count = sel.ids.size,
                                                onDelete = { guarded { controller.deleteSelection() } },
                                                onDone = { controller.clearSelection() },
                                            )
                                        }
                                    }
                                }
                            }
                            // Lumen: the pen box is the card out of the tray, on a phone too.
                            if (penBoxOpen && !reading && !showsLumenTray) AwayFromHand(popover) { penBox(false) }
                            val replaying = strokeReplay
                            if (replaying != null) StrokeReplayBar(
                                state = replaying,
                                compact = compact,
                                onPlayPause = {
                                    strokeReplay = replaying.copy(
                                        playing = !replaying.playing,
                                        time = if (replaying.atEnd) 0.0 else replaying.time,
                                    )
                                },
                                onSeek = { t -> strokeReplay = strokeReplay?.let { it.copy(time = t.coerceIn(0.0, it.timeline.total)) } },
                                onSpeed = { strokeReplay = replaying.copy(speed = if (replaying.speed >= 8) 1 else replaying.speed * 2) },
                                onClose = { strokeReplay = null },
                            ) else if (!lumen && !reading && docked && state.selection == null) PhoneDockedToolbar(
                                state = state,
                                onTool = onTrayTool,
                                onColor = { controller.setColor(it) },
                                onWidth = { controller.setWidth(it) },
                                onOpenPenBox = { penBoxOpen = !penBoxOpen },
                                onRuler = cv?.let { screen -> { val (x, y) = screen.viewCentre(); screen.canvas.toggleRuler("ruler", x, y) } },
                                onMoreTools = if (moreTools != null) { { moreToolsOpen = true } } else null,
                                fingerDrawing = fingerDraws to toggleFingerDrawing,
                                moreTools = moreTools,
                                // Across the whole width: out of the column's side padding.
                                modifier = Modifier.layout { measurable, constraints ->
                                    val extra = (Spacing.s3 * 2).roundToPx()
                                    val width = constraints.maxWidth + extra
                                    val placeable = measurable.measure(constraints.copy(minWidth = width, maxWidth = width))
                                    layout(constraints.maxWidth, placeable.height) { placeable.place(-extra / 2, 0) }
                                },
                            ) else if (!lumen && !reading && placement == ToolbarPlacement.Floating) ToolTray(
                                state = state,
                                compact = trayCompact,
                                tools = trayTools,
                                onTool = onTrayTool,
                                onColor = { controller.setColor(it) },
                                onOpenPenBox = { penBoxOpen = !penBoxOpen },
                                onToolPlaced = { tool, x -> toolCentres[tool] = x },
                                fingerDrawing = fingerDraws to toggleFingerDrawing,
                                moreTools = moreTools,
                                onOverflow = onTrayOverflow,
                                modifier = Modifier.clearOfFold(),
                            )
                        }
                        if (lumenTray != null) {
                            val startIsLeft = androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Ltr
                            val railAtStart = (lumenTray.dock == LumenTrayDock.Left && startIsLeft) || (lumenTray.dock == LumenTrayDock.Right && !startIsLeft)
                            // With the inspector beside the page, a tray on that side or floating moves inward: a layout
                            // offset only, the place kept in the core stays.
                            val inspectorInset = if (inspectorOpen && !trayCompact && !bare) LumenInspectorWidth + Spacing.s4 else 0.dp
                            val rtl = androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Rtl
                            if (showBoardActions && cv != null && pickers != null) {
                                var addOpen by remember { mutableStateOf(false) }
                                org.inkstead.app.lumen.whiteboard.BoardActions(
                                    state.tool, cv.state.shapeKind == "connector",
                                    onSelect = { cv.shapePanel = false; onTrayTool(EditorTool.Lasso) },
                                    onPen = {
                                        cv.shapePanel = false
                                        lumenTray.folded = false
                                        controller.selectTool(EditorTool.of(state.lastPen))
                                    },
                                    onNote = { cv.viewCentre().let { (x, y) -> cv.canvas.addStickyNote(x, y) } },
                                    onShape = {
                                        controller.selectTool(EditorTool.Shapes)
                                        if (cv.state.shapeKind == "connector") cv.canvas.setShapeKind("auto")
                                        cv.shapePanel = true
                                    },
                                    onConnector = {
                                        cv.shapePanel = false
                                        controller.selectTool(EditorTool.Shapes)
                                        cv.canvas.setShapeKind("connector")
                                    },
                                    onAdd = { addOpen = true },
                                    modifier = Modifier.align(Alignment.BottomCenter).padding(end = inspectorInset, bottom = 12.dp),
                                ) { InsertMenu(cv, pickers, addOpen, { addOpen = false }) }
                            }
                            if (lumenBoard && cv != null && !bare && strokeReplay == null) {
                                val empty = noStrokes && !hasObjects
                                if (empty && !reading && !canvasEditing && !page.summary.locked && !inspectorOpen) {
                                    EmptyBoard(Modifier.align(Alignment.Center).padding(Spacing.s4))
                                }
                                val rail = showsLumenTray && lumenTray.dock.vertical && !railAtStart
                                val end = inspectorInset + if (rail) lumenTray.traySize.width.dp + Spacing.s3 else 0.dp
                                val top = trayCompact || reading
                                val sameEdge = lumenTray.dock == if (top) LumenTrayDock.Top else LumenTrayDock.Bottom
                                val inset = if (showsLumenTray && sameEdge) lumenTray.traySize.height.dp + Spacing.s4 else 0.dp
                                FollowPage({ cv.transform }) { transform ->
                                    val density = androidx.compose.ui.platform.LocalDensity.current.density
                                    BoardControls(
                                        scale = transform.scale,
                                        compact = top,
                                        onFit = { cv.view?.fitContent() },
                                        onZoom = { up -> cv.view?.showTransform(stepZoom(transform, cv.viewW, cv.viewH, density, up)) },
                                        frames = {
                                            androidx.compose.runtime.key(page.summary.id) {
                                                FrameControls(
                                                    compact = top,
                                                    menu = boardFrames,
                                                    onMenu = { boardFrames = it },
                                                    writable = !reading && !page.summary.locked && cv.viewW > 0 && cv.viewH > 0,
                                                    transform = transform,
                                                    frames = {
                                                        val hidden = cv.state.layers.filterNot { it.shown }.map { it.id }.toSet()
                                                        orderedFrames(controller.scene.objects().filterNot { it.layer in hidden })
                                                    },
                                                    onAdd = { title ->
                                                        if (cv.canvas.addObjectJson(frameJson(cv.visibleRect(), title)) == null) {
                                                            show(uiResources.getString(R.string.toast_edit_failed))
                                                        }
                                                    },
                                                    onShow = { bounds ->
                                                        cv.view?.showTransform(org.inkstead.app.canvas.WhiteboardMath.fitContent(
                                                            bounds, cv.viewW, cv.viewH, 48f * density, density,
                                                        ))
                                                    },
                                                    onRestore = { cv.view?.showTransform(it) },
                                                    onExport = { boardExport = true },
                                                )
                                            }
                                        },
                                        modifier = Modifier.align(if (top) Alignment.TopEnd else Alignment.BottomEnd)
                                            .padding(end = end, top = if (top) inset else 0.dp, bottom = if (top || !showBoardActions) 0.dp else if (stackBoardControls) inset + 76.dp else 0.dp)
                                            .padding(Spacing.s3),
                                    ) {
                                        if (!empty && cv.state.prefs.showMinimap && cv.viewW > 0f) {
                                            Minimap(cv.canvas, transform, cv.viewW, cv.viewH, onCentre = { x, y -> cv.view?.centreOn(x, y) })
                                        }
                                    }
                                }
                            }
                            if (showsLumenTray && penBoxOpen && !lumenTray.folded) penBox(false)
                            // Side-by-side controls leave the 160 dp minimap beside the bottom tray.
                            // The tray layer clamps only when the centred row would cover the map.
                            val trayEndInset = inspectorInset + if (
                                showBoardActions && !stackBoardControls && !trayCompact &&
                                lumenTray.dock == LumenTrayDock.Bottom && cv?.state?.prefs?.showMinimap == true &&
                                (!noStrokes || hasObjects)
                            ) 160.dp + Spacing.s3 else 0.dp
                            if (showsLumenTray) LumenTrayLayer(
                                state = lumenTray,
                                modifier = if (showBoardActions) Modifier.padding(bottom = boardInset) else Modifier,
                                editor = state,
                                compact = trayCompact,
                                tray = { _, grip, shadow ->
                                    LumenToolTray(
                                        tray = lumenTray,
                                        state = state,
                                        compact = trayCompact,
                                        tools = trayTools,
                                        onTool = onTrayTool,
                                        onColor = { controller.setColor(it) },
                                        onOpenPenBox = { penBoxOpen = !penBoxOpen },
                                        fingerDrawing = fingerDraws to toggleFingerDrawing,
                                        moreTools = moreTools,
                                        grip = grip,
                                        shadow = shadow,
                                    )
                                },
                                leftInset = if (rtl) trayEndInset else 0.dp,
                                rightInset = if (rtl) 0.dp else trayEndInset,
                            )
                        }
                        if (lumen && !bare) {
                            // Lumen: the inspector, Pen, Page and Info; beside the page on a tablet, a sheet on a phone.
                            val inspectorPage = LumenPageActions(
                                onToggleBookmark = { guarded { controller.toggleBookmark() } },
                                onChangePaper = { paper = PaperRequest(forNewPage = false, pageIndex = controller.state.currentIndex) },
                                onAddPage = { paper = PaperRequest(forNewPage = true, pageIndex = controller.state.currentIndex) },
                                onOverview = {
                                    inspectorOpen = false
                                    showsOverview = true
                                },
                            )
                            val inspectorPen: @Composable () -> Unit = { penBox(true) }
                            val inspectorInfo: @Composable () -> Unit = {
                                FollowPage({ page }) { open ->
                                    NotebookInfo(controller, state.on(open), audio?.recordings?.size, cards != null, onClose = { inspectorOpen = false }, withHeader = false)
                                }
                            }
                            if (!trayCompact) {
                                FollowPage({ page }) { open ->
                                    LumenInspectorPanel(
                                        open = inspectorOpen,
                                        state = state.on(open),
                                        readOnly = reading,
                                        onClose = { inspectorOpen = false },
                                        pen = inspectorPen,
                                        info = inspectorInfo,
                                        page = inspectorPage,
                                        modifier = Modifier.align(Alignment.TopEnd),
                                    )
                                }
                            } else if (inspectorOpen) {
                                FollowPage({ page }) { open ->
                                    LumenInspectorSheet(state.on(open), reading, { inspectorOpen = false }, inspectorPen, inspectorInfo, inspectorPage)
                                }
                            }
                        }
                        // Tool-specific hints avoid the tray and side rails.
                        val hintRoom = if (lumenTray != null) {
                            LumenHintRoom.of(
                                tray = if (showsLumenTray) lumenTray.resting else androidx.compose.ui.geometry.Rect.Zero,
                                area = lumenTray.area,
                                base = Spacing.s3.value,
                                height = LumenHintRoom.HEIGHT,
                                gap = Spacing.s3.value,
                            )
                        } else {
                            LumenHintRoom(48f, 0f, 0f)
                        }
                        val hintPlace = Modifier
                            .align(Alignment.TopCenter)
                            .absolutePadding(left = hintRoom.left.dp, right = hintRoom.right.dp)
                            .padding(top = hintRoom.top.dp)
                        // Flow 11: the first new notebook says where to write, until its first stroke.
                        if (!lumen && firstHint && !bare && !reading) FirstNotebookHint(hintPlace)
                        val audioBottomCard = audio != null && (recordingHere != null || (audio.selected != null && audio.panelOpen && !playerInPanel))
                        val hasBottomCard = audioBottomCard || (cards?.draft != null)
                        if (org.inkstead.app.lumen.notebook.showsWriteHint(
                                hasTray = lumenTray != null,
                                isBoard = isBoard,
                                bare = bare,
                                reading = reading,
                                penBoxOpen = penBoxOpen,
                                hasToast = toast != null,
                                hasBottomCard = hasBottomCard,
                                hintRequested = firstHint || tips?.showing == org.inkstead.app.ui.TipId.WriteHint,
                            )
                        ) {
                            val tray = lumenTray!!
                            val edge = tray.dock
                            val inset = if (showsLumenTray) LumenTrayLayout.margin(trayCompact).dp + 16.dp else 0.dp
                            val rail = if (edge.vertical) tray.traySize.width.dp + inset else 0.dp
                            LumenWriteHint(
                                first = firstHint, compact = trayCompact, finger = fingerDraws,
                                gestures = penSettings.twoFingerUndo && penSettings.threeFingerRedo,
                                onToggle = toggleFingerDrawing,
                                onDone = { if (firstHint) appSettings.finishFirstNotebookHint() else tips?.dismiss() },
                                modifier = Modifier.align(Alignment.BottomCenter)
                                    .absolutePadding(left = if (edge == LumenTrayDock.Left) rail else 0.dp, right = if (edge == LumenTrayDock.Right) rail else 0.dp)
                                    .padding(bottom = if (edge == LumenTrayDock.Bottom) tray.traySize.height.dp + inset else 16.dp),
                            )
                        }
                        // PEN-33 T10: while a polyline, closed polyline or curve is made tap by tap.
                        val pointKind = remember(cv, cv?.state?.shapeKind) { cv?.canvas?.pointKindPicked == true }
                        if (cv != null && pointKind && state.tool == EditorTool.Shapes && !reading && !bare) {
                            CanvasHint(
                                stringResource(R.string.cv_point_shape_hint),
                                hintPlace.testTag("pointShapeHint"),
                                onDone = { cv.canvas.finishPointShape() },
                            )
                        }
                        // AUD-21, card A1: above the tray, so the buttons stay reachable.
                        FollowPage({ pageTransform }) { t -> LiveMathCardLayer(controller, liveUi, t) { text, action -> show(text, action) } }
                        // Flow 6, Tape A2: with the tape out, the page's strips and what to do with them.
                        // Saves are read only with the tape out, so they recompose nothing otherwise.
                        if (cards != null && cv != null && state.tool == EditorTool.Tape && !bare && !reading && !compact) FollowPage({ page }) { open ->
                        val tapeVersion = saved[open.summary.id]
                        val tapeStrips = remember(cards, open.summary.id, tapeVersion, open.canUndo, open.canRedo) { cards.tapeStrips }
                        if (tapeStrips > 0) {
                            org.inkstead.app.study.TapeCard(
                                cards = cards,
                                strips = tapeStrips,
                                scope = cardScope,
                                onPeelAll = {
                                    val all = cv.state.openTape.size >= tapeStrips
                                    if (all) cv.canvas.closeAllTape() else cv.canvas.openAllTape()
                                },
                                onToast = ::show,
                                onStudy = { made ->
                                    tapeSession = org.inkstead.app.study.StudySessionRequest("", org.inkstead.app.study.OnlyMade.deckName(made.deckFile).ifEmpty { state.notebookTitle }, only = made)
                                },
                                modifier = Modifier.align(Alignment.TopEnd).padding(Spacing.s4).widthIn(max = 400.dp),
                            )
                        }
                        }
                        // Flow 11: a contextual tip, over the tool it is about.
                        val tip = tips?.showing?.takeIf { it != org.inkstead.app.ui.TipId.WriteHint }
                        if (tip != null && !reading) {
                            val tool = if (tip == org.inkstead.app.ui.TipId.LassoDrag) EditorTool.Lasso else EditorTool.Eraser
                            TipBubble(
                                tip = tip,
                                anchorX = if (placement == ToolbarPlacement.Floating) toolCentres[tool] else null,
                                onGotIt = { tips.dismiss() },
                                onTurnOff = {
                                    tips.turnOff()
                                    show(uiResources.getString(R.string.toast_tips_off_bubble))
                                },
                                modifier = Modifier.align(Alignment.BottomStart).padding(bottom = 18.dp + 86.dp + Spacing.s3),
                            )
                        }
                        // Over the pen tray, so the long-press menu near the bottom stays readable.
                        if (audio != null && !reading) {
                            // Only that menu needs to know where the page is. While it is closed a scroll leaves the
                            // overlay alone: composing it lays out and draws the whole window again (#1263).
                            FollowPage({ if (audio.menu != null) cv?.transform else null }) { t ->
                                AudioOverlays(
                                    audio, surface, t, compact, state.selection,
                                    findHits = if (findOpen) find.spokenShown else emptyList(),
                                    playerInPanel = playerInPanel,
                                    bottomInset = if (placement == ToolbarPlacement.Floating) 18.dp + 86.dp + Spacing.s3 else Spacing.s4,
                                )
                            }
                        }
                        // Flow 6, Make A2: quick mode is a pill over the page with the cards made here.
                        if (cards != null && cards.draft?.quick == true) {
                            org.inkstead.app.study.QuickModeBar(
                                cards = cards,
                                notebook = state.notebookTitle,
                                onDone = {
                                    val made = cards.end()
                                    if (made > 0) show(context.resources.getQuantityString(R.plurals.study_cards_made, made, made))
                                },
                                modifier = Modifier
                                    .align(Alignment.BottomCenter)
                                    .fillMaxWidth()
                                    .padding(horizontal = Spacing.s4)
                                    .padding(bottom = if (!reading && placement == ToolbarPlacement.Floating) 18.dp + 86.dp + Spacing.s3 else Spacing.s4),
                            )
                        }
                        if (compact) {
                            cards?.draft?.takeIf { !it.quick }?.let {
                                org.inkstead.app.study.FlashcardPanel(cards, cardScope, ::show, Modifier.align(Alignment.BottomCenter).fillMaxWidth().fillMaxHeight(0.6f))
                            }
                        }
                    }
                }
                if (!overlayPanels) endPanels()
                cards?.let { org.inkstead.app.study.OcclusionEditorDialog(it, cardScope, ::show) }
                if (repository != null) {
                    tapeSession?.let { request ->
                        org.inkstead.app.study.ReviewSessionDialog(
                            repository = repository,
                            request = request,
                            onDismiss = { tapeSession = null; cardScope.launch { cards?.refreshMarks() } },
                            onOpen = { _, _ -> tapeSession = null },
                        )
                    }
                }
                if (panelAtEnd) sidePanel()
            }
            if (overlayPanels && openPanels.isNotEmpty()) {
                Row(Modifier.align(Alignment.TopEnd).fillMaxHeight().shadow(8.dp).testTag("panelOverlay")) { endPanels() }
            }
            }
            cv?.state?.zoomWindow?.let { z ->
                if (!reading) ZoomWindowPane(cv.canvas, z, canvasColors, penSettings, onClose = { cv.canvas.setZoomWindow(null) })
            }
        }
        cv?.let { screen ->
            if (lumenBoard && boardExport) {
                androidx.compose.runtime.key(controller, page.summary.id, page.summary.locked) {
                    val frames = remember {
                        val hidden = screen.state.layers.filterNot { it.shown }.map { it.id }.toSet()
                        orderedFrames(controller.scene.objects().filterNot { it.layer in hidden })
                    }
                    val areas = remember { exportAreas(screen.visibleRect(), frames) }
                    BoardExportDialog(
                        controller.notebookHandle, page.summary.id, state.notebookTitle, areas,
                        frameNames = remember { frames.map { org.inkstead.app.lumen.whiteboard.frameName(it) } },
                        onNotebook = { boardExport = false; screen.dialog = CanvasDialog.Export },
                        onClose = { boardExport = false },
                    )
                }
            }
            CanvasDialogs(screen) { show(it) }
            org.inkstead.app.math.MathSheets(screen) { show(it) }
            if (!captureOnly && screen.dialog == CanvasDialog.InkBlockScratch) {
                org.inkstead.app.inkblock.InkBlockScratch(controller.libraryHandle, onBack = { screen.dialog = CanvasDialog.None })
            }
        }
        paper?.let { req ->
            val page = state.pages.getOrNull(req.pageIndex)
            val mode = when {
                req.defaults -> PaperMode.Defaults
                req.forNewPage -> PaperMode.Add
                else -> PaperMode.Change
            }
            TemplatePicker(
                templates = state.templates,
                initial = when (mode) {
                    PaperMode.Add -> controller.newPagePaper()
                    PaperMode.Change -> page?.let { controller.paperOf(it.id) } ?: PagePaper()
                    PaperMode.Defaults -> controller.pageDefaults() ?: controller.newPagePaper()
                },
                mode = mode,
                pageWidth = page?.width ?: org.inkstead.app.ink.PenDefaults.A4_WIDTH,
                pageHeight = page?.height ?: org.inkstead.app.ink.PenDefaults.A4_HEIGHT,
                initialPosition = { controller.newPagePaper(it) },
                onDismiss = { paper = null },
                onConfirm = { chosen, position, useForNew ->
                    paper = null
                    guarded {
                        when (mode) {
                            PaperMode.Add -> controller.addPage(chosen, position, useForNew)
                            PaperMode.Change -> (listOf(req.pageIndex) + req.more).forEach { controller.setPaper(it, chosen.template, chosen.color) }
                            PaperMode.Defaults -> controller.setPageDefaults(chosen)
                        }
                    }
                },
            )
        }
        // The overview marks the open page: it follows the page apart from [state] (a scroll changes only the page).
        if (showsOverview) FollowPage({ page }) { open ->
            PageOverview(
                toast = toast?.takeIf { toastReady },
                toastAction = toastAction?.let { (label, act) ->
                    label to {
                        act()
                        toast = null
                        toastAction = null
                    }
                },
                state = state.on(open).copy(savedVersions = saved),
                title = state.notebookTitle,
                actions = pageActions,
                overview = OverviewActions(
                    onRotate = { ids, quarters -> rotatePages(ids, quarters) },
                    onDuplicate = { ids -> guarded { controller.duplicatePages(ids) } },
                    onPaper = { indices ->
                        if (indices.isNotEmpty()) paper = PaperRequest(forNewPage = false, pageIndex = indices.first(), more = indices.drop(1))
                    },
                    onBookmark = { ids, on -> guarded { controller.setBookmarks(ids, on) } },
                    onExport = cv?.let { screen ->
                        { ids: List<String> ->
                            if (!shareNotebookPdf(context, screen.canvas, screen.state.layers, ids)) show(uiResources.getString(R.string.toast_edit_failed))
                        }
                    },
                    notebooks = { if (captureOnly) emptyList() else controller.otherNotebooks() },
                    onMoveTo = if (captureOnly) null else ::moveTo,
                    onMoveToNew = if (captureOnly) null else {
                        { ids, name ->
                            guarded {
                                val made = controller.library.createNotebook(name.trim().ifEmpty { uiResources.getString(R.string.untitled_notebook) })
                                moveTo(ids, made.id, made.title)
                            }
                        }
                    },
                    onDelete = { ids ->
                        guarded {
                            controller.deletePages(ids)
                            show(
                                if (ids.size == 1) uiResources.getString(R.string.toast_page_deleted) else uiResources.getString(R.string.ov_pages_deleted, ids.size),
                                uiResources.getString(R.string.undo) to {
                                    runCatching { controller.restorePages(ids) }.onFailure { show(uiResources.getString(R.string.toast_edit_failed)) }
                                    Unit
                                },
                            )
                        }
                    },
                ),
                onDismiss = { showsOverview = false },
            )
        }
        if (notebookSettings) {
            NotebookSettingsDialog(
                controller = controller,
                hasLiveMath = controller.inkTools.isNative,
                openInRead = cv?.canvas?.let { c -> c.openInRead() },
                onOpenInRead = { read -> cv?.canvas?.setOpenInRead(read) },
                onChoosePaper = { paper = PaperRequest(forNewPage = false, pageIndex = controller.state.currentIndex, defaults = true) },
                onDismiss = { notebookSettings = false },
            )
        }
        if (mathSettingsOpen) {
            org.inkstead.app.math.MathSettingsSheet(onDone = {
                mathSettingsOpen = false
                controller.refreshLiveMath()
            })
        }
        val history = remember(controller, notebookPath) {
            if (!notebookPath.isNullOrEmpty()) {
                org.inkstead.app.history.PageHistoryBridge.forNotebook(controller.notebookHandle, controller.library, notebookPath)
            } else {
                controller.versionHistory
            }
        }
        if (showsHistory && history != null) {
            org.inkstead.app.history.VersionHistoryDialog(
                source = history,
                onRestored = { version ->
                    showsHistory = false
                    guarded { controller.pageRestored(version.part.pageId) }
                },
                onClose = { showsHistory = false },
                onCopied = { copy ->
                    showsHistory = false
                    repository?.changed()
                    show(uiResources.getString(R.string.history_copied_toast, copy.name))
                    onOpenLink(org.inkstead.app.ink.LinkTarget(kind = "page", path = copy.path))
                },
            )
        }
        val askOnPhone = org.inkstead.app.ui.currentWidthClass().isCompact
        if (askOnPhone && viewsOpen && noteViews != null) {
            org.inkstead.app.ai.NoteViewsPanel(
                noteViews,
                sheet = true,
                onClose = { viewsOpen = false },
                pageInView = { controller.state.currentPage.id },
                onCopied = ::viewCopied,
                onOpenSource = ::openViewSource,
                show = { t, a -> show(t, a) },
                onMakeCards = if (aiSheets.makesCards) { v -> makeCardsFromThisNote(v) } else null,
                onListen = { md, name ->
                    // On a phone one sheet at a time: the Views sheet closes for Listen.
                    viewsOpen = false
                    listen = listenModel(md, name)
                },
            )
        }
        selectionAsk?.let { ask ->
            org.inkstead.app.ai.AskSelectionCard(
                ask,
                onClose = {
                    ask.stop()
                    selectionAsk = null
                },
                // Put on page (S4): a blue sticky note with the answer beside the selection, with Undo.
                onPutOnPage = { text ->
                    val (x, y) = askAnswerAt ?: (72f to 72f)
                    val note = cv?.canvas?.addAnswerNote(x, y, text)
                    selectionAsk = null
                    if (note != null) {
                        show(
                            uiResources.getString(if (askOnPhone) R.string.ai_answer_on_page_phone else R.string.ai_answer_on_page_tablet),
                            uiResources.getString(R.string.undo) to { controller.undo(); Unit },
                        )
                    } else {
                        show(uiResources.getString(R.string.toast_edit_failed))
                    }
                },
                onContinue = {
                    selectionAsk = null
                    aiSheets.continueAsk(ask)
                },
            )
        }
        org.inkstead.app.selection.SelectionToolsHost(selectionTool, onDone = { selectionTool = null }, onMessage = { show(it) })
        convertToText?.let { req ->
            ConvertToTextDialog(
                request = req,
                repository = repository,
                onDismiss = { convertToText = null },
                onReplaceWithTextBox = { text ->
                    convertToText = null
                    val canvasPage = controller.canvasPage
                    if (canvasPage == null) {
                        show(uiResources.getString(R.string.transcript_no_canvas))
                    } else {
                        guarded {
                            val obj = canvasPage.addObject(ConvertToTextLogic.textBoxJson(text, req.bounds))
                            controller.applyChange(org.inkstead.app.ink.PageChange(emptyList(), emptyList(), addedObjects = listOf(obj)))
                            controller.deleteSelection()
                            show(uiResources.getString(R.string.cv_replaced_with_text_box))
                        }
                    }
                },
                onInsertIntoNote = { text, notePath, newTitle ->
                    convertToText = null
                    val repo = repository
                    if (repo == null) {
                        show(uiResources.getString(R.string.toast_action_failed))
                    } else {
                        askScope.launch {
                            val ok = runCatching {
                                repo.io {
                                    val targetPath = notePath ?: createNote("", newTitle.ifBlank { uiResources.getString(R.string.untitled_note) }).path
                                    val note = openNote(targetPath)
                                    note.setText(ConvertToTextLogic.appendToNoteText(note.text(), text))
                                    note.save()
                                }
                            }.isSuccess
                            if (ok) {
                                repo.changed()
                                show(uiResources.getString(R.string.cv_inserted_into_note))
                            } else {
                                show(uiResources.getString(R.string.toast_action_failed))
                            }
                        }
                    }
                },
            )
        }
        listen?.let { model -> org.inkstead.app.listen.ListenPanel(model) { listen = null } }
        askRecording?.let { ask ->
            org.inkstead.app.ai.AskRecordingPanel(ask, onClose = { askRecording = null }, onPlay = { ms ->
                askRecording = null
                audio?.play(org.inkstead.app.audio.AudioHit("", ask.recordingId, ms, ms))
            })
        }
        // #873: on a phone (or while reading) the side panel is a sheet.
        noteSide?.takeIf { org.inkstead.app.ui.currentWidthClass().isCompact || reading }?.let { side ->
            org.inkstead.app.study.NoteSidePanel(side, beside = false, onClose = { noteSide = null })
        }
        org.inkstead.app.ai.AiSheetsHost(aiSheets, onOpen = { p ->
            // A page of this notebook opens here; anything else goes to the app.
            val target = org.inkstead.app.ai.AiLogic.linkOf(p)
            val here = target.kind == "page" && target.path == controller.notebookPath
            if (here) target.pageId?.let { id -> guarded { controller.goToPageId(id) } } else onOpenLink(target)
        })
    }
}

@Composable
private fun TitleBar(
    boardContext: (@Composable () -> Unit)? = null,
    boardMinimap: Pair<Boolean, () -> Unit>? = null,
    state: EditorState,
    compact: Boolean,
    panelOpen: Boolean,
    onBack: () -> Unit,
    onTogglePanel: () -> Unit,
    onOverview: () -> Unit,
    /** Draw with finger (#195): whether one finger draws, and the switch; after redo on a tablet. */
    fingerDrawing: Pair<Boolean, () -> Unit>? = null,
    onUndo: () -> Unit,
    onRedo: () -> Unit,
    onToggleBookmark: () -> Unit,
    onAddPage: () -> Unit,
    /** Flow 10: Scan pages into this notebook; null where scanning is not available. */
    onScan: (() -> Unit)? = null,
    onChangePaper: () -> Unit,
    onDuplicatePage: () -> Unit,
    onDeletePage: () -> Unit,
    /** "Recognize this page" (UI-20 item 8): asked when the menu opens, so it follows the ink. */
    canRecognizePage: () -> Boolean = { false },
    onRecognizePage: () -> Unit = {},
    keyNav: KeyNavigation = remember { KeyNavigation() },
    /** The M4 buttons (read mode, guides, insert, today), before undo. */
    canvasActions: (@Composable () -> Unit)? = null,
    /** "Lasso picks cards" (flow 6), before undo on a tablet. */
    cardsButton: (@Composable () -> Unit)? = null,
    /** More's extra rows for the page (a planner's calendar); they get a function that closes the menu. */
    pageItems: (@Composable (() -> Unit) -> Unit)? = null,
    /** More's extra rows for how you work: audio, AI and, on a phone, the study rows. */
    workItems: (@Composable (() -> Unit) -> Unit)? = null,
    /** More's extra rows for the notebook: version history, Lock now. */
    notebookItems: (@Composable (() -> Unit) -> Unit)? = null,
    /** Read mode, in a notebook with the canvas. */
    onReadMode: (() -> Unit)? = null,
    onReplay: (() -> Unit)? = null,
    onOpenSideBySide: (() -> Unit)? = null,
    /** The recording capsule (M5, A3), before undo. */
    recordCapsule: (@Composable () -> Unit)? = null,
    /** The microphone button (M5), after redo. */
    micButton: (@Composable () -> Unit)? = null,
    /** The insert group after redo (flow 2, Writing): text box, shapes, image and the microphone. */
    insertGroup: (@Composable () -> Unit)? = null,
    /** Starts a recording from More on a phone, where the microphone is not in the bar (M9). */
    onRecord: (() -> Unit)? = null,
    /** Whether this notebook is recording; on a phone the capsule then stands in for the microphone. */
    recordingHere: Boolean = false,
    /** The transcript button beside the microphone (flow 5); null when there is nothing to transcribe. */
    transcriptButton: (@Composable () -> Unit)? = null,
    /** "Views" (flow 14): the note's views; null while AI or note views are off. */
    viewsButton: (@Composable () -> Unit)? = null,
    /** "Audio" (flow 5): the recordings in this notebook; null while it has none. */
    audioButton: (@Composable () -> Unit)? = null,
    /** Notebook info (flow 2): the i in the bar and the first entry of More. */
    infoOpen: Boolean = false,
    onInfo: (() -> Unit)? = null,
    /** Share: the notebook as a PDF to the share sheet; null without the canvas's PDF export. */
    onShare: (() -> Unit)? = null,
    /** Find in notebook, through the handwriting and text search of flow 5; null without it. */
    onFind: (() -> Unit)? = null,
    /** Export as PDF with its choices; null without the canvas. */
    onExport: (() -> Unit)? = null,
    /** Export only the current page as PDF (Flow 13: Share menu). */
    onExportThisPage: (() -> Unit)? = null,
    /** Copy an inkstead:// link to this notebook (Flow 13: Share menu). */
    onCopyLink: (() -> Unit)? = null,
    /** More → Notebook settings: paper for new pages, reading direction, live math (flow 2). */
    onNotebookSettings: (() -> Unit)? = null,
    /** Whether the find bar is open: the Find button beside the transcript is pressed (flow 5, Main). */
    findOpen: Boolean = false,
    /** Read mode (`e2_read`): a "Read only" chip, Find and Share; the writing buttons are away. */
    readOnly: Boolean = false,
    /** The Lumen Material app bar leaves the inspector in More. */
    lumen: Boolean = false,
    folder: String = "",
    onInspector: (() -> Unit)? = null,
) {
    androidx.compose.runtime.SideEffect { EditorCompositions.titleBar++ }
    val ink = LocalInkColors.current
    var more by remember { mutableStateOf(false) }
    // A phone has no room between the buttons; the title keeps what is left (M9).
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(if (compact || lumen) 0.dp else 6.dp),
        modifier = Modifier
            .fillMaxWidth()
            // Grow for large text so the title never runs into its context line.
            .heightIn(min = if (lumen) 64.dp else 60.dp)
            .then(if (boardContext == null) Modifier.background(ink.surface) else Modifier)
            .padding(horizontal = if (compact || lumen) Spacing.s1 else Spacing.s3)
            .guardActivationKeys(keyNav),
    ) {
        BarButton(if (lumen) R.drawable.ic_lumen_nb_back else R.drawable.ic_back, R.string.editor_back, onClick = onBack, tag = "notebookBack")
        if (!lumen) {
            BarButton(R.drawable.ic_sidebar, R.string.editor_pages_panel, pressed = panelOpen, onClick = onTogglePanel, tag = "togglePanel")
        }
        // The page count stays under the title. Lumen includes the enclosing folder when present.
        val title = if (lumen) Modifier.testTag("lumen.title").padding(horizontal = 8.dp, vertical = 2.dp)
            else Modifier.padding(start = 4.dp, top = 2.dp, bottom = 2.dp)
        Column(Modifier.weight(1f).then(title)) {
            Text(
                state.notebookTitle,
                style = if (lumen) MaterialTheme.typography.titleMedium.copy(fontSize = 20.sp, lineHeight = 26.sp) else MaterialTheme.typography.titleLarge,
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.testTag("notebookTitle"),
            )
            if (boardContext != null) boardContext() else {
                val context = stringResource(R.string.editor_context, state.currentIndex + 1, state.pages.size)
                Text(
                    if (folder.isBlank()) context else "$folder · $context",
                    style = if (lumen) MaterialTheme.typography.bodySmall.copy(fontSize = 13.sp, lineHeight = 17.sp) else MaterialTheme.typography.labelMedium,
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                    modifier = Modifier.testTag("pageContext"),
                )
            }
        }
        recordCapsule?.invoke()
        if (readOnly) {
            // `e2_read`: the bar stays, with "Read only", Find and Share (Ali 2026-11-26, A5).
            Text(
                stringResource(R.string.read_only_chip),
                style = MaterialTheme.typography.labelLarge,
                color = ink.onSurface,
                modifier = Modifier
                    .background(ink.surfaceSunken, RoundedCornerShape(8.dp))
                    .padding(horizontal = 12.dp, vertical = 6.dp)
                    .testTag("readOnlyChip"),
            )
            onFind?.let { BarButton(R.drawable.ic_search, R.string.find_in_notebook, pressed = findOpen, tag = "readFind", onClick = it) }
        } else if (lumen && boardContext != null) {
            // Lumen Whiteboard top bar (Tablet-Whiteboard / Phone-Whiteboard boards): no Notebook Pages/Bookmark/Mic buttons.
            BarButton(R.drawable.ic_undo, R.string.undo, enabled = state.canUndo, onClick = onUndo, tag = "undo")
            if (!compact) {
                BarButton(R.drawable.ic_redo, R.string.redo, enabled = state.canRedo, onClick = onRedo, tag = "redo")
                BarDivider()
                boardMinimap?.let { (shown, toggle) ->
                    BarButton(R.drawable.ic_lumen_map, R.string.cv_minimap, pressed = shown, tag = "whiteboard.minimap", onClick = toggle)
                }
            }
        } else if (lumen) {
            BarButton(R.drawable.ic_undo, R.string.undo, enabled = state.canUndo, onClick = onUndo, tag = "undo")
            if (!compact) {
                BarButton(R.drawable.ic_redo, R.string.redo, enabled = state.canRedo, onClick = onRedo, tag = "redo")
                BarDivider()
                BarButton(R.drawable.ic_sidebar, R.string.editor_pages_panel, pressed = panelOpen, onClick = onTogglePanel, tag = "togglePanel")
                onFind?.let { BarButton(R.drawable.ic_search, R.string.find_in_notebook, pressed = findOpen, tag = "editor.find", onClick = it) }
                val marked = state.currentPage.bookmarked
                BarButton(
                    if (marked) R.drawable.ic_bookmark_filled else R.drawable.ic_bookmark,
                    if (marked) R.string.remove_bookmark else R.string.bookmark_page,
                    pressed = marked, tag = "editor.bookmark", onClick = onToggleBookmark,
                )
            }
            if (!recordingHere && onRecord != null) BarButton(R.drawable.ic_mic, R.string.audio_record, tag = "record", onClick = onRecord)
        } else {
            canvasActions?.invoke()
            if (!compact) cardsButton?.invoke()
            // `e2-write`: Draw with finger, | Undo Redo |, Text, Shapes, Image and Record, | Share and More.
            // Find, Info and the transcript are in More (#252).
            if (!compact) fingerDrawing?.let { (on, toggle) ->
                BarButton(R.drawable.ic_hand, R.string.settings_draw_finger, pressed = on, tag = "editor.fingerDrawing", onClick = toggle)
                BarDivider()
            }
            BarButton(R.drawable.ic_undo, R.string.undo, enabled = state.canUndo, onClick = onUndo, tag = "undo")
            BarButton(R.drawable.ic_redo, R.string.redo, enabled = state.canRedo, onClick = onRedo, tag = "redo")
            if (insertGroup != null && !compact) {
                BarDivider()
                insertGroup()
            } else if (micButton != null && !compact) {
                BarDivider()
                micButton()
            }
            // Audio and Transcript sit in the bar while the notebook has audio (flow 2, flow 5); on a phone they are in More.
            if (!compact) {
                audioButton?.invoke()
                transcriptButton?.invoke()
            }
            viewsButton?.invoke()
        }
        if (!compact) {
            if (!lumen) BarDivider()
            onShare?.let { BarButton(if (lumen) R.drawable.ic_lumen_share else R.drawable.ic_share, R.string.nb_share, tag = "shareNotebook", onClick = it) }
        }
        Box {
            BarButton(if (lumen) R.drawable.ic_lumen_more_vert else R.drawable.ic_more, R.string.more, pressed = more, onClick = { more = true }, tag = "more")
            val close = { more = false }
            val context = LocalContext.current
            // The note's More (#174, flow 2 `e2-more`, `e2-phone-more`): the page, how you work,
            // the notebook, and Delete page last.
            val page = buildList<@Composable () -> Unit> {
                // The inspector lives here on both sizes. A phone also moves Redo and Pages here.
                if (lumen) {
                    if (compact) add { MoreItem(R.drawable.ic_redo, stringResource(R.string.redo), "moreRedo", close, enabled = state.canRedo, onClick = onRedo) }
                    onInspector?.let { open -> add { MoreItem(R.drawable.ic_sliders, stringResource(R.string.lumen_nb_inspector), "moreInspector", close, onClick = open) } }
                    if (compact) add { MoreItem(R.drawable.ic_sidebar, stringResource(R.string.editor_pages_panel), "morePagesPanel", close, onClick = onTogglePanel) }
                }
                onFind?.let { find -> add { MoreItem(R.drawable.ic_search, stringResource(R.string.find_in_notebook), "findInNotebook", close, shortcut = "Ctrl+F", onClick = find) } }
                add {
                    MoreItem(
                        R.drawable.ic_bookmark,
                        stringResource(if (state.currentPage.bookmarked) R.string.remove_bookmark else R.string.bookmark_page),
                        "bookmark", close, onClick = onToggleBookmark,
                    )
                }
                add { MoreItem(R.drawable.ic_plus, stringResource(R.string.add_page), "addPage", close, onClick = onAddPage) }
                add { MoreItem(R.drawable.ic_grid, stringResource(R.string.more_page_overview), "pageOverview", close, onClick = onOverview) }
                add { MoreItem(R.drawable.ic_paper, stringResource(R.string.more_change_paper), "changePaper", close, onClick = onChangePaper) }
                // UI-20 item 8: the same as the page's TalkBack action, for everyone.
                if (canRecognizePage()) add { MoreItem(R.drawable.ic_text, stringResource(R.string.a11y_recognize_page), "recognizePage", close, onClick = onRecognizePage) }
                pageItems?.let { items -> add { items(close) } }
            }
            val work = buildList<@Composable () -> Unit> {
                if (lumen && !readOnly) {
                    canvasActions?.let { actions -> add { actions() } }
                    if (!compact) {
                        cardsButton?.let { cards -> add { cards() } }
                        audioButton?.let { audio -> add { audio() } }
                        transcriptButton?.let { transcript -> add { transcript() } }
                    }
                    viewsButton?.let { views -> add { views() } }
                }
                if (!lumen && compact && onRecord != null && !recordingHere) {
                    add { MoreItem(R.drawable.ic_mic, stringResource(R.string.audio_record), "recordFromMore", close, onClick = onRecord) }
                }
                // Between Recordings and Read mode, as `e2-more` has it.
                onReplay?.let { replay -> add { MoreItem(R.drawable.ic_play, stringResource(R.string.replay_strokes), "replayStrokes", close, onClick = replay) } }
                onReadMode?.let { read -> add { MoreItem(R.drawable.ic_cv_read, stringResource(R.string.cv_read_mode), "moreReadMode", close, onClick = read) } }
                workItems?.let { items -> add { items(close) } }
                if (!compact) {
                    // Focus mode and Draw with finger need the tablet (e2-phone-more).
                    add {
                        MoreItem(R.drawable.ic_focus, stringResource(R.string.focus_mode), "editorFocus", close) {
                            org.inkstead.app.study.FocusMode.request(true)
                        }
                    }
                    // After Focus mode, as `e2-more` has it: choose what opens beside this notebook.
                    onOpenSideBySide?.let { beside ->
                        add { MoreItem(R.drawable.ic_kb_columns, stringResource(R.string.more_side_by_side), "openSideBySide", close, onClick = beside) }
                    }
                    fingerDrawing?.let { (on, toggle) ->
                        add { MoreItem(R.drawable.ic_hand, stringResource(R.string.settings_draw_finger), "moreFingerDrawing", close, switch = on, onClick = toggle) }
                    }
                }
            }
            val notebook = buildList<@Composable () -> Unit> {
                onNotebookSettings?.let { settings -> add { MoreItem(R.drawable.ic_settings, stringResource(R.string.notebook_settings), "notebookSettings", close, onClick = settings) } }
                onInfo?.let { info -> add { MoreItem(R.drawable.ic_info, stringResource(R.string.more_info), "moreNotebookInfo", close, onClick = info) } }
                notebookItems?.let { items -> add { items(close) } }
                if (compact) onShare?.let { share -> add { MoreItem(if (lumen) R.drawable.ic_lumen_share else R.drawable.ic_share, stringResource(R.string.nb_share), "moreShare", close, onClick = share) } }
                onCopyLink?.let { copyLink -> add { MoreItem(R.drawable.ic_link, stringResource(R.string.share_copy_link_item), "moreCopyLink", close, onClick = copyLink) } }
                onExportThisPage?.let { exportPage -> add { MoreItem(R.drawable.ic_kb_export, stringResource(R.string.share_export_this_page), "exportThisPage", close, onClick = exportPage) } }
                onExport?.let { export -> add { MoreItem(R.drawable.ic_kb_export, stringResource(R.string.more_export), "exportPdf", close, onClick = export) } }
            }
            val delete: List<@Composable () -> Unit> = listOf {
                // Dimmed on the only page (T5).
                MoreItem(R.drawable.ic_trash, stringResource(R.string.delete_page), "deletePage", close, danger = true, enabled = canDeletePage(state.pages.size), onClick = onDeletePage)
            }
            val wide = LocalConfiguration.current.screenWidthDp >= 700
            NoteMoreMenu(open = more, compact = compact, wide = wide, onDismiss = close, groups = listOf(page, work, notebook, delete).filter { it.isNotEmpty() })
        }
    }
}

@Composable
internal fun BarButton(
    icon: Int,
    label: Int,
    enabled: Boolean = true,
    pressed: Boolean? = null,
    tag: String? = null,
    width: androidx.compose.ui.unit.Dp = 48.dp,
    onClick: () -> Unit,
) {
    // A title bar button (toolbar.json): a toggle where it has an on state ([pressed]), a plain button otherwise.
    val modifier = if (tag != null) Modifier.testTag(tag) else Modifier
    org.inkstead.app.a11y.LargeToolbarLabel(stringResource(label)) {
        if (pressed != null) {
            InkToolbarToggle(painterResource(icon), stringResource(label), pressed, { onClick() }, modifier = modifier, enabled = enabled, width = width)
        } else {
            InkToolbarButton(painterResource(icon), stringResource(label), onClick, modifier = modifier, enabled = enabled, width = width)
        }
    }
}

@Composable
private fun SelectionBar(count: Int, onDelete: () -> Unit, onDone: () -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(20.dp),
        border = BorderStroke(1.dp, ink.outline),
        shadowElevation = 6.dp,
        modifier = Modifier.testTag("selectionBar"),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
            modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
        ) {
            Text(
                stringResource(R.string.selection_count, count),
                style = MaterialTheme.typography.labelLarge,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s2),
            )
            BarDivider()
            InkButton(stringResource(R.string.delete), onDelete, style = InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_trash), modifier = Modifier.testTag("deleteSelection"))
            InkButton(stringResource(R.string.done), onDone, style = InkButtonStyle.Quiet)
        }
    }
}

@Composable
internal fun Toast(text: String, action: Pair<String, () -> Unit>? = null, actionTag: String = "toastAction") {
    Surface(
        color = LocalInkColors.current.onSurface,
        contentColor = LocalInkColors.current.surface,
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier
            .widthIn(max = 480.dp)
            .testTag("toast"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text,
                style = MaterialTheme.typography.bodyMedium,
                modifier = Modifier.padding(start = Spacing.s4, end = if (action == null) Spacing.s4 else Spacing.s2, top = 10.dp, bottom = 10.dp),
            )
            // Material 3 Snackbar: one text action in the inverse primary color, 48 dp high.
            if (action != null) {
                InkButton(action.first, action.second, style = InkButtonStyle.Quiet, modifier = Modifier
                        .heightIn(min = 48.dp)
                        .padding(end = Spacing.s1)
                        .testTag(actionTag))
            }
        }
    }
}

/** Toast texts per message, read once per composition from resources. */
internal object MessageTexts {
    fun load(context: Context): Map<EditorMessage, String> = mapOf(
        EditorMessage.Undone to context.getString(R.string.toast_undone),
        EditorMessage.Redone to context.getString(R.string.toast_redone),
        EditorMessage.NothingToUndo to context.getString(R.string.toast_nothing_to_undo),
        EditorMessage.EraserPrecise to context.getString(R.string.toast_eraser_precise),
        EditorMessage.EraserWholeStroke to context.getString(R.string.toast_eraser_whole),
        EditorMessage.PageAdded to context.getString(R.string.toast_page_added),
        EditorMessage.PageDeleted to context.getString(R.string.toast_page_deleted),
        EditorMessage.Bookmarked to context.getString(R.string.toast_bookmarked),
        EditorMessage.BookmarkRemoved to context.getString(R.string.toast_bookmark_removed),
        EditorMessage.SaveFailed to context.getString(R.string.toast_save_failed),
        EditorMessage.PageLocked to context.getString(R.string.cv_notice_page_locked),
        EditorMessage.LayerLocked to context.getString(R.string.cv_notice_layer_locked),
        EditorMessage.Scribbled to context.getString(R.string.cv_notice_scribbled),
        EditorMessage.LiveMathNoReader to context.getString(R.string.live_math_no_reader),
        EditorMessage.LiveMathOffSum to context.getString(R.string.live_math_off_tip),
        EditorMessage.LiveMathCouldntRead to context.getString(R.string.live_math_couldnt_read),
    )
}

/**
 * "Automatic" pen mode (PEN-04): remembers on this device whether a pen has been used; with the
 * finger, palm and tap settings of Settings.
 */
class PenPrefs(context: Context, private val firstPen: () -> Unit) : InkSurfaceView.InputSettings {
    private val prefs = context.applicationContext.getSharedPreferences("inkstead", Context.MODE_PRIVATE)

    private var seen = prefs.getBoolean(KEY_PEN_SEEN, false)

    override var penSeen: Boolean
        get() = seen
        set(value) {
            seen = value
            prefs.edit().putBoolean(KEY_PEN_SEEN, value).apply()
        }

    override fun onFirstPen() = firstPen()

    // Settings › Pen and handwriting and Gestures and keyboard (flow 8), read at each touch so a
    // change in Settings reaches an open page at once.
    private val settings = org.inkstead.app.ui.AppSettings.prefs(context)

    override val fingerWrites: Boolean
        get() = org.inkstead.app.ui.FingerDrawing.fromStored(settings.getString(org.inkstead.app.ui.AppSettings.KEY_FINGER, null)).writes(seen)

    override val palmRadius: Float
        get() = org.inkstead.app.ui.PalmSize.fromStored(settings.getString(org.inkstead.app.ui.AppSettings.KEY_PALM, null)).radius

    override val twoFingerUndo: Boolean
        get() = settings.getString(org.inkstead.app.ui.AppSettings.KEY_TWO_TAP, null) != org.inkstead.app.ui.TapAction.Nothing.synced

    override val threeFingerRedo: Boolean
        get() = settings.getString(org.inkstead.app.ui.AppSettings.KEY_THREE_TAP, null) != org.inkstead.app.ui.TapAction.Nothing.synced

    override val tapTimeoutMs: Long
        get() = org.inkstead.app.ui.TapTimeout.fromMs(settings.getString(org.inkstead.app.ui.AppSettings.KEY_TAP_TIMEOUT, null)?.toIntOrNull()).ms.toLong()

    override val strokePrediction: Boolean
        get() = AppSettings.strokePredictionEnabled(settings.getString(AppSettings.KEY_STROKE_PREDICTION, null))
    override val writingHand: org.inkstead.app.ui.WritingHand?
        get() = org.inkstead.app.ui.WritingHand.fromStored(settings.getString(org.inkstead.app.ui.AppSettings.KEY_HAND, null))

    private companion object {
        const val KEY_PEN_SEEN = "penSeen"
    }
}


/**
 * A pop-up over the page (the pen box, the shape panel) on the side away from the writing hand
 * (flow 11, UI-06); in the middle while no hand is set. Sides are physical.
 */
@Composable
private fun AwayFromHand(side: org.inkstead.app.ui.PopoverSide, content: @Composable () -> Unit) {
    if (side == org.inkstead.app.ui.PopoverSide.Center) {
        content()
        return
    }
    Box(
        contentAlignment = if (side == org.inkstead.app.ui.PopoverSide.Left) androidx.compose.ui.AbsoluteAlignment.CenterLeft else androidx.compose.ui.AbsoluteAlignment.CenterRight,
        modifier = Modifier.fillMaxWidth().testTag("awayFromHand"),
    ) { content() }
}

/**
 * Reads [read] in a composition scope of its own, so a value that changes with every frame while
 * the page scrolls or zooms (its transform, the page number) recomposes only [content], not the
 * whole editor around it (#180, #181).
 */
@Composable
private fun <T> FollowPage(read: () -> T, content: @Composable (T) -> Unit) {
    content(read())
}

/**
 * The open page, apart from the rest of the editor's state: a scroll changes it with every page it
 * passes, and only the scopes that show the page read it (NotebookEditorScreen).
 */
internal data class OpenPage(val index: Int, val summary: org.inkstead.app.ink.PageSummary, val canUndo: Boolean, val canRedo: Boolean) {
    companion object {
        fun of(s: EditorState) = OpenPage(s.currentIndex, s.currentPage, s.canUndo, s.canRedo)
    }
}

/** This state with [page] open. */
internal fun EditorState.on(page: OpenPage): EditorState =
    copy(currentIndex = page.index, canUndo = page.canUndo, canRedo = page.canRedo)

/** Whether [next] differs from this state in more than the open page and the saves. */
internal fun EditorState.differsBeyondThePage(next: EditorState): Boolean =
    next.copy(currentIndex = currentIndex, canUndo = canUndo, canRedo = canRedo, savedVersions = savedVersions) != this

/**
 * How many times the editor's scopes have composed: the screen function, the body under its
 * BoxWithConstraints and the title bar. EditorRecompositionTest checks that a stroke and an
 * autosave compose none of them (#182).
 */
internal object EditorCompositions {
    /** The notebook's host in the app (the tab around the editor). */
    @Volatile var host = 0
    @Volatile var screen = 0
    @Volatile var body = 0
    @Volatile var titleBar = 0
}

/** Flow 11: "Write anywhere on the page. It saves as you go." on the first new notebook. */

@Composable
private fun FirstNotebookHint(modifier: Modifier) {
    val ink = LocalInkColors.current
    androidx.compose.material3.Surface(
        color = ink.surfaceRaised,
        shape = androidx.compose.foundation.shape.RoundedCornerShape(20.dp),
        shadowElevation = 3.dp,
        border = androidx.compose.foundation.BorderStroke(1.dp, ink.outline),
        modifier = modifier.padding(horizontal = Spacing.s4).testTag("firstNotebookHint"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = 14.dp, vertical = 9.dp)) {
            Icon(painterResource(R.drawable.ic_kb_pen), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
            Text(
                stringResource(R.string.first_notebook_hint),
                style = MaterialTheme.typography.bodyMedium.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold),
                color = ink.onSurface,
                modifier = Modifier.padding(start = Spacing.s2),
            )
        }
    }
}

/** A short hint above the page while a tool needs one (PEN-33: "Tap the first point to close"). */
@Composable
private fun CanvasHint(text: String, modifier: Modifier, onDone: (() -> Unit)? = null) {
    val ink = LocalInkColors.current
    androidx.compose.material3.Surface(
        color = ink.surfaceRaised,
        shape = androidx.compose.foundation.shape.RoundedCornerShape(20.dp),
        shadowElevation = 3.dp,
        border = androidx.compose.foundation.BorderStroke(1.dp, ink.outline),
        modifier = modifier.padding(horizontal = Spacing.s4),
    ) {
        androidx.compose.foundation.layout.Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text,
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurface,
                modifier = Modifier.padding(horizontal = 14.dp, vertical = 9.dp),
            )
            // `f12_m12_polyline_drawing`: Done ends the shape there (a tap on the first point closes it).
            onDone?.let { InkButton(stringResource(R.string.done), it, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("pointShapeDone")) }
        }
    }
}

/**
 * A contextual tip (flow 11): the dark bubble with an icon, a title and a line, "Got it" and
 * "Turn off tips", pointing at the tool it is about ([anchorX], in root pixels) when known.
 */
@Composable
private fun TipBubble(
    tip: org.inkstead.app.ui.TipId,
    anchorX: Float?,
    onGotIt: () -> Unit,
    onTurnOff: () -> Unit,
    modifier: Modifier,
) {
    val density = androidx.compose.ui.platform.LocalDensity.current
    // The tip (tip.json): the raised container with its edge, its title and line, the accent mark.
    val ink = LocalInkColors.current
    val bg = TipTokens.container(ink)
    val fg = TipTokens.text(ink)
    val muted = TipTokens.quietAction(ink)
    val width = 340.dp
    var left by remember { mutableStateOf(0f) }
    var boxWidth by remember { mutableStateOf(0f) }
    val widthPx = with(density) { width.toPx() }
    // The bubble's left edge in the page box, so its arrow sits over the tool.
    val x = if (anchorX == null || boxWidth == 0f) (boxWidth - widthPx) / 2 else (anchorX - left - widthPx / 2).coerceIn(8f, (boxWidth - widthPx - 8f).coerceAtLeast(8f))
    val arrow = if (anchorX == null) widthPx / 2 else (anchorX - left - x).coerceIn(24f, widthPx - 24f)
    val title = stringResource(if (tip == org.inkstead.app.ui.TipId.LassoDrag) R.string.tip_lasso_title else R.string.tip_undo_title)
    val line = stringResource(if (tip == org.inkstead.app.ui.TipId.LassoDrag) R.string.tip_lasso_line else R.string.tip_undo_line)
    Box(
        Modifier
            .fillMaxWidth()
            .then(modifier)
            .onGloballyPositioned { left = it.boundsInRoot().left; boxWidth = it.size.width.toFloat() },
    ) {
        Column(
            Modifier
                .offset { androidx.compose.ui.unit.IntOffset(x.toInt(), 0) }
                .width(width)
                .semantics(mergeDescendants = false) { liveRegion = androidx.compose.ui.semantics.LiveRegionMode.Polite }
                .testTag("tip-${tip.stored}"),
        ) {
            androidx.compose.material3.Surface(color = bg, shape = androidx.compose.foundation.shape.RoundedCornerShape(16.dp), border = androidx.compose.foundation.BorderStroke(1.dp, TipTokens.edge(ink)), shadowElevation = 8.dp) {
                Column(Modifier.padding(start = 14.dp, end = 8.dp, top = 12.dp, bottom = 10.dp)) {
                    Row(verticalAlignment = Alignment.Top) {
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = Modifier.size(32.dp).background(ink.accentContainer, androidx.compose.foundation.shape.RoundedCornerShape(9.dp)),
                        ) {
                            Icon(
                                painterResource(if (tip == org.inkstead.app.ui.TipId.LassoDrag) R.drawable.ic_lasso else R.drawable.ic_undo),
                                contentDescription = null,
                                tint = TipTokens.label(ink),
                                modifier = Modifier.size(18.dp),
                            )
                        }
                        Column(Modifier.weight(1f).padding(start = Spacing.s3, end = Spacing.s1)) {
                            Text(title, style = MaterialTheme.typography.titleSmall.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), color = fg)
                            Text(line, style = MaterialTheme.typography.bodySmall, color = muted, modifier = Modifier.padding(top = 2.dp))
                        }
                        InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.tip_dismiss), onGotIt, modifier = Modifier.testTag("tipClose"), tint = muted, iconModifier = Modifier.size(16.dp))
                    }
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = Spacing.s2)) {
                        InkButton(stringResource(R.string.tip_got_it), onGotIt, modifier = Modifier.testTag("tipGotIt"))
                        Spacer(Modifier.weight(1f))
                        InkButton(stringResource(R.string.tip_turn_off), onTurnOff, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("tipTurnOff"))
                    }
                }
            }
            // The arrow down to the tool.
            androidx.compose.foundation.Canvas(Modifier.fillMaxWidth().height(9.dp)) {
                val path = androidx.compose.ui.graphics.Path().apply {
                    moveTo(arrow - 9.dp.toPx(), 0f)
                    lineTo(arrow + 9.dp.toPx(), 0f)
                    lineTo(arrow, size.height)
                    close()
                }
                drawPath(path, bg)
            }
        }
    }
}

/** A phone-sized window (under 600 dp at its smallest), for messages that name the device. */
private fun compactWindow(context: Context): Boolean = context.resources.configuration.smallestScreenWidthDp < 600
