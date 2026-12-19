// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.inkstead.app.lumen.shell.LumenRailFrame
import org.inkstead.app.lumen.shell.LumenRailSync
import android.graphics.BitmapFactory
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterExitState
import androidx.compose.animation.core.animateFloat
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.focus.focusProperties
import androidx.compose.foundation.focusGroup
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkEdge
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkOpenHost
import org.inkstead.app.design.InkOpenTransition
import org.inkstead.app.design.LocalInkOpen
import org.inkstead.app.design.inkScreenTransform
import org.inkstead.app.workspace.findActivity
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkSlideIn
import org.inkstead.app.design.inkSlideOut
import org.inkstead.app.design.InkLoader
import org.inkstead.app.document.DocFiles
import org.inkstead.app.document.DocKind
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.SortOrder
import org.inkstead.app.lumen.shell.LumenFrame
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.NotebookEditorScreen
import org.inkstead.app.library.Handoff
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.SyncText
import org.inkstead.app.library.SyncedSettings
import org.inkstead.app.markdown.MarkdownEditorScreen
import org.inkstead.app.markdown.NoteNavigation
import org.inkstead.app.reader.EpubReaderScreen
import org.inkstead.app.reader.PdfReaderScreen
import org.inkstead.app.reader.PendingShare
import org.inkstead.app.reader.ReaderMessage
import org.inkstead.app.reader.WebClipper
import org.inkstead.app.study.StudyTimerOverlay
import org.inkstead.app.ui.sync.HandoffBanner
import org.inkstead.app.ui.sync.PairingRequestDialog
import org.inkstead.app.ui.sync.SyncPage
import org.inkstead.app.ui.sync.SyncSettingsScreen
import org.inkstead.app.ui.sync.rememberNow
import org.inkstead.inkdesign.InkIconButton

/** Whether this process already logged its cold start. */
internal object StartupTrace {
    @Volatile
    var reported = false

    /** Open at startup was followed once in this process (flow 8). */
    @Volatile
    var planned = false
}

/**
 * Picks the layout from the window size class and shows the app frame, under the open notebook
 * transition. It sits above the loading screen, so the picture of a theme switch covers the new
 * window from its first frame (the switch starts the activity again).
 */
@Composable
fun InksteadApp() {
    InkOpenHost(remember { InkOpenTransition() }, LocalInkColors.current.page) { InksteadAppBody() }
}

@Composable
private fun InksteadAppBody() {
    val context = LocalContext.current
    // Loading the core and opening the library happen off the main thread; until they are done
    // the app shows a quiet loading screen, never an error (C8).
    // Always handed over by the effect, never read in composition straight from
    // sharedOrNull(): the start thread may make the repository while a composition runs, and
    // state made after that composition's snapshot cannot be read in it.
    val made by produceState<InkRepository?>(null) {
        val ready = InkRepository.sharedOrNull()
        if (ready != null) {
            value = ready
        } else {
            val t0 = android.os.SystemClock.elapsedRealtime()
            value = withContext(Dispatchers.IO) { InkRepository.shared(context) }
            android.util.Log.i("InksteadPerf", "core load ms=${android.os.SystemClock.elapsedRealtime() - t0}")
        }
    }
    val repository = made
    val scope = rememberCoroutineScope()
    if (repository != null) {
        LaunchedEffect(repository) {
            // Pause, resume and the network monitor follow the process, not this activity.
            org.inkstead.app.sync.AppSync.attach(context, repository)
            repository.start()
        }
    }
    when {
        repository == null || (!repository.ready && !repository.openFailed) -> StartupScreen()
        !repository.ready -> StartupScreen(onRetry = { scope.launch { repository.start() } })
        else -> {
            // The Lumen shell gives a medium window the rail (DS-Navigation); without it the bar, as before.
            val layout = if (LocalAppSettings.current?.lumen?.shell == true) {
                org.inkstead.app.lumen.shell.LumenShell.appLayout(currentWidthClass())
            } else {
                AppLayout.from(currentWindowAdaptiveInfo().windowSizeClass)
            }
            // M7: the study timer over every screen, and focus mode (LRN-09, LRN-10).
            LaunchedEffect(repository) { org.inkstead.app.study.StudyTimer.attach(context, repository) }
            // AUD-25: questions asked during a recording whose transcript was made while the app was away.
            LaunchedEffect(repository) {
                org.inkstead.app.ai.PendingRecordingQuestions.init(context)
                kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                    runCatching {
                        org.inkstead.app.ai.PendingRecordingQuestions.flush(org.inkstead.app.ai.AiBridge.support?.service(repository.library)) { path ->
                            runCatching { repository.library.item(path) }.isSuccess
                        }
                    }
                }
            }
            val lifecycle = androidx.lifecycle.compose.LocalLifecycleOwner.current.lifecycle
            DisposableEffect(lifecycle) {
                // Phases that ended while the app was away are settled when it comes back.
                val observer = androidx.lifecycle.LifecycleEventObserver { _, event ->
                    if (event == androidx.lifecycle.Lifecycle.Event.ON_RESUME) org.inkstead.app.study.StudyTimer.refresh()
                }
                lifecycle.addObserver(observer)
                onDispose { lifecycle.removeObserver(observer) }
            }
            org.inkstead.app.study.FocusModeHost()
            // Back leaves focus mode, unless a screen has its own use for it first.
            androidx.activity.compose.BackHandler(enabled = org.inkstead.app.study.FocusMode.active) {
                org.inkstead.app.study.FocusMode.request(false)
            }
            // UI-15: the first run, once per device, before the library shows.
            val settings = LocalAppSettings.current
            if (settings != null && !settings.onboardingCompleted) {
                FirstRun(
                    folderOffered = org.inkstead.app.cloudfolder.CloudFolderSync.available,
                    onSync = { pick ->
                        settings.updateOnboardingCompleted(true)
                        settings.updateReadyCard(true)
                        SettingsRequests.openPage(org.inkstead.app.library.SyncChoice.encode(pick))
                    },
                ) { end ->
                    settings.updateOnboardingCompleted(true)
                    when (end) {
                        FirstRunEnd.Folder -> SettingsRequests.openPage(SettingsRequests.LOCATION)
                        FirstRunEnd.Pair -> SettingsRequests.openPage(org.inkstead.app.ui.sync.SyncPage.Join.name)
                        FirstRunEnd.Sync -> {
                            settings.updateReadyCard(true)
                            SettingsRequests.openPage(org.inkstead.app.ui.sync.SyncPage.Main.name)
                        }
                        FirstRunEnd.Library -> settings.updateReadyCard(true)
                    }
                }
                return
            }
            CompositionLocalProvider(LocalInkRepository provides repository) {
                Box(Modifier.fillMaxSize()) {
                    AppFrame(layout = layout, coreVersion = { CoreBridge.version })
                    // Flow 7, Options: "Tell me when sync stops".
                    org.inkstead.app.ui.sync.SyncStopWatcher(repository)
                    StudyTimerOverlay()
                    // The way out of focus mode, over the library and the editors (LRN-10 step 6).
                    if (org.inkstead.app.study.FocusMode.active) {
                        org.inkstead.app.study.LeaveFocusButton(Modifier.align(Alignment.TopCenter).padding(top = InkTokens.Spacing.s3))
                    }
                }
            }
        }
    }
}

/**
 * What the app shows while the library opens: the plain background, and a spinner only when
 * opening takes a while. With [onRetry] the library could not be opened, also after retrying.
 */
@Composable
internal fun StartupScreen(onRetry: (() -> Unit)? = null) {
    val ink = LocalInkColors.current
    var slow by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        kotlinx.coroutines.delay(STARTUP_SPINNER_MS)
        slow = true
    }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier.fillMaxSize().background(ink.surface).testTag("startup"),
    ) {
        if (onRetry != null) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(stringResource(R.string.library_error), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
                androidx.compose.material3.TextButton(onClick = onRetry) { Text(stringResource(R.string.library_retry)) }
            }
        } else if (slow) {
            InkLoader(outline = ink.accent, door = InkTokens.Ink.hlYellow)
        }
    }
}

/** The loading screen stays empty this long; waits under a second show nothing (design/motion.md, rule 5). */
private const val STARTUP_SPINNER_MS = 1000L

/**
 * The shared frame: a permanent sidebar on tablets, a drawer and a bottom bar on phones, the
 * editors full screen over either, and Settings. [coreVersion] is read only when Settings opens.
 */
@Composable
fun AppFrame(layout: AppLayout, coreVersion: () -> CoreBridge.Version) {
    val repository = LocalInkRepository.current ?: remember { InkRepository.inMemory() }
    // M8: encrypted notes (SYN-23). The flows run in this scope, which outlives the item menus.
    val encryptionScope = rememberCoroutineScope()
    val encryption = remember(repository) {
        org.inkstead.app.encryption.EncryptionModels.of(repository)?.let { org.inkstead.app.encryption.EncryptionActions(it, encryptionScope) }
    }
    // M8: shared libraries, invites and presence (SYN-24 to SYN-26).
    val collab = remember { org.inkstead.app.collab.CollabBridge.support?.let { org.inkstead.app.collab.CollabActions(it) } }
    // M9: folder colors and symbols, notebook covers, pins.
    val looks = org.inkstead.app.looks.rememberLooks(repository, encryptionScope)
    // A half-open foldable's hinge: bars across it take their compact form, floating ones move clear (InkFold.kt).
    val folds = currentWindowAdaptiveInfo().windowPosture.hingeList.filter { it.isSeparating || it.isOccluding }.map { it.bounds }
    androidx.compose.runtime.CompositionLocalProvider(
        org.inkstead.inkdesign.LocalFolds provides folds,
        org.inkstead.app.encryption.LocalEncryption provides encryption,
        org.inkstead.app.collab.LocalCollab provides collab,
        org.inkstead.app.looks.LocalLooks provides looks,
    ) {
        AppFrameBody(layout, coreVersion, repository, encryption)
        encryption?.let { org.inkstead.app.encryption.EncryptionDialogs(it) }
        looks?.let { org.inkstead.app.looks.LooksDialogs(it) }
        // An export that waited for the unlock, whatever is open.
        WaitingExportHost()
    }
}

@Composable
private fun AppFrameBody(
    layout: AppLayout,
    coreVersion: () -> CoreBridge.Version,
    repository: InkRepository,
    encryption: org.inkstead.app.encryption.EncryptionActions?,
) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val settings = LocalAppSettings.current ?: remember { AppSettings.inMemory() }
    val scope = rememberCoroutineScope()
    val snackbar = remember { SnackbarHostState() }
    // A message from a note that closed (flow 3: "“Lab 4” moved to Trash" with Undo).
    // Watched, not keyed on: taking it clears it, and a key change would cancel the toast it just started.
    LaunchedEffect(Unit) {
        androidx.compose.runtime.snapshotFlow { org.inkstead.app.markdown.AppNotices.pending.value }.collect {
            val n = org.inkstead.app.markdown.AppNotices.take() ?: return@collect
            launch {
                val r = snackbar.showSnackbar(n.text, actionLabel = n.actionLabel, duration = androidx.compose.material3.SnackbarDuration.Long)
                if (r == androidx.compose.material3.SnackbarResult.ActionPerformed) n.action?.invoke()
            }
        }
    }
    // Flow 1: unpinning says so on the frame's snackbar, with Undo.
    val looksForSnackbar = org.inkstead.app.looks.LocalLooks.current
    androidx.compose.runtime.SideEffect { looksForSnackbar?.snackbar = snackbar }
    // The top of the library: the Notes home on a phone (#255), All notes beside the sidebar.
    val rootPlace = if (layout == AppLayout.BottomBar) Place.Home else Place.AllNotes
    var placeCode by rememberSaveable { mutableStateOf(rootPlace.encode()) }
    // M9: the open tabs, over the library where the single editor was.
    val windowPath = remember { org.inkstead.app.workspace.WorkspaceWindow.pathOf(context) }
    val workspace = remember(repository) {
        org.inkstead.app.workspace.WorkspaceState({ org.inkstead.app.workspace.WorkspaceBridge.store(repository.library) }, scope, persistent = windowPath == null)
    }
    var showSettings by rememberSaveable { mutableStateOf(false) }
    // Flow 8: the daily study reminder follows the setting, also when another device changed it.
    LaunchedEffect(settings.studyReminder) {
        org.inkstead.app.study.StudyReminder.schedule(context.applicationContext, settings.studyReminder)
    }
    // A sheet elsewhere in the app asked for Settings, such as the transcript waiting for a model.
    LaunchedEffect(SettingsRequests.pending) {
        if (SettingsRequests.pending) {
            showSettings = true
            SettingsRequests.consume()
        }
    }
    // Settings › Sync and devices: null when closed, else the page; "add" opens Add a device.
    var syncCode by rememberSaveable { mutableStateOf<String?>(null) }
    // Settings › Library location (M8).
    var showLocation by rememberSaveable { mutableStateOf(false) }
    // The page the first run ended with (UI-15).
    LaunchedEffect(SettingsRequests.page) {
        val page = SettingsRequests.page ?: return@LaunchedEffect
        SettingsRequests.consumePage()
        when (page) {
            SettingsRequests.LOCATION -> showLocation = true
            SettingsRequests.TRASH -> {
                showSettings = false
                workspace.shown = false
                placeCode = Place.Trash.encode()
            }
            else -> syncCode = page
        }
    }
    // Settings › Backup (M8).
    var showBackup by rememberSaveable { mutableStateOf(false) }
    // Settings › Encrypted notes (M8).
    var showEncryption by rememberSaveable { mutableStateOf(false) }
    // Settings › App lock (M9).
    var showAppLock by rememberSaveable { mutableStateOf(false) }
    var handoffDismissedAt by rememberSaveable { mutableStateOf(0L) }
    val collab = org.inkstead.app.collab.LocalCollab.current
    var showSwitcher by remember { mutableStateOf(false) }
    // More › Open side by side (flow 2 `e2-narrow`): the switcher picks what opens beside this path.
    var besideFrom by remember { mutableStateOf<String?>(null) }
    var preview by remember { mutableStateOf<LibraryItem?>(null) }
    val search = rememberSearchState()
    // The Notes home is a phone screen; a window grown to the sidebar layout shows All notes.
    val place = Place.decode(placeCode).let { if (it == Place.Home && layout != AppLayout.BottomBar) Place.AllNotes else it }
    val docShown = workspace.shown
    val dark = when (settings.theme) {
        ThemeChoice.System -> isSystemInDarkTheme()
        ThemeChoice.Light, ThemeChoice.Paper -> false
        ThemeChoice.Dark -> true
    }

    // Purge the trash and bring the index up to date once per process (AppSync), not again for
    // every recreated activity. Sync pauses in the background and resumes, with a rescan of the
    // folder, in front (SYN-02); AppSync does that for the whole app, so a language, theme or
    // rotation change (a new activity) leaves sync running.
    LaunchedEffect(repository) { org.inkstead.app.sync.AppSync.prepareOnce(repository, context.applicationContext) }
    // Flow 5: handwriting is read for search in the background once the library shows and is
    // indexed, the notebooks open in tabs first (HandwritingQueue).
    val indexed = repository.indexStatus?.ready == true
    LaunchedEffect(repository, repository.librarySwitches, indexed) {
        if (indexed) org.inkstead.app.search.HandwritingQueue.start(context, repository, repository.librarySwitches)
    }
    LaunchedEffect(repository.revision) { org.inkstead.app.search.HandwritingQueue.libraryChanged() }
    val openNotebooks = workspace.workspace.let { w ->
        val front = listOfNotNull(w.activeTab, w.splitTab, w.pipTab)
        (front + w.tabs).map { it.path }.distinct().filter { it.endsWith(".ink") }
    }
    LaunchedEffect(openNotebooks) { org.inkstead.app.search.HandwritingQueue.setOpen(openNotebooks) }
    // Flow 11: the first time a long reindex shows in the sidebar, say the library can be used.
    val indexing = repository.indexProgress != null
    LaunchedEffect(indexing) {
        if (!indexing || settings.indexHintShown) return@LaunchedEffect
        settings.markIndexHintShown()
        snackbar.showSnackbar(uiResources.getString(R.string.lib_indexing_hint), withDismissAction = true)
    }
    // Recordings repaired at launch (AUD-01): say which ones.
    val repaired by org.inkstead.app.audio.AudioRecorder.repaired.collectAsState()
    LaunchedEffect(repaired) {
        val list = repaired
        if (list.isEmpty()) return@LaunchedEffect
        org.inkstead.app.audio.AudioRecorder.consumeRepaired()
        val text = if (list.size == 1) {
            uiResources.getString(R.string.audio_repaired_one, list[0].recording.title, list[0].notebookPath.substringAfterLast('/').removeSuffix(".ink"))
        } else {
            uiResources.getString(R.string.audio_repaired_many, list.size)
        }
        snackbar.showSnackbar(text, withDismissAction = true, duration = androidx.compose.material3.SnackbarDuration.Long)
    }
    // Cold start to the library on screen (C8): `adb logcat -s InksteadPerf`, and "Fully drawn"
    // in the ActivityManager log.
    LaunchedEffect(Unit) {
        if (StartupTrace.reported) return@LaunchedEffect
        androidx.compose.runtime.withFrameNanos { }
        StartupTrace.reported = true
        val ms = android.os.SystemClock.uptimeMillis() - android.os.Process.getStartUptimeMillis()
        android.util.Log.i("InksteadPerf", "library visible ms=$ms (since process start)")
        (context as? android.app.Activity)?.reportFullyDrawn()
    }
    // Theme and language follow the synced settings when sync is on (SYN-10).
    DisposableEffect(settings, repository) {
        settings.syncWriter = { key, value -> repository.setSetting(key, value) }
        onDispose { settings.syncWriter = null }
    }
    val syncOn = repository.syncStatus.isOn
    // TalkBack hears when sync goes offline, needs attention, or recovers (UI-20).
    org.inkstead.app.a11y.SyncAnnouncements(repository.syncStatus)
    LaunchedEffect(repository.settingsRevision, syncOn, repository.librarySwitches) {
        if (!syncOn) return@LaunchedEffect
        val keys = listOf(SyncedSettings.THEME, SyncedSettings.LANGUAGE, org.inkstead.app.display.DisplaySettings.EYE_COMFORT_KEY) + AppSettings.SYNCED_KEYS
        val values = withContext(Dispatchers.IO) { keys.associateWith { repository.setting(it) } }
        settings.applySynced(repository.libraryRoot) { values[it] }
    }

    // A new device asking to be added while Add a device is closed (own cloud, SYN-29).
    // Waits until the app lock is unlocked before showing (UI-26).
    val appLocked = org.inkstead.app.design.LocalAppLocked.current
    var askPairing by remember { mutableStateOf(false) }
    LaunchedEffect(repository.pairingRequest, repository.addDeviceOpen, appLocked) {
        if (org.inkstead.app.encryption.AppLockGuards.canShowPairingRequest(appLocked, repository.pairingRequest != null, repository.addDeviceOpen)) {
            askPairing = true
        } else if (appLocked) {
            askPairing = false
        }
    }

    fun go(p: Place) {
        placeCode = p.encode()
    }

    // Open notebook (design/motion.md): what opens from the library grows out of its tile.
    val openTransition = LocalInkOpen.current
    val window = remember(context) { context.findActivity()?.window }
    fun fromTile(path: String, show: () -> Unit) {
        if (openTransition == null || workspace.shown) show() else openTransition.opening(window, path, show)
    }

    /**
     * Opens notebook [item] at [pageId]. An encrypted notebook asks for the password first while
     * locked; after unlocking it opens where it was left (the page is not kept).
     */
    fun openNotebook(item: LibraryItem, pageId: String? = null) {
        val id = item.notebookId ?: return
        fun show() {
            scope.launch { runCatching { repository.markRecent(item.path) } }
            fromTile(item.path) { workspace.open(OpenDoc.Notebook(id, item.path, pageId)) }
        }
        if (encryption != null && org.inkstead.app.encryption.EncryptionText.needsUnlockToOpen(item)) {
            scope.launch { if (encryption.model.open(item)) show() }
        } else {
            show()
        }
    }

    fun open(item: LibraryItem, line: Int? = null) {
        // An encrypted note or notebook asks for the password first while locked; it opens after
        // unlocking.
        if (encryption != null && item.encrypted && item.kind == ItemKind.Note) {
            scope.launch {
                if (encryption.model.open(item)) workspace.open(OpenDoc.Note(item.path, line))
            }
            return
        }
        if (item.kind == ItemKind.Notebook && item.encrypted) {
            openNotebook(item)
            return
        }
        org.inkstead.app.reader.ReaderTrace.opened()
        org.inkstead.app.knowledge.knowledgeDocFor(context, item)?.let { workspace.open(it); return }
        when (item.kind) {
            ItemKind.Folder -> go(Place.Folder(item.path))
            ItemKind.Notebook -> item.notebookId?.let { id ->
                scope.launch { runCatching { repository.markRecent(item.path) } }
                fromTile(item.path) { workspace.open(OpenDoc.Notebook(id, item.path)) }
            }
            ItemKind.Note -> fromTile(item.path) { workspace.open(OpenDoc.Note(item.path, line)) }
            ItemKind.File -> if (DocFiles.isDocument(item.path)) {
                scope.launch { runCatching { repository.markRecent(item.path) } }
                fromTile(item.path) { workspace.open(OpenDoc.Document(item.path)) }
            } else if (isImage(item.path) && repository.fileOf(item.path) != null) {
                preview = item
            } else {
                scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.toast_cannot_open)) }
            }
        }
    }

    /**
     * Opens [target], with [arrival]'s reminder when it is for that item. [mayOpen] is asked once, after every lookup
     * and right before something opens, with the reminder to show. Nothing suspends between its answer and the opening.
     * Returns false when it says no, and then nothing opened.
     */
    suspend fun openPathWhen(
        target: String,
        line: Int?,
        arrival: org.inkstead.app.tasks.ArrivedReminder.Arrival?,
        mayOpen: suspend (org.inkstead.app.tasks.ArrivedReminder.Arrival?) -> Boolean,
    ): Boolean {
        // `[[Chapter3.pdf#page=12]]` opens the PDF at page 12 (Q-DOC-5).
        val path = if (DocFiles.isDocument(DocFiles.fileOfTarget(target))) DocFiles.fileOfTarget(target) else target
        if (DocFiles.isDocument(path)) {
            if (!mayOpen(arrival)) return false
            workspace.open(OpenDoc.Document(path, DocFiles.pageOfTarget(target)?.minus(1)))
            return true
        }
        val found = runCatching { repository.io { item(path) } }
        kotlinx.coroutines.currentCoroutineContext().ensureActive()
        val item = found.getOrElse {
            // Only the message: a reminder's bar without its item would point at nothing (1019-7).
            if (!mayOpen(null)) return false
            scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.toast_cannot_open)) }
            return true
        }
        // Flow 9, Notify A4: a handwritten task's reminder opens its notebook at the
        // task's page, with its line boxed and the reminder's bar.
        if (item.notebookId != null && !item.encrypted && arrival != null && arrival.path == path) {
            val place = withContext(Dispatchers.IO) {
                runCatching {
                    val knowledge = org.inkstead.app.knowledge.KnowledgeBridge.library(repository.library)
                    val task = knowledge.tasks(org.inkstead.app.knowledge.TaskFilter(includeDone = true)).firstOrNull { it.id == arrival.task }
                    task?.let { org.inkstead.app.tasks.NotebookTasks.place(repository.library, it) }
                }.getOrNull()
            }
            if (place != null) {
                if (!mayOpen(arrival.copy(page = place.pageNumber))) return false
                org.inkstead.app.search.SearchMarks.clear()
                place.line?.let { org.inkstead.app.search.SearchMarks.set(place.pageId, listOf(it), current = it) }
                openNotebook(item, place.pageId)
                return true
            }
        }
        if (!mayOpen(arrival)) return false
        open(item, line)
        return true
    }

    fun openPath(target: String, line: Int? = null) {
        val arrival = org.inkstead.app.tasks.ArrivedReminder.current
        // Undispatched: a document still opens at once.
        scope.launch(start = CoroutineStart.UNDISPATCHED) {
            openPathWhen(target, line, arrival) { shown ->
                if (org.inkstead.app.tasks.ArrivedReminder.current == arrival) org.inkstead.app.tasks.ArrivedReminder.current = shown
                true
            }
        }
    }

    /**
     * Opens what a link, a reminder or a new window asked for, unless the app is locked by the time everything is
     * looked up ([org.inkstead.app.knowledge.OutsideOpen]). [opening] runs only when it opens. False when it didn't.
     */
    suspend fun openFromOutside(
        target: String,
        line: Int?,
        found: org.inkstead.app.tasks.ArrivedReminder.Found?,
        opening: () -> Unit,
    ): Boolean {
        val lock = org.inkstead.app.encryption.AppLockController.of(context)
        return openPathWhen(target, line, found?.arrival) { shown ->
            org.inkstead.app.knowledge.OutsideOpen.mayOpen({ lock.locked }) {
                org.inkstead.app.tasks.ArrivedReminder.show(found, shown)
                opening()
            }
        }
    }

    suspend fun openNotebookFromOutside(id: String, opening: () -> Unit): Boolean {
        val lock = org.inkstead.app.encryption.AppLockController.of(context)
        val item = runCatching { repository.io { notebookItem(id) } }.getOrNull()
        kotlinx.coroutines.currentCoroutineContext().ensureActive()
        if (!org.inkstead.app.knowledge.OutsideOpen.mayOpen({ lock.locked }, opening)) return false
        if (item != null) openNotebook(item)
        else scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.toast_cannot_open)) }
        return true
    }

    /**
     * Opens a search hit where it was found (AUD-14): a notebook page with the matched words
     * marked, a recording two seconds before the word, a PDF page, or a note's line.
     */
    fun openSearchHit(hit: org.inkstead.app.search.SourceHit) {
        when (val target = org.inkstead.app.search.SearchTarget.of(hit)) {
            is org.inkstead.app.search.SearchTarget.Path -> openPath(target.path, target.line)
            is org.inkstead.app.search.SearchTarget.NotebookPage -> {
                org.inkstead.app.search.SearchMarks.clear()
                scope.launch {
                    // Only words with their own place are boxed; a page read as a whole is not (flow 5).
                    val boxes = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                        if (target.placed) target.boxes else org.inkstead.app.search.PageWords.placedBoxes(repository, target.path, target.pageId, target.boxes)
                    }
                    org.inkstead.app.search.SearchMarks.set(target.pageId, boxes)
                    runCatching { repository.io { item(target.path) } }
                        .onSuccess { item ->
                            if (item.notebookId != null) openNotebook(item, target.pageId) else open(item)
                        }
                        .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_cannot_open)) }
                }
            }
            is org.inkstead.app.search.SearchTarget.Recording -> {
                org.inkstead.app.audio.PendingPlayback.link = org.inkstead.app.audio.TimeLink(
                    target.notebook, target.rec, "m4a", target.atMs, "${target.notebook}/audio/${target.rec}.m4a",
                )
                openPath(target.notebook)
            }
        }
    }

    fun newNote(folder: String) {
        val name = uiResources.getString(R.string.new_note_name)
        if (org.inkstead.app.knowledge.KnowledgeNewFlow.newNoteFromDefault(org.inkstead.app.knowledge.KnowledgeSettings.forApp(context), folder, name)) return
        scope.launch {
            runCatching { repository.io { createNote(folder, uiResources.getString(R.string.new_note_name)) } }
                .onSuccess {
                    repository.changed()
                    open(it)
                }
                .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
        }
    }

    /** Opens the item and page another device was on (SYN-11). */
    fun continueHandoff(handoff: Handoff) {
        handoffDismissedAt = handoff.atMs
        scope.launch {
            runCatching { repository.io { item(handoff.path) } }
                .onSuccess { item ->
                    if (item.kind == ItemKind.Notebook && item.notebookId != null) {
                        openNotebook(item, handoff.pageId)
                    } else {
                        open(item)
                    }
                }
                .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_cannot_open)) }
        }
    }

    val currentFolder = (place as? Place.Folder)?.path ?: ""

    // A link shared from a browser becomes a PDF in Web/ and opens (DOC-12). While the app is
    // locked it waits (the effect runs again once it is unlocked).
    val sharedUrl = PendingShare.url
    val shareLocked = org.inkstead.app.encryption.AppLockController.of(context).locked
    LaunchedEffect(sharedUrl, shareLocked) {
        if (sharedUrl == null) return@LaunchedEffect
        if (org.inkstead.app.knowledge.LinkSafety.share(shareLocked) == org.inkstead.app.knowledge.LinkSafety.Step.AfterUnlock) {
            return@LaunchedEffect
        }
        // Read again: another screen may have taken it already.
        val url = PendingShare.claim() ?: return@LaunchedEffect
        // Clearing the pending link restarts this effect, which would cancel the saving, so it
        // runs in the frame's scope.
        scope.launch {
            // DOC-16: "Save this web page" asks note or PDF, unless the person said to remember the choice.
            val remembered = org.inkstead.app.document.WebSaveChoice.remembered(context)
            if (remembered == null) {
                PendingShare.done(url)
                org.inkstead.app.document.WebPageAsk.open(url)
                return@launch
            }
            launch { snackbar.showSnackbar(uiResources.getString(R.string.doc_saving_web_page)) }
            val result = runCatching {
                if (remembered == org.inkstead.app.document.WebSaveChoice.Note) {
                    org.inkstead.app.document.WebNoteSaver.saveAsNote(repository, url)
                } else {
                    WebClipper.save(context, repository, url)
                }
            }
            // Off the disk only now that the save has finished; the next link's turn comes.
            PendingShare.done(url)
            result
                .onSuccess { saved ->
                    repository.changed()
                    open(saved)
                }
                .onFailure { e ->
                    when (org.inkstead.app.document.WebNoteText.failure(e.message.orEmpty())) {
                        // No connection: the link is kept and saved as a note once the app is back.
                        org.inkstead.app.document.WebNoteText.Failure.Offline -> if (remembered == org.inkstead.app.document.WebSaveChoice.Note) {
                            org.inkstead.app.document.WebNoteSaver.keepForLater(repository, url)
                            snackbar.showSnackbar(uiResources.getString(R.string.web_offline_kept))
                        } else {
                            snackbar.showSnackbar(uiResources.getString(R.string.doc_web_page_failed))
                        }
                        // No readable part: the sheet offers Save as PDF.
                        org.inkstead.app.document.WebNoteText.Failure.NoReadablePart -> org.inkstead.app.document.WebPageAsk.open(url)
                        else -> snackbar.showSnackbar(uiResources.getString(R.string.doc_web_page_failed))
                    }
                }
        }
    }

    // Flow 13: Share intent receiver ("Save to", "Add to a note…"), error dialogs ("Copy details", "View list", "Try these again"),
    // and storage overview ("Free up space", "Inkstead's cache", "Largest items").
    org.inkstead.app.reader.ShareReceiveHost(
        repository = repository,
        locked = shareLocked,
        onOpenItem = { open(it) },
        onOpenWebPage = { link -> org.inkstead.app.document.WebPageAsk.open(link) },
        onMessage = { text -> scope.launch { snackbar.showSnackbar(text) } },
    )
    ErrorHost(snackbar = snackbar)
    StorageSheetHost(
        repository = repository,
        onOpenItem = { open(it) },
        onMessage = { text -> scope.launch { snackbar.showSnackbar(text) } },
    )

    // DOC-16: "Save this web page", from New › Web page or a shared link.
    org.inkstead.app.document.WebPageAsk.address?.let { address ->
        org.inkstead.app.document.WebPageSheet(
            repository = repository,
            address = address,
            onDismiss = { org.inkstead.app.document.WebPageAsk.close() },
            onSaved = { item ->
                org.inkstead.app.document.WebPageAsk.close()
                repository.changed()
                open(item)
            },
            onMessage = { message -> scope.launch { snackbar.showSnackbar(message) } },
        )
    }
    // DOC-16: links kept while offline are saved as notes once the app is back (each was the person's own Save).
    LaunchedEffect(repository) {
        val saved = org.inkstead.app.document.WebNoteSaver.savePending(repository)
        if (saved > 0) {
            repository.changed()
            snackbar.showSnackbar(uiResources.getQuantityString(R.plurals.web_pending_saved, saved, saved))
        }
    }

    // M6: app links, daily note at launch, reminders, and the routes M6 screens use.
    // An app link to a place (a reminder's "open Tasks", inkstead://todo) leaves the open document.
    org.inkstead.app.knowledge.KnowledgeAppEffects(
        repository,
        openPath = { p, l -> openPath(p, l) },
        openFromOutside = ::openFromOutside,
        openNotebookFromOutside = ::openNotebookFromOutside,
        openDoc = { workspace.open(it) },
        go = { workspace.shown = false; go(it) },
        snackbar = snackbar,
    )

    if (encryption != null) {
        org.inkstead.app.encryption.EncryptionEffects(repository, encryption, snackbar)
        val model = encryption.model
        // M9: locked notebooks ask the system for the person (PAG-25).
        val systemCheck = org.inkstead.app.encryption.rememberSystemCheck()
        DisposableEffect(model, systemCheck) {
            model.systemCheck = systemCheck
            onDispose { if (model.systemCheck === systemCheck) model.systemCheck = null }
        }
        // A locked notebook whose lock came back ("Lock now", not used for a while), or a tab of
        // one restored from last time, closes; the app switcher is blank while one is open. One whose
        // lock can't be read isn't closed: it stays open in memory, covered, so nothing unsaved is lost.
        LaunchedEffect(model.revision) {
            val locked = model.status.lockedNotebooks
            if (locked.isEmpty() && model.covered.isEmpty()) return@LaunchedEffect
            val checks = workspace.workspace.tabs.mapNotNull { tab ->
                (workspace.docOf(tab.path) as? OpenDoc.Notebook)?.let { tab to model.lockCheck(it.path) }
            }
            checks.forEach { (tab, check) -> model.applyCheck(tab.path, check) }
            val closing = checks.filter { it.second == org.inkstead.app.encryption.OpenNotebookCheck.Close }.map { it.first }
            if (closing.isNotEmpty()) {
                closing.forEach { workspace.close(it.path) }
                snackbar.showSnackbar(uiResources.getString(R.string.applock_toast_locked))
            }
        }
        // A cover goes with its tab, however the tab was closed.
        val openPaths = workspace.workspace.tabs.map { it.path }.toSet()
        LaunchedEffect(openPaths) { model.keepCoversOf(openPaths) }
        val lockedOpen = workspace.shown && workspace.workspace.tabs.any { it.path in model.status.lockedNotebooks || it.path in model.covered }
        LaunchedEffect(lockedOpen) { org.inkstead.app.encryption.AppLockController.of(context).lockedNotebookOpen = lockedOpen }
        // The note or notebook unlocking was for.
        LaunchedEffect(model.openRequest) { model.takeOpen()?.let { open(it) } }
        // A lock closes an open encrypted note or notebook back to the library.
        var seenLocks by remember { mutableStateOf(model.lockCount) }
        LaunchedEffect(model.lockCount) {
            if (model.lockCount == seenLocks) return@LaunchedEffect
            seenLocks = model.lockCount
            // Every tab of an encrypted note or notebook closes.
            val encrypted = workspace.workspace.tabs.filter { tab ->
                when (val open = workspace.docOf(tab.path)) {
                    is OpenDoc.Note -> org.inkstead.app.encryption.EncryptionText.isEncryptedNote(model.status, open.path)
                    // The status lists no notebooks; the item says whether it, or a folder above, is encrypted.
                    is OpenDoc.Notebook -> runCatching { repository.io { item(open.path) } }.getOrNull()?.encrypted == true
                    else -> false
                }
            }
            if (encrypted.isNotEmpty()) {
                encrypted.forEach { workspace.close(it.path) }
                snackbar.showSnackbar(uiResources.getString(R.string.enc_toast_locked))
            }
        }
    }

    // M8: an invite link from outside (inkstead://join?…) opens the join screen with it.
    val invite = org.inkstead.app.collab.PendingInvite.link
    LaunchedEffect(invite, collab) {
        val link = invite ?: return@LaunchedEffect
        if (collab == null) return@LaunchedEffect
        org.inkstead.app.collab.PendingInvite.link = null
        collab.joinLink = link
    }
    // Sharing a folder or note, or joining, opens another library: back to its list.
    fun libraryChanged() {
        syncCode = null
        showSettings = false
        workspace.reload()
        go(rootPlace)
    }
    val tabletShell = layout == AppLayout.Sidebar && settings.lumen.shell
    val shareWithRail = tabletShell && settings.lumen.share
    // Lumen's tablet Markdown editor (board Tablet-Markdown): open notes as tabs beside the sidebar. By the window's
    // width (the sidebar layout), not its orientation; the phone and the old design keep their editor.
    val tabletDocTabs = tabletShell && settings.lumen.markdown
    val noteTabs = org.inkstead.app.lumen.markdown.rememberNoteTabSessions(
        repository,
        workspace.workspace.tabs.map { it.path },
        enabled = tabletDocTabs,
        onSaveFailed = { scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.toast_note_save_failed)) } },
    )
    val libraries: @Composable () -> Unit = {
        if (collab != null) {
            org.inkstead.app.collab.LibrariesScreen(
                repository = repository,
                actions = collab,
                onBack = { collab.librariesOpen = false },
                onLibraryChanged = {
                    collab.librariesOpen = false
                    libraryChanged()
                },
            )
        }
    }
    if (collab != null) {
        collab.sharing?.let { item ->
            org.inkstead.app.collab.ShareItemDialog(
                repository = repository,
                item = item,
                onDismiss = { collab.sharing = null },
                onShared = {
                    collab.sharing = null
                    libraryChanged()
                    collab.shareSheetOpen = true
                },
            )
        }
        if (collab.shareSheetOpen) org.inkstead.app.collab.ShareSheet(repository, onDismiss = { collab.shareSheetOpen = false })
        val joinLink = collab.joinLink
        if (joinLink != null) {
            org.inkstead.app.collab.JoinScreen(
                repository = repository,
                actions = collab,
                initialLink = joinLink,
                onBack = { collab.joinLink = null },
                onJoined = {
                    collab.joinLink = null
                    collab.librariesOpen = false
                    libraryChanged()
                },
            )
            return
        }
        if (collab.librariesOpen && !shareWithRail) {
            libraries()
            return
        }
    }

    // Back closes the editor, then Settings, then walks up the folders to All notes, and on a
    // phone from there to the Notes home. The Lumen shell's frames walk up the folders themselves, with predictive
    // back (LumenPredictiveBackPane), under the same condition.
    val lumenShell = settings.lumen.shell
    val libraryBack = collab?.librariesOpen != true && !docShown && !showSettings && !showBackup && !showEncryption && !showAppLock && !showLocation && syncCode == null
    BackHandler(enabled = !lumenShell && libraryBack && place != rootPlace) {
        go(upFrom(place, rootPlace))
    }
    BackHandler(enabled = showSettings) { showSettings = false }

    val focus = remember { FocusRequester() }
    // Search takes keyboard focus. Return it to the frame when the field leaves so Ctrl+F can reopen it.
    val searching = place == Place.Search
    LaunchedEffect(docShown, showSettings, searching) {
        if (!docShown && !searching) runCatching { focus.requestFocus() }
    }
    // An editor that closed held back touches (TouchGate); they go to the library once it has
    // been laid out, a frame after it was composed.
    LaunchedEffect(docShown) {
        if (!docShown) {
            withFrameNanos { }
            TouchGate.release()
        }
    }
    val shortcuts = Modifier
        .focusRequester(focus)
        .onPreviewKeyEvent { e ->
            if (e.type != KeyEventType.KeyDown || !e.isCtrlPressed || docShown || syncCode != null || showBackup || showEncryption || showAppLock || showLocation) return@onPreviewKeyEvent false
            when {
                e.key == Key.O -> { showSwitcher = true; true }
                e.key == Key.F -> { go(Place.Search); true }
                e.key == Key.N && !e.isShiftPressed -> { newNote(currentFolder); true }
                e.key == Key.Comma -> { showSettings = true; true }
                else -> false
            }
        }
        .focusable()

    // M9: the tabs at launch; a window from "Open in new window" shows its one item instead.
    LaunchedEffect(workspace) {
        // M9: safe mode (PLT-14) starts without the tabs of the last run.
        if (workspace.persistent && !org.inkstead.app.crash.SafeMode.active) {
            // Settings › General › Open at startup and Resume where you left off (flow 8).
            val plan = Startup.plan(settings.startup, settings.resume, firstInProcess = !StartupTrace.planned)
            StartupTrace.planned = true
            workspace.restore(show = plan.showTabs, keepPages = plan.keepPages)
            if (plan.newNote) newNote(currentFolder)
        }
    }
    // That item opens as an inkstead://open link does (LinkSafety): while the app is locked it waits.
    val windowLink = remember(windowPath) { org.inkstead.app.knowledge.LinkSafety.window(windowPath) }
    val windowLock = org.inkstead.app.encryption.AppLockController.of(context)
    val windowLocked = windowLock.locked
    var windowOpened by remember(workspace) { mutableStateOf(false) }
    LaunchedEffect(workspace, windowLink, windowLocked) {
        val link = windowLink ?: return@LaunchedEffect
        val step = org.inkstead.app.knowledge.LinkSafety.step(link, windowLocked, windowLock.capturesWhileLocked)
        if (windowOpened || step != org.inkstead.app.knowledge.LinkSafety.Step.Follow) return@LaunchedEffect
        // It counts as opened only once it has: if the app locks first, it opens after the unlock.
        org.inkstead.app.knowledge.OutsideOpen.untilOpened({ windowLock.locked }) {
            openFromOutside(link.path, link.line, null) { windowOpened = true }
        }
    }
    val switcher: @Composable () -> Unit = {
        if (showSwitcher) {
            val aiEnabled = remember(repository.revision) {
                runCatching {
                    val svc = org.inkstead.app.ai.AiBridge.support?.service(repository.library) ?: return@runCatching false
                    svc.aiState.shows(org.inkstead.app.ai.AiSwitch.Summaries) &&
                        svc.engineConfig(org.inkstead.app.ai.AiFeature.Summarize).engine != org.inkstead.app.ai.EngineKind.Off
                }.getOrDefault(false)
            }
            QuickSwitcher(
                repository = repository,
                onDismiss = {
                    showSwitcher = false
                    besideFrom = null
                },
                onOpen = {
                    showSwitcher = false
                    val from = besideFrom
                    besideFrom = null
                    val doc = if (from != null && !it.encrypted) besideDoc(it) else null
                    if (from != null && doc != null) workspace.openBeside(from, doc) else open(it)
                },
                onCreate = { name ->
                    showSwitcher = false
                    scope.launch {
                        runCatching { repository.io { createNote(currentFolder, name) } }
                            .onSuccess {
                                repository.changed()
                                open(it)
                            }
                            .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_action_failed)) }
                    }
                },
                onSearchEverywhere = { q ->
                    showSwitcher = false
                    besideFrom = null
                    search.query = q
                    go(Place.Search)
                },
                onCommand = { cmd ->
                    showSwitcher = false
                    besideFrom = null
                    when (cmd) {
                        org.inkstead.app.library.QuickSwitcherCommand.DarkTheme -> {
                            settings.updateTheme(if (dark) ThemeChoice.Light else ThemeChoice.Dark)
                        }
                        org.inkstead.app.library.QuickSwitcherCommand.ExportPdf -> {
                            val activePath = workspace.workspace.activeTab?.path
                            if (activePath != null) {
                                scope.launch {
                                    val item = runCatching {
                                        repository.io { quickSwitch(activePath.substringAfterLast('/'), 10).firstOrNull { it.path == activePath } }
                                    }.getOrNull()
                                    if (item != null) {
                                        open(item)
                                    }
                                    snackbar.showSnackbar(uiResources.getString(R.string.switcher_cmd_export_pdf_ready))
                                }
                            } else {
                                scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.switcher_cmd_open_doc_first)) }
                            }
                        }
                        org.inkstead.app.library.QuickSwitcherCommand.StartRecording -> {
                            org.inkstead.app.speech.VoiceNotesRequest.recordOnOpen = true
                            go(Place.VoiceNotes)
                        }
                        org.inkstead.app.library.QuickSwitcherCommand.SummarizeNotebook -> {
                            val activePath = workspace.workspace.activeTab?.path
                            if (activePath != null) {
                                scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.switcher_cmd_summarize_ready)) }
                            } else {
                                scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.switcher_cmd_open_notebook_first)) }
                            }
                        }
                    }
                },
                aiEnabled = aiEnabled,
            )
        }
    }
    val placeContent: @Composable (Place) -> Unit = { shown ->
        if (shown == Place.Knowledge(org.inkstead.app.ai.LUMEN_AI_ROUTE)) {
            org.inkstead.app.ai.LumenAiPlace(repository, onOpen = { passage ->
                val target = org.inkstead.app.ai.AiLogic.linkOf(passage)
                when (passage.anchor.kind) {
                    org.inkstead.app.ai.AnchorKind.DocPage -> openPath("${passage.path}#page=${passage.anchor.page + 1}")
                    org.inkstead.app.ai.AnchorKind.Line -> openPath(passage.path, passage.anchor.line)
                    org.inkstead.app.ai.AnchorKind.Page, org.inkstead.app.ai.AnchorKind.Time -> scope.launch {
                        runCatching { repository.io { item(target.path) } }
                            .onSuccess { openNotebook(it, target.pageId) }
                            .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.toast_cannot_open)) }
                    }
                    else -> openPath(target.path)
                }
            }, onUnavailable = { if (placeCode == shown.encode()) go(rootPlace) })
        } else PlaceContent(
            place = shown,
            repository = repository,
            settings = settings,
            snackbar = snackbar,
            search = search,
            onOpen = { open(it) },
            onOpenHit = { hit -> openSearchHit(hit) },
            onPlace = ::go,
            onOpenSync = { syncCode = SyncPage.Main.name },
        )
    }
    // Over the content of a place: the open tabs, the handoff card and an import's progress.
    val overlays: @Composable androidx.compose.foundation.layout.BoxScope.() -> Unit = {
        if (!lumenShell) org.inkstead.app.workspace.WorkspacePill(workspace, Modifier.align(Alignment.BottomEnd).padding(InkTokens.Spacing.s4))
        val handoff = repository.handoff
        val now = rememberNow()
        val shown = handoff != null && SyncText.showHandoff(handoff, now, handoffDismissedAt)
        // The last handoff stays composed while the card slides away.
        var lastHandoff by remember { mutableStateOf<Handoff?>(null) }
        if (handoff != null && shown) lastHandoff = handoff
        AnimatedVisibility(
            visible = shown,
            enter = inkSlideIn(InkEdge.Bottom),
            exit = inkSlideOut(InkEdge.Bottom),
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .padding(InkTokens.Spacing.s4)
                .widthIn(max = 640.dp),
        ) {
            lastHandoff?.let { h ->
                HandoffBanner(
                    handoff = h,
                    now = now,
                    onOpen = { continueHandoff(h) },
                    onDismiss = { handoffDismissedAt = h.atMs },
                )
            }
        }
        val importBanner = RunningImport.bannerState
        AnimatedVisibility(
            visible = importBanner != null && !RunningImport.sheetOpen,
            enter = inkSlideIn(InkEdge.Bottom),
            exit = inkSlideOut(InkEdge.Bottom),
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .padding(InkTokens.Spacing.s4)
                .widthIn(max = 640.dp),
        ) {
            importBanner?.let { banner ->
                ImportProgressBanner(
                    state = banner,
                    onShowProgress = { RunningImport.onShowProgress?.invoke() },
                    onStopImport = { RunningImport.onStopImport?.invoke() },
                )
            }
        }
    }
    val content: @Composable () -> Unit = {
        // The handoff card floats over the bottom of the content instead of pushing the list
        // down when it appears, so a tap that is under way still lands on the row it aimed at.
        Box(Modifier.fillMaxSize()) {
            placeContent(place)
            overlays()
        }
    }
    // New in the tablet's rail or drawer: the item is made in the folder on screen, else in All notes.
    val railNew: (String) -> Unit = { kind ->
        LibraryNewRequest.pending = kind
        if (place !is Place.Folder) go(Place.AllNotes)
    }
    // A rail destination replaces the entire utility stack. In-page Back still pops one level.
    fun leaveUtility() {
        if (!tabletShell || (!showSettings && syncCode == null && collab?.librariesOpen != true)) return
        collab?.librariesOpen = false
        syncCode = null
        showSettings = false
        workspace.shown = false
    }
    val sidebar: @Composable ColumnScope.(onDone: () -> Unit) -> Unit = { onDone ->
        Sidebar(
            repository = repository,
            place = place,
            extraPlaces = settings.lumen.showsExtraPlaces,
            onPlace = {
                leaveUtility()
                // From the sidebar beside an open note (Lumen tablet editor): the place shows, the tabs stay.
                workspace.shown = false
                go(it)
                onDone()
            },
            onOpenSettings = {
                leaveUtility()
                showSettings = true
                onDone()
            },
            onOpenSync = {
                leaveUtility()
                syncCode = SyncPage.Main.name
                onDone()
            },
            onAddDevice = {
                leaveUtility()
                syncCode = "add"
                onDone()
            },
            onOpenLibraries = collab?.let { c ->
                {
                    c.librariesOpen = true
                    onDone()
                }
            },
            onShareLibrary = collab?.let { c ->
                {
                    if (settings.lumen.share) c.librariesOpen = true else c.shareSheetOpen = true
                    onDone()
                }
            },
            onOpenSavedSearch = { saved ->
                leaveUtility()
                search.query = org.inkstead.app.library.SavedSearchHelper.toQuery(saved)
                workspace.shown = false
                go(Place.Search)
                onDone()
            },
            // #253: the open library and New at the top of the tablet's rail (P3).
            header = {
                RailHeader(
                    repository = repository,
                    folder = currentFolder,
                    showNew = !lumenShell,
                    onOpenLibraries = collab?.let { c -> { c.librariesOpen = true } },
                    onNew = { kind ->
                        leaveUtility()
                        railNew(kind)
                        onDone()
                    },
                    onShareLibrary = collab?.let { c -> { if (settings.lumen.share) c.librariesOpen = true else c.shareSheetOpen = true } },
                )
            },
        )
    }
    // #255: the phone's Notes tab. New in its FAB menu makes the item in All notes, with the
    // library's own dialogs; Recording goes to the Voice tab and starts recording there.
    val notesHome: @Composable (toVoice: () -> Unit) -> Unit = { toVoice ->
        val scan = org.inkstead.app.scan.LocalScan.current?.takeIf { org.inkstead.app.ui.sync.hasCamera(context) }
        NotesHome(
            repository = repository,
            tags = settings.lumen.showsExtraPlaces,
            onPlace = ::go,
            onOpen = { open(it) },
            onOpenSync = { syncCode = SyncPage.Main.name },
            onNew = { kind ->
                when (kind) {
                    HomeNew.Recording -> {
                        org.inkstead.app.speech.VoiceNotesRequest.recordOnOpen = true
                        toVoice()
                    }
                    HomeNew.Scan -> scan?.start(org.inkstead.app.scan.ScanOrigin.Library(""), null)
                    HomeNew.More -> {
                        LibraryNewRequest.pending = "Menu"
                        go(Place.AllNotes)
                    }
                    else -> {
                        LibraryNewRequest.pending = kind.name
                        go(Place.AllNotes)
                    }
                }
            },
            canRecord = org.inkstead.app.speech.SpeechBridge.support != null,
            canScan = scan != null,
            onOpenLibraries = collab?.let { c -> { c.librariesOpen = true } },
        )
    }
    // A predictive back swipe out of a notebook (P7) shows the library under the shrinking page.
    val backPreview = remember { org.inkstead.app.editor.BackPreview() }
    LaunchedEffect(docShown) { if (!docShown) backPreview.exit = null }
    val libraryFrame: @Composable () -> Unit = {
            Box(Modifier.fillMaxSize().then(shortcuts)) {
                when {
                    lumenShell -> LumenFrame(
                        layout = layout,
                        place = place,
                        root = rootPlace,
                        extraPlaces = settings.lumen.showsExtraPlaces,
                        sidebar = sidebar,
                        placeContent = placeContent,
                        overlays = overlays,
                        home = notesHome,
                        snackbar = snackbar,
                        backEnabled = libraryBack,
                        onPlace = ::go,
                        onQuickOpen = { showSwitcher = true },
                        onOpenSettings = { showSettings = true },
                        openTabs = { org.inkstead.app.workspace.WorkspacePill(workspace) },
                        onOpenSync = { syncCode = SyncPage.Main.name },
                        newButton = { compact ->
                            RailNewButton(
                                currentFolder,
                                onNew = railNew,
                                compact = compact,
                                newTask = if (place == Place.Tasks) ({ org.inkstead.app.tasks.TaskNewRequests.request() }) else null,
                            )
                        },
                        settings = settings,
                        repository = repository,
                    )
                    layout == AppLayout.Sidebar -> TabletFrame(
                        place = place,
                        sidebar = sidebar,
                        content = content,
                        snackbar = snackbar,
                        onQuickOpen = { showSwitcher = true },
                        onSearch = { go(Place.Search) },
                        onPlace = ::go,
                        newButton = {
                            RailNewButton(
                                currentFolder,
                                onNew = railNew,
                                compact = true,
                                newTask = if (place == Place.Tasks) ({ org.inkstead.app.tasks.TaskNewRequests.request() }) else null,
                            )
                        },
                    )
                    else -> PhoneFrame(
                        place = place,
                        content = content,
                        home = notesHome,
                        snackbar = snackbar,
                        onQuickOpen = { showSwitcher = true },
                        onSearch = { go(Place.Search) },
                        onBack = { go(upFrom(place, rootPlace)) },
                        onHome = { go(rootPlace) },
                        onOpenSettings = { showSettings = true },
                        settings = settings,
                        repository = repository,
                    )
                }
            }
    }
    // The library, or the open documents over it (with the open notebook transition between them).
    val library: @Composable () -> Unit = {
        if (docShown && !workspace.workspace.isEmpty) {
            val swiping = backPreview.exit
            if (swiping != null) libraryFrame()
            Box(Modifier.fillMaxSize().then(if (swiping != null) Modifier.backPreview(swiping) else Modifier)) {
            androidx.compose.runtime.CompositionLocalProvider(org.inkstead.app.editor.LocalBackPreview provides backPreview) {
            // Lumen on a tablet: a note in front opens beside the library's sidebar, with the open notes as tabs.
            val activePath = workspace.workspace.activeTab?.path
            val activeDoc = activePath?.let { workspace.docOf(it) }
            val docTabs = tabletDocTabs && (
                activeDoc is OpenDoc.Note ||
                    (activeDoc == null && (activePath?.endsWith(".md") == true || activePath?.endsWith(org.inkstead.app.encryption.EncryptionText.ENCRYPTED_SUFFIX) == true))
            )
            val documents: @Composable (Modifier) -> Unit = { frameModifier -> Box(frameModifier) {
            org.inkstead.app.workspace.WorkspaceScreen(
                state = workspace,
                compact = !currentWindowAdaptiveInfo().windowSizeClass.isWidthAtLeastBreakpoint(androidx.window.core.layout.WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND),
                resolve = { tab -> resolveTab(repository, tab, context) },
                onNewTab = { showSwitcher = true },
                lumenTabs = docTabs,
            ) { d, onClose, modifier ->
                // Side by side (flow 4): a PDF or EPUB opens a note beside itself.
                val split = (d as? OpenDoc.Document)?.let { doc ->
                    val other = workspace.workspace.let { w -> if (w.activeTab?.path == doc.path) w.splitTab?.path else w.activeTab?.path }
                    org.inkstead.app.reader.ReaderSplit(
                        besideNote = workspace.isSplit(doc.path),
                        openBeside = { note -> workspace.openBeside(doc.path, OpenDoc.Note(note)) },
                        swap = { workspace.update(workspace.workspace.swap()) },
                        close = { if (other != null) workspace.close(other) },
                    )
                }
                val wide = currentWindowAdaptiveInfo().windowSizeClass.isWidthAtLeastBreakpoint(androidx.window.core.layout.WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND)
                val openBeside: ((String) -> Unit)? = if (wide && workspace.workspace.split == null) { from ->
                    besideFrom = from
                    showSwitcher = true
                } else null
                androidx.compose.runtime.CompositionLocalProvider(
                    org.inkstead.app.reader.LocalReaderSplit provides split,
                    org.inkstead.app.editor.LocalOpenBeside provides openBeside,
                    org.inkstead.app.lumen.markdown.LocalNoteTabSessions provides if (docTabs) noteTabs else null,
                    // The strip shows over the note in front only, not over one beside it or floating.
                    org.inkstead.app.lumen.markdown.LocalNoteTabStrip provides
                        if (docTabs && d is OpenDoc.Note && d.path == workspace.workspace.activeTab?.path) ({
                            // New note (board `+`, Ctrl+N): a new note beside the one in front, in a tab of its own.
                            org.inkstead.app.lumen.markdown.LumenDocTabStrip(workspace, onNewTab = {
                                newNote(org.inkstead.app.library.LibraryPaths.parentOf(d.path))
                            })
                        }) else null,
                ) {
                    DocScreen(repository, settings, d, dark, onClose, modifier, ::openNotebook, ::openPath, workspace::relocateNote, onTag = { tag ->
                        workspace.shown = false
                        go(Place.Tag(tag))
                    }, onTagBoard = { tag ->
                        workspace.shown = false
                        go(Place.Tag(tag, board = true))
                    }, onPage = { path, page -> workspace.setPage(path, page) }, onDocument = { workspace.open(it) })
                }
            }
            } }
            if (docTabs) {
                org.inkstead.app.lumen.markdown.LumenEditingFrame(
                    nav = if (org.inkstead.app.lumen.shell.LumenNav.of(currentWidthClass()) == org.inkstead.app.lumen.shell.LumenNav.Drawer) {
                        org.inkstead.app.lumen.shell.LumenNav.Drawer
                    } else {
                        org.inkstead.app.lumen.shell.LumenNav.Rail
                    },
                    place = place,
                    root = rootPlace,
                    extraPlaces = settings.lumen.showsExtraPlaces,
                    sidebar = sidebar,
                    onPlace = { p ->
                        workspace.shown = false
                        go(p)
                    },
                    onOpenSettings = { showSettings = true },
                    newButton = {
                        RailNewButton(
                            currentFolder,
                            onNew = { kind ->
                                workspace.shown = false
                                railNew(kind)
                            },
                            compact = true,
                        )
                    },
                    syncButton = { org.inkstead.app.lumen.shell.LumenRailSync(repository) { syncCode = SyncPage.Main.name } },
                    content = documents,
                )
            } else {
                documents(Modifier.fillMaxSize())
            }
            }
            }
        } else {
            libraryFrame()
            if (!appLocked) preview?.let { item ->
                ImagePreview(repository, item, onDismiss = { preview = null }, onFailure = {
                    preview = null
                    scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.toast_cannot_open)) }
                })
            }
            if (askPairing) PairingRequestDialog(repository, onDismiss = { askPairing = false })
        }
    }
    // Flow 9 (Notify A4): a reminder opened its task; its bar sits over the note.
    val base: @Composable () -> Unit = {
        Box(Modifier.fillMaxSize()) {
            library()
            if (docShown) {
                org.inkstead.app.tasks.ArrivedReminderBar(
                    onTasks = {
                        workspace.shown = false
                        go(Place.Tasks)
                    },
                    modifier = Modifier
                        .align(Alignment.TopCenter)
                        .windowInsetsPadding(androidx.compose.foundation.layout.WindowInsets.safeDrawing)
                        .padding(top = 132.dp, start = InkTokens.Spacing.s4, end = InkTokens.Spacing.s4),
                )
            }
        }
    }
    // Settings and the screens opened from it or the sidebar cover the library and the open
    // documents; a sheet in an editor can open Settings (SettingsRequests), and Back returns to it.
    val screen = when {
        shareWithRail && collab?.librariesOpen == true -> AppScreen.Share
        syncCode != null -> AppScreen.Sync(syncCode!!)
        showBackup -> AppScreen.Backup
        showLocation -> AppScreen.Location
        showEncryption && encryption != null -> AppScreen.Encryption
        showAppLock -> AppScreen.AppLock
        showSettings -> AppScreen.Settings
        else -> AppScreen.Base
    }
    // The page shrinks back into its tile when the documents close to the library.
    val docs = remember { DocsSeen(docShown) }
    if (docShown) docs.front = workspace.workspace.activeTab?.path
    if (docs.shown != docShown) {
        if (!docShown && screen == AppScreen.Base) openTransition?.closing(docs.front)
        docs.shown = docShown
    }
    val layoutDirection = LocalLayoutDirection.current
    // Flow 10: scanning paper covers the app until the pages are saved or thrown away.
    androidx.compose.runtime.CompositionLocalProvider(
        org.inkstead.app.lumen.shell.LocalLumenShell provides lumenShell,
        org.inkstead.app.lumen.voice.LocalOpenRecording provides { link ->
            org.inkstead.app.audio.PendingPlayback.link = link
            openPath(link.notebook)
        },
    ) {
    org.inkstead.app.scan.ScanHost(
        repository = repository,
        currentFolder = { currentFolder },
        openDocument = { path -> workspace.open(OpenDoc.Document(path)) },
        openItem = { open(it) },
        openNote = { path -> workspace.open(OpenDoc.Note(path)) },
        message = { text -> scope.launch { snackbar.showSnackbar(text, withDismissAction = true) } },
    ) {
    AnimatedContent(
        targetState = screen,
        transitionSpec = { inkScreenTransform(initialState.depth, targetState.depth, layoutDirection) using null },
        contentKey = { it.key },
        label = "screen",
    ) { shown ->
        val withRail = tabletShell && when (shown) {
            AppScreen.Settings -> settings.lumen.settings
            is AppScreen.Sync -> settings.lumen.sync
            AppScreen.Share -> true
            else -> false
        }
        val page: @Composable () -> Unit = {
            when (shown) {
                AppScreen.Share -> libraries()
                is AppScreen.Sync -> SyncSettingsScreen(
                    repository = repository,
                    coreVersion = coreVersion().value,
                    onBack = { syncCode = null },
                    onLibraryChanged = {
                        syncCode = null
                        showSettings = false
                        workspace.reload()
                        go(rootPlace)
                    },
                    startPage = SyncPage.entries.firstOrNull { it.name == shown.code } ?: SyncPage.Main,
                    openAddDevice = shown.code == "add",
                    startPick = org.inkstead.app.library.SyncChoice.decode(shown.code),
                    onShareLibrary = collab?.let { c -> { if (settings.lumen.share) c.librariesOpen = true else c.shareSheetOpen = true } },
                )
                AppScreen.Backup -> org.inkstead.app.backup.BackupScreen(
                    repository = repository,
                    onBack = { showBackup = false },
                    onLibraryChanged = {
                        showBackup = false
                        showSettings = false
                        workspace.reload()
                        go(rootPlace)
                    },
                )
                AppScreen.Location -> org.inkstead.app.cloudfolder.LibraryLocationScreen(
                    onBack = { showLocation = false },
                    // Another library is open: nothing of the old one stays on screen.
                    onLibraryChanged = {
                        workspace.reload()
                        go(rootPlace)
                    },
                )
                AppScreen.Encryption -> encryption?.let { org.inkstead.app.encryption.EncryptionSettingsScreen(it, onBack = { showEncryption = false }) }
                AppScreen.AppLock -> org.inkstead.app.encryption.AppLockSettingsScreen(onBack = { showAppLock = false })
                AppScreen.Settings -> SettingsScreen(
                    settings = settings,
                    coreVersion = coreVersion(),
                    onBack = { showSettings = false },
                    onOpenSync = { syncCode = SyncPage.Main.name },
                    onOpenBackup = { showBackup = true },
                    onOpenEncryption = { showEncryption = true },
                    onOpenAppLock = { showAppLock = true },
                    onOpenLocation = { showLocation = true },
                    onAddDevice = { syncCode = "add" },
                    onShowWelcome = {
                        showSettings = false
                        settings.updateOnboardingCompleted(false)
                    },
                )
                AppScreen.Base -> Box(Modifier.fillMaxSize()) {
                    base()
                    // The scrim fades in as a full screen slides up over the library, and out as it
                    // leaves (design/motion.md, "Sheet").
                    val scrim by transition.animateFloat({ InkTokens.Motion.sheet.spec() }, label = "scrim") { if (it == EnterExitState.Visible) 0f else 1f }
                    if (scrim > 0f) Box(Modifier.fillMaxSize().graphicsLayer { alpha = scrim }.background(LocalInkColors.current.scrim))
                }
            }
        }
        if (withRail) {
            LumenRailFrame(
                place = null,
                extraPlaces = settings.lumen.showsExtraPlaces,
                root = rootPlace,
                sidebar = sidebar,
                onPlace = { leaveUtility(); go(it) },
                onOpenSettings = { collab?.librariesOpen = false; syncCode = null; showSettings = true },
                newButton = { RailNewButton(currentFolder, onNew = { leaveUtility(); railNew(it) }, compact = true) },
                syncButton = { LumenRailSync(repository) { collab?.librariesOpen = false; syncCode = SyncPage.Main.name } },
                expand = null,
                main = { modifier -> Box(modifier.fillMaxSize()) { page() } },
            )
        } else {
            page()
        }
    }
    if (screen == AppScreen.Base) switcher()
    }
    }
}

/** A full screen of the app, at its [depth] (inkScreenTransform). */
private sealed class AppScreen(val depth: Int) {
    /** One key for the pages of Sync and devices, so moving between them does not slide. */
    open val key: Any get() = this

    data object Base : AppScreen(0)
    data object Settings : AppScreen(1)
    data object Share : AppScreen(3)
    data class Sync(val code: String) : AppScreen(2) {
        override val key: Any get() = "sync"
    }
    data object Backup : AppScreen(2)
    data object Location : AppScreen(2)
    data object Encryption : AppScreen(2)
    data object AppLock : AppScreen(2)
}

/** Whether the documents were shown on the last composition, and which was in front. */
private class DocsSeen(var shown: Boolean) {
    var front: String? = null
}

/** The content area for a place in the sidebar. */
@Composable
private fun PlaceContent(
    place: Place,
    repository: InkRepository,
    settings: AppSettings,
    snackbar: SnackbarHostState,
    search: SearchState,
    onOpen: (LibraryItem) -> Unit,
    onOpenHit: (org.inkstead.app.search.SourceHit) -> Unit,
    onPlace: (Place) -> Unit,
    onOpenSync: () -> Unit,
) {
    when (place) {
        // Only a phone shows the Notes home (PhoneFrame); elsewhere it is All notes.
        Place.Home -> LibraryScreen(
            repository = repository,
            settings = settings,
            folder = "",
            snackbar = snackbar,
            onOpen = onOpen,
            onFolder = { onPlace(Place.Folder(it)) },
            onPlace = onPlace,
            onOpenSync = onOpenSync,
        )
        is Place.Folder -> LibraryScreen(
            repository = repository,
            settings = settings,
            folder = place.path,
            snackbar = snackbar,
            onOpen = onOpen,
            onFolder = { onPlace(Place.Folder(it)) },
            onPlace = onPlace,
            onOpenSync = onOpenSync,
        )
        is Place.Tag -> TagItemsScreen(
            repository = repository,
            tag = place.tag,
            onOpen = onOpen,
            initialBoardView = place.board,
            onTagChanged = { updated -> onPlace(Place.Tag(updated, board = place.board)) },
            snackbar = snackbar,
        )
        Place.Search -> {
            val searchScope = rememberCoroutineScope()
            SearchScreen(
                repository = repository,
                state = search,
                onOpenHit = onOpenHit,
                onOpen = onOpen,
                onOpenScopedHit = { scoped ->
                    if (scoped.isCurrentLibrary) {
                        onOpenHit(scoped.hit)
                    } else {
                        searchScope.launch {
                            runCatching {
                                if (scoped.isOwnLibrary) {
                                    repository.openOwnLibrary()
                                } else {
                                    repository.openExisting(scoped.libraryPath)
                                }
                            }.onSuccess {
                                onOpenHit(scoped.hit)
                            }
                        }
                    }
                },
            )
        }
        Place.Recent -> RecentScreen(repository, onOpen, onAllNotes = { onPlace(Place.AllNotes) }, snackbar = snackbar)
        Place.Tags -> TagsScreen(repository, onTag = { onPlace(Place.Tag(it)) }, snackbar = snackbar)
        Place.Trash -> TrashScreen(repository, snackbar)
        Place.Pinned -> PinnedScreen(repository, onOpen = onOpen, snackbar = snackbar)
        Place.VoiceNotes -> {
            val scope = rememberCoroutineScope()
            org.inkstead.app.speech.VoiceNotesScreen(repository) { text -> scope.launch { snackbar.showSnackbar(text) } }
        }
        // M7: decks, reviews and statistics (LRN-03 to LRN-05).
        Place.Study -> org.inkstead.app.study.StudyScreen(repository, snackbar, onOpen, onOpenPath = { p, l -> org.inkstead.app.knowledge.KnowledgeNav.openPath(p, l) })
        Place.Tasks, is Place.Knowledge -> org.inkstead.app.knowledge.KnowledgePlaceContent(repository, place) { p, l -> org.inkstead.app.knowledge.KnowledgeNav.openPath(p, l) }
    }
}

/** Where Back goes from [place]: the parent folder, else the top of the library ([root]). */
private fun upFrom(place: Place, root: Place): Place =
    if (place is Place.Folder && place.path.isNotEmpty()) {
        val parent = LibraryPaths.parentOf(place.path)
        // On a phone a top-level folder opens from the Notes home, so Back returns there (flow 1, `f1_a_pb_folder_phone`).
        if (parent.isEmpty() && root == Place.Home) root else Place.Folder(parent)
    } else {
        root
    }

@Composable
internal fun placeTitle(place: Place): String = when (place) {
    Place.Home -> stringResource(R.string.notes)
    is Place.Folder -> if (place.path.isEmpty()) stringResource(R.string.all_notes) else LibraryPaths.fileName(place.path)
    is Place.Tag -> isolate("#" + place.tag)
    Place.Search -> stringResource(R.string.search)
    Place.Recent -> stringResource(R.string.recent)
    Place.Pinned -> stringResource(R.string.pinned)
    Place.Tags -> stringResource(R.string.tags)
    Place.VoiceNotes -> stringResource(R.string.voice_notes)
    Place.Study -> stringResource(R.string.study)
    Place.Tasks -> org.inkstead.app.tasks.TaskViews.current ?: stringResource(R.string.tasks)
    Place.Trash -> stringResource(R.string.trash)
    is Place.Knowledge -> org.inkstead.app.knowledge.knowledgePlaceTitle(place)
}

/**
 * A notebook whose lock couldn't be read stays open, with its editor and unsaved ink in memory, but its content is
 * covered ([LockCover]). The cover says so, with Try again; a lock that reads as locked then closes the notebook as
 * before.
 */
@Composable
private fun NotebookLockCover(path: String, onClose: () -> Unit, content: @Composable () -> Unit) {
    val model = org.inkstead.app.encryption.LocalEncryption.current?.model
    val covered = model != null && path in model.covered
    val scope = rememberCoroutineScope()
    LockCover(
        covered = covered,
        onRetry = {
            scope.launch {
                if (model?.retryCover(path) == org.inkstead.app.encryption.OpenNotebookCheck.Close) onClose()
            }
        },
        content = content,
    )
}

/**
 * Covers [content] while [covered]: hidden from the screen, from touch, from the keyboard and from TalkBack. Its
 * Compose semantics are cleared, and its Android views take no focus or keys through
 * [org.inkstead.app.encryption.LocalCovered]. Focus is cleared and the on-screen keyboard hidden when it covers.
 *
 * The cleared semantics are the guard that keeps TalkBack out. Never remove them, and never move covered content out
 * of this Box, for example into a separate window or dialog.
 */
@Composable
internal fun LockCover(covered: Boolean, onRetry: () -> Unit, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    val focus = androidx.compose.ui.platform.LocalFocusManager.current
    val keyboard = androidx.compose.ui.platform.LocalSoftwareKeyboardController.current
    LaunchedEffect(covered) {
        if (covered) {
            focus.clearFocus(force = true)
            keyboard?.hide()
        }
    }
    Box(Modifier.fillMaxSize()) {
        androidx.compose.runtime.CompositionLocalProvider(org.inkstead.app.encryption.LocalCovered provides covered) {
            Box(
                Modifier
                    .fillMaxSize()
                    .then(
                        if (covered) {
                            // No focus can enter, also with Tab or the arrows, and TalkBack gets nothing from it.
                            Modifier
                                .clearAndSetSemantics {}
                                .focusProperties {
                                    canFocus = false
                                    onEnter = { cancelFocusChange() }
                                }
                                .focusGroup()
                        } else {
                            Modifier
                        },
                    ),
            ) { content() }
        }
        if (covered) {
            Column(
                Modifier
                    .fillMaxSize()
                    .background(ink.surface)
                    .pointerInput(Unit) { awaitPointerEventScope { while (true) awaitPointerEvent().changes.forEach { it.consume() } } }
                    .padding(InkTokens.Spacing.s6)
                    .testTag("notebookLockCover"),
                verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(InkTokens.Spacing.s3, Alignment.CenterVertically),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    stringResource(R.string.applock_cover_title),
                    style = MaterialTheme.typography.titleMedium,
                    color = ink.onSurface,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                    modifier = Modifier.semantics { heading() },
                )
                Text(stringResource(R.string.applock_cover_body), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                org.inkstead.inkdesign.InkButton(
                    stringResource(R.string.applock_cover_retry),
                    onRetry,
                    style = org.inkstead.inkdesign.InkButtonStyle.Secondary,
                    modifier = Modifier.testTag("notebookLockCoverRetry"),
                )
            }
        }
    }
}

/**
 * One open document in a workspace pane. Its own close or back calls [onClose], which closes its
 * tab; links in it open as tabs.
 */
@Composable
private fun DocScreen(
    repository: InkRepository,
    settings: AppSettings,
    doc: OpenDoc,
    dark: Boolean,
    onClose: () -> Unit,
    modifier: Modifier,
    openNotebook: (LibraryItem, String?) -> Unit,
    openPath: (String, Int?) -> Unit,
    relocateNote: (String, String) -> Unit,
    onTag: (String) -> Unit,
    onTagBoard: (String) -> Unit,
    onPage: (String, String?) -> Unit,
    onDocument: (OpenDoc) -> Unit,
) {
    val scope = rememberCoroutineScope()
    Box(modifier) {
        when (doc) {
            is OpenDoc.Notebook -> NotebookLockCover(doc.path, onClose) { NotebookHost(repository, doc, onClose, onPage = { onPage(doc.path, it) }) { t ->
                // An ink link (PAG-12) to a page of another notebook, a note or a document.
                when (t.kind) {
                    "page" -> scope.launch {
                        runCatching { repository.io { item(t.path) } }
                            .onSuccess { item -> openNotebook(item, t.pageId) }
                            .onFailure { openPath(t.path, null) }
                    }
                    "document" -> onDocument(OpenDoc.Document(t.path, t.page))
                    else -> openPath(t.path, null)
                }
            } }
            is OpenDoc.Document -> DocumentHost(repository, doc, onClose)
            is OpenDoc.Note -> MarkdownEditorScreen(
                repository = repository,
                settings = settings,
                path = doc.path,
                line = doc.line,
                dark = dark,
                navigation = NoteNavigation(onBack = onClose, onOpenPath = openPath, onTag = onTag, onTagBoard = onTagBoard, onRelocated = relocateNote),
            )
            is OpenDoc.Knowledge -> org.inkstead.app.knowledge.KnowledgeDocHost(repository, doc, onClose = onClose, onOpenPath = openPath)
        }
    }
}

/** What opens beside a notebook from More › Open side by side: a notebook, note or document. */
private fun besideDoc(item: LibraryItem): OpenDoc? = when (item.kind) {
    ItemKind.Notebook -> item.notebookId?.let { OpenDoc.Notebook(it, item.path) }
    ItemKind.Note -> OpenDoc.Note(item.path)
    ItemKind.File -> if (DocFiles.isDocument(item.path)) OpenDoc.Document(item.path) else null
    ItemKind.Folder -> null
}

/**
 * What a restored tab opens, or null to drop it: the item is gone, is a folder or plain file, or
 * is encrypted (it asks for the password when opened again).
 */
private suspend fun resolveTab(repository: InkRepository, tab: org.inkstead.app.workspace.WorkspaceTab, context: android.content.Context): OpenDoc? {
    val item = runCatching { repository.io { item(tab.path) } }.getOrNull() ?: return null
    if (item.encrypted) return null
    org.inkstead.app.knowledge.knowledgeDocFor(context, item)?.let { return it }
    return when (item.kind) {
        ItemKind.Notebook -> item.notebookId?.let { OpenDoc.Notebook(it, item.path, tab.page) }
        ItemKind.Note -> OpenDoc.Note(item.path)
        ItemKind.File -> if (DocFiles.isDocument(item.path)) OpenDoc.Document(item.path, tab.page?.toIntOrNull()) else null
        ItemKind.Folder -> null
    }
}

/**
 * Opens the editor for one notebook and closes it (saving every page) when it leaves. Changes
 * from other devices reach the open pages, and the page on screen is the position other
 * devices can continue from (SYN-11).
 */
/** How often an open notebook looks for ink from other devices while sync is on. */
private const val REMOTE_POLL_MS = 1_000L

@Composable
private fun NotebookHost(
    repository: InkRepository,
    doc: OpenDoc.Notebook,
    onClose: () -> Unit,
    onPage: (String) -> Unit = {},
    onOpenLink: (org.inkstead.app.ink.LinkTarget) -> Unit,
) {
    val controller = remember(doc.id) {
        org.inkstead.app.perf.PerfFrames.begin("open notebook")
        // Until the page's first frame is on the screen (InkSurfaceView), and the editor's own setup.
        org.inkstead.app.perf.PerfFrames.begin("first page")
        org.inkstead.app.perf.PerfFrames.begin("open editor")
        runCatching { repository.openEditor(doc.id, doc.pageId) }.getOrNull()
            .also { org.inkstead.app.perf.PerfFrames.end("open editor") }
    }
    androidx.compose.runtime.SideEffect { org.inkstead.app.editor.EditorCompositions.host++ }
    LaunchedEffect(controller) { org.inkstead.app.perf.PerfFrames.endAtNextFrame("open notebook") }
    DisposableEffect(controller) {
        val listener: (String?) -> Unit = { controller?.remoteChanged() }
        if (controller != null) {
            controller.notebookPath = doc.path
            if (doc.path.isNotEmpty()) {
                controller.onPageShown = { pageId ->
                    repository.setPosition(doc.path, pageId)
                    onPage(pageId)
                }
                repository.setPosition(doc.path, controller.state.currentPage.id)
            }
            repository.addDocumentListener(listener)
            org.inkstead.app.search.HandwritingQueue.register(controller)
        }
        onDispose {
            repository.removeDocumentListener(listener)
            controller?.let { org.inkstead.app.search.HandwritingQueue.unregister(it) }
            controller?.close()
            controller?.let { org.inkstead.app.history.PageHistoryBridge.checkpointLater(it.notebookHandle) }
            repository.changed()
        }
    }
    LaunchedEffect(controller, repository.settingsRevision) { controller?.presetsChanged() }
    // The open pages also look for ink from other devices once a second, so it shows even when a
    // change event does not reach this screen.
    val syncing = repository.syncStatus.state != org.inkstead.app.library.SyncState.Off
    LaunchedEffect(controller, syncing) {
        while (controller != null && syncing) {
            kotlinx.coroutines.delay(REMOTE_POLL_MS)
            controller.pollRemote()
        }
    }
    if (controller == null) {
        BackHandler(onBack = onClose)
        PlaceholderScreen(text = stringResource(R.string.library_error))
        return
    }
    NotebookEditorScreen(
        controller = controller,
        onBack = {
            org.inkstead.app.perf.PerfFrames.begin("back")
            onClose()
            org.inkstead.app.perf.PerfFrames.endAtNextFrame("back")
        },
        onOpenLink = onOpenLink,
        notebookPath = doc.path,
    )
}

@Composable
private fun DocumentHost(repository: InkRepository, doc: OpenDoc.Document, onClose: () -> Unit) {
    var item by remember(doc.path) { mutableStateOf<LibraryItem?>(null) }
    var missing by remember(doc.path) { mutableStateOf(false) }
    LaunchedEffect(doc.path) {
        runCatching { repository.io { item(doc.path) } }
            .onSuccess { item = it }
            .onFailure { missing = true }
    }
    val it = item
    when {
        it != null && DocFiles.kindOf(it.path) == DocKind.Epub -> EpubReaderScreen(repository, it, onBack = onClose)
        it != null -> PdfReaderScreen(repository, it, doc.page, onBack = onClose)
        missing -> ReaderMessage(stringResource(R.string.doc_open_failed), onClose)
        else -> ReaderMessage(null, onClose)
    }
}

/** The collapsed rail's places (flow 1, Ali 2026-11-26): Today, All notes, Study, Tasks, Voice notes. */
private enum class RailPlace(@androidx.annotation.StringRes val label: Int, @androidx.annotation.DrawableRes val icon: Int, val place: Place) {
    Today(R.string.today, R.drawable.ic_today, Place.Knowledge(org.inkstead.app.knowledge.KnowledgeRoutes.TODAY)),
    AllNotes(R.string.all_notes, R.drawable.ic_note, Place.AllNotes),
    Study(R.string.study, R.drawable.ic_study, Place.Study),
    Tasks(R.string.tasks, R.drawable.ic_tasks, Place.Tasks),
    VoiceNotes(R.string.voice_notes, R.drawable.ic_mic, Place.VoiceNotes),
}

/**
 * The tablet frame (flow 1, decision 6, Ali 2026-11-26): a 96 dp navigation rail at the leading edge with the menu
 * button, New (a 56 dp FAB) and the five main places; the menu button opens the whole sidebar as a modal drawer over
 * the screen, with the scrim. The drawer's content is only composed while it shows, so New and the sidebar's rows are
 * on screen once each.
 */
@Composable
private fun TabletFrame(
    place: Place,
    sidebar: @Composable ColumnScope.(onDone: () -> Unit) -> Unit,
    content: @Composable () -> Unit,
    snackbar: SnackbarHostState,
    onQuickOpen: () -> Unit,
    onSearch: () -> Unit,
    onPlace: (Place) -> Unit,
    newButton: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    val drawer = androidx.compose.material3.rememberDrawerState(androidx.compose.material3.DrawerValue.Closed)
    val scope = rememberCoroutineScope()
    val drawerShown = drawer.currentValue == androidx.compose.material3.DrawerValue.Open ||
        drawer.targetValue == androidx.compose.material3.DrawerValue.Open
    androidx.compose.material3.ModalNavigationDrawer(
        drawerState = drawer,
        scrimColor = ink.scrim,
        drawerContent = {
            androidx.compose.material3.ModalDrawerSheet(
                drawerState = drawer,
                modifier = Modifier.width(InkTokens.Size.sidebarWidth).padding(vertical = 24.dp).testTag("sidebar"),
                drawerShape = androidx.compose.foundation.shape.RoundedCornerShape(topEnd = 16.dp, bottomEnd = 16.dp),
                drawerContainerColor = ink.surfaceRaised,
            ) {
                if (drawerShown || drawer.isAnimationRunning) sidebar { scope.launch { drawer.close() } }
            }
        },
    ) {
        androidx.compose.foundation.layout.Row(Modifier.fillMaxSize()) {
            val selected = when {
                place is Place.Folder -> RailPlace.AllNotes.ordinal
                else -> RailPlace.entries.indexOfFirst { it.place == place }
            }
            org.inkstead.inkdesign.InkNavigationRail(
                sections = RailPlace.entries.map {
                    org.inkstead.inkdesign.InkSection(stringResource(it.label), painterResource(it.icon), tag = "rail-${it.name}")
                },
                selected = selected,
                onSelect = { onPlace(RailPlace.entries[it].place) },
                width = 96.dp,
                divider = false,
                header = {
                    InkIconButton(
                        painterResource(R.drawable.ic_menu),
                        stringResource(R.string.rail_open_menu),
                        { scope.launch { drawer.open() } },
                        modifier = Modifier.testTag("openDrawer"),
                        tint = ink.onSurface,
                    )
                    androidx.compose.foundation.layout.Spacer(Modifier.height(8.dp))
                    // While the drawer shows, New is in its header instead.
                    if (!drawerShown) newButton()
                    androidx.compose.foundation.layout.Spacer(Modifier.height(8.dp))
                },
                modifier = Modifier.testTag("rail"),
            )
            Scaffold(
                topBar = {
                    FrameTopBar(title = placeTitle(place), onQuickOpen = onQuickOpen, onSearch = onSearch.takeIf { place != Place.Search }) {
                        // + (New flashcard) on Study (#185, decision 11A).
                        if (place == Place.Study) org.inkstead.app.study.NewFlashcardAction()
                    }
                },
                snackbarHost = { SnackbarHost(snackbar) },
                containerColor = ink.surface,
                modifier = Modifier.weight(1f),
            ) { padding ->
                Box(Modifier.padding(padding).fillMaxSize()) {
                    androidx.compose.runtime.CompositionLocalProvider(LocalNewInRail provides true) { content() }
                    // What keeps playing after leaving its notebook (R11).
                    org.inkstead.app.audio.LibraryMiniPlayer(
                        Modifier.align(Alignment.BottomCenter).padding(InkTokens.Spacing.s4).widthIn(max = 520.dp).fillMaxWidth(),
                    )
                }
            }
        }
    }
}

@Composable
private fun PhoneFrame(
    place: Place,
    content: @Composable () -> Unit,
    home: @Composable (toVoice: () -> Unit) -> Unit,
    snackbar: SnackbarHostState,
    onQuickOpen: () -> Unit,
    onSearch: () -> Unit,
    onBack: () -> Unit,
    onHome: () -> Unit,
    onOpenSettings: () -> Unit,
    settings: AppSettings,
    repository: InkRepository,
) {
    // Ali 2026-11-26: the phone opens on Notes for a new or empty library, then on the last tab used.
    var selected by rememberSaveable { mutableStateOf(PhoneTab.entries.firstOrNull { it.name == settings.phoneTab } ?: PhoneTab.Notes) }
    var startChecked by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        if (startChecked) return@LaunchedEffect
        startChecked = true
        if (selected != PhoneTab.Notes) {
            // Off the main thread, as the Notes home reads it (the library opens here if it isn't yet).
            val empty = runCatching { repository.io { listFolder("", SortOrder.Default).isEmpty() } }.getOrDefault(false)
            if (empty) selected = PhoneTab.Notes
        }
    }
    LaunchedEffect(selected) { settings.phoneTab = selected.name }
    // A place with its own tab (an app link to Tasks) selects that tab, so the bottom bar does
    // not show Notes over the Tasks screen.
    LaunchedEffect(place) {
        if (place == Place.Tasks) selected = PhoneTab.Tasks
    }
    val scope = rememberCoroutineScope()
    val ink = LocalInkColors.current
    // Five tabs and no drawer (decision P8 A); the Notes tab opens on its home (#255), which
    // draws its own search bar instead of the top app bar.
    val atHome = selected == PhoneTab.Notes && place == Place.Home
    Scaffold(
        topBar = {
            // While the library selects, its own toolbar (3 selected, Select all, Done) takes the bar's place (`f1_select_phone`).
            if (!atHome && !PhoneBars.selecting) {
                FrameTopBar(
                    title = if (selected == PhoneTab.Notes) placeTitle(place) else stringResource(selected.label),
                    onBack = if (selected == PhoneTab.Notes) onBack else null,
                    onQuickOpen = onQuickOpen,
                    // No Search button while Search is open (`f5_search`).
                    onSearch = onSearch.takeIf { place != Place.Search },
                    // Flow 1 (`f9_today_phone`): Settings sits on Today's top bar, not on the Notes home.
                    onSettings = if (selected == PhoneTab.Today) onOpenSettings else null,
                ) {
                    // + (New flashcard) on the Study tab (#185, decision 11A).
                    if (selected == PhoneTab.Study) org.inkstead.app.study.NewFlashcardAction()
                }
            }
        },
        bottomBar = {
            // While the library selects, its action bar takes this place (#313).
            if (!PhoneBars.selecting) Column {
                // What keeps playing after leaving its notebook sits above the tabs (R11).
                org.inkstead.app.audio.LibraryMiniPlayer(Modifier.fillMaxWidth().padding(horizontal = InkTokens.Spacing.s3).padding(bottom = InkTokens.Spacing.s2))
                NavigationBar(modifier = Modifier.testTag("bottomBar"), containerColor = ink.surfaceRaised) {
                    PhoneTab.entries.forEach { tab ->
                        NavigationBarItem(
                            selected = tab == selected,
                            onClick = {
                                // Notes again goes back to its home (M3: reselecting a destination).
                                if (tab == PhoneTab.Notes && selected == PhoneTab.Notes) onHome()
                                selected = tab
                            },
                            icon = { Icon(painterResource(tab.icon), contentDescription = null) },
                            label = { Text(stringResource(tab.label)) },
                        )
                    }
                }
            }
        },
        // Above New when a FAB is on screen (M3: a snackbar never covers the FAB).
        snackbarHost = { SnackbarHost(snackbar, Modifier.padding(bottom = if (PhoneBars.fabs > 0) SnackbarOverFab else 0.dp)) },
        containerColor = ink.surface,
    ) { padding ->
        // #312: New is a FAB on the phone screens that make things (P3 A).
        androidx.compose.runtime.CompositionLocalProvider(LocalNewAsFab provides true) {
            Box(Modifier.padding(padding).fillMaxSize()) {
                when (selected) {
                    PhoneTab.Notes -> if (atHome) home { selected = PhoneTab.Voice } else content()
                    PhoneTab.Today, PhoneTab.Tasks -> org.inkstead.app.knowledge.KnowledgePhoneTab(LocalInkRepository.current ?: return@Box, today = selected == PhoneTab.Today)
                    // M5: voice notes (AUD-07).
                    PhoneTab.Voice -> org.inkstead.app.speech.VoiceNotesScreen(LocalInkRepository.current ?: return@Box) { text -> scope.launch { snackbar.showSnackbar(text) } }
                    PhoneTab.Study -> org.inkstead.app.study.StudyScreen(
                        LocalInkRepository.current ?: return@Box,
                        snackbar,
                        onOpen = { org.inkstead.app.knowledge.KnowledgeNav.openPath(it.path, null) },
                        onOpenPath = { p, l -> org.inkstead.app.knowledge.KnowledgeNav.openPath(p, l) },
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun FrameTopBar(
    title: String,
    onBack: (() -> Unit)? = null,
    onQuickOpen: () -> Unit,
    onSearch: (() -> Unit)? = null,
    onSettings: (() -> Unit)? = null,
    /** The place's own actions, first in the bar: + (New flashcard) on Study (#185). */
    actions: @Composable () -> Unit = {},
) {
    val ink = LocalInkColors.current
    TopAppBar(
        title = { Text(title, style = MaterialTheme.typography.titleLarge, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis) },
        navigationIcon = {
            if (onBack != null) {
                // Mirrors itself in right-to-left (autoMirrored drawable).
                InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), onBack, modifier = Modifier.testTag("placeBack"))
            }
        },
        actions = {
            actions()
            if (onSearch != null) {
                InkIconButton(painterResource(R.drawable.ic_search), stringResource(R.string.search), onSearch, modifier = Modifier.testTag("topSearch"))
            }
            InkIconButton(painterResource(R.drawable.ic_quick_open), stringResource(R.string.quick_open), onQuickOpen, modifier = Modifier.testTag("quickOpen"))
            if (onSettings != null) {
                InkIconButton(painterResource(R.drawable.ic_settings), stringResource(R.string.settings), onSettings, modifier = Modifier.testTag("todaySettings"))
            }
        },
        colors = TopAppBarDefaults.topAppBarColors(
            containerColor = ink.surface,
            titleContentColor = ink.onSurface,
            actionIconContentColor = ink.onSurface,
            navigationIconContentColor = ink.onSurface,
        ),
    )
}

/** A simple full-screen look at an image in the library. */
@Composable
private fun ImagePreview(repository: InkRepository, item: LibraryItem, onDismiss: () -> Unit, onFailure: () -> Unit) {
    var bitmap by remember(repository, item.path) { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(repository, item.path) {
        val decoded = withContext(Dispatchers.IO) {
            repository.fileOf(item.path)?.let { file -> runCatching { BitmapFactory.decodeFile(file.path)?.asImageBitmap() }.getOrNull() }
        }
        if (decoded == null) onFailure() else bitmap = decoded
    }
    // Read in the parent composition. A new dialog can miss the first bitmap update while attaching its window.
    val image = bitmap ?: return
    InkDialog(onDismissRequest = onDismiss) {
        Image(image, contentDescription = item.name, contentScale = ContentScale.Fit, modifier = Modifier.testTag("imagePreview"))
    }
}

/** Stand-in for every place that has no screen yet. */
@Composable
fun PlaceholderScreen(modifier: Modifier = Modifier, text: String = stringResource(R.string.placeholder_empty)) {
    Box(contentAlignment = Alignment.Center, modifier = modifier.fillMaxSize()) {
        Text(
            text = text,
            style = MaterialTheme.typography.bodyLarge,
            color = LocalInkColors.current.onSurfaceMuted,
            modifier = Modifier.padding(InkTokens.Size.hitTarget),
        )
    }
}

@Preview(name = "Tablet", widthDp = 1280, heightDp = 800)
@Composable
private fun TabletPreview() {
    InksteadTheme { AppFrame(AppLayout.Sidebar) { CoreBridge.Version(CoreBridge.STUB_VERSION, false) } }
}

@Preview(name = "Phone, dark", widthDp = 390, heightDp = 844)
@Composable
private fun PhonePreview() {
    InksteadTheme(darkTheme = true) {
        AppFrame(AppLayout.BottomBar) { CoreBridge.Version(CoreBridge.STUB_VERSION, false) }
    }
}

/**
 * The documents during a predictive back swipe (P7; M3 Gestures, Predictive back): they shrink
 * to 90 % with the swipe, move a little away from the edge it started at and round their corners,
 * so the library shows around them. Let go early and they grow back.
 */
private fun Modifier.backPreview(exit: org.inkstead.app.editor.CanvasExit): Modifier = this.graphicsLayer {
    val p = exit.progress.coerceIn(0f, 1f)
    val scale = 1f - 0.1f * p
    scaleX = scale
    scaleY = scale
    translationX = (if (exit.fromLeft) 1f else -1f) * 8.dp.toPx() * p
    shape = androidx.compose.foundation.shape.RoundedCornerShape((28 * p).dp)
    clip = true
}
