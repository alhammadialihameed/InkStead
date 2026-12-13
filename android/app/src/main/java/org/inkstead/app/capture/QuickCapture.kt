// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.CanvasScreenState
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.NotebookEditorScreen
import org.inkstead.app.editor.addPendingPhoto
import org.inkstead.app.editor.removePendingPhoto
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.app.knowledge.KbChip
import org.inkstead.app.knowledge.KbEmpty
import org.inkstead.app.knowledge.KbIconButton
import org.inkstead.app.knowledge.KbNotice
import org.inkstead.app.knowledge.KbTopBar
import org.inkstead.app.knowledge.KnowledgeLinkActivity
import org.inkstead.app.knowledge.KnowledgeRoutes
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.know
import org.inkstead.app.knowledge.knowledge
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SortOrder
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.SystemBarIcons
import org.inkstead.app.ui.ThemeChoice

/**
 * The captures made while the device is locked. The lock-screen capture shows these and nothing
 * else of the library; the list is cleared once the device is unlocked.
 */
object LockedCaptures {
    val items = mutableStateListOf<LibraryItem>()

    /** Told when the device is unlocked, with the last capture made while it was locked. Main thread. */
    internal val onUnlock = LinkedHashSet<(LibraryItem?) -> Unit>()

    private var watching = false

    /** Listens for the unlock as long as the app runs, also after the capture screen has closed. */
    fun watch(context: Context) {
        if (watching) return
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = unlocked()
        }
        watching = runCatching {
            context.applicationContext.registerReceiver(receiver, IntentFilter(Intent.ACTION_USER_PRESENT), Context.RECEIVER_NOT_EXPORTED)
        }.isSuccess
    }

    /** The device is unlocked: the next time it's locked, the list starts empty. */
    internal fun unlocked() {
        val last = items.lastOrNull()
        items.clear()
        onUnlock.toList().forEach { it(last) }
    }
}

/**
 * Quick capture over the device's lock screen, by its setting. The manifest lets the activity show there, which the
 * notes role needs, so the activity itself decides each time it starts.
 */
internal enum class OverLockScreen(val shows: Boolean) {
    /** The device isn't locked. Once it is, this window must not stay over the lock screen. */
    NotLocked(false),

    /** Started on the lock screen, which the setting allows. */
    Allowed(true),

    /** The setting is off: nothing shows and nothing is written. */
    Refused(false),
    ;

    companion object {
        /** [wasUnlocked]: this screen was used on an unlocked device before, so it may show other notes. */
        fun of(deviceLocked: Boolean, allowed: Boolean, wasUnlocked: Boolean = false): OverLockScreen = when {
            !deviceLocked || wasUnlocked -> NotLocked
            allowed -> Allowed
            else -> Refused
        }
    }
}

/** Content access follows either lock. Only the device keyguard controls the activity's window. */
internal class QuickCaptureAccess(private val appLock: AppLockController, private val deviceLocked: () -> Boolean) {
    val restricted: Boolean get() = deviceLocked() || appLock.locked
}

/**
 * Quick capture (ORG-14): a new note or handwritten page in `Inbox/`, named after the time.
 * Started by the notes role (the stylus button and the lock screen), the widget, the tile and
 * the app shortcuts. Over the lock screen it is write-only: no library, no search, no other
 * notes, only what was captured since the device was locked.
 */
class QuickCaptureActivity : ComponentActivity() {
    /** Started on the lock screen, and the device hasn't been unlocked since. */
    private var overLock by mutableStateOf(false)
    private var keyguardActive by mutableStateOf(false)
    private val appLock by lazy { AppLockController.of(this) }
    private val captureAccess by lazy { QuickCaptureAccess(appLock) { keyguardActive } }
    private val onUnlock: (LibraryItem?) -> Unit = ::deviceUnlocked
    private var observingKeyguard = false
    private val keyguardEvents = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            updateKeyguard()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val settings = KnowledgeSettings.forApp(this)
        val keyguard = getSystemService(KeyguardManager::class.java)
        keyguardActive = keyguard?.isKeyguardLocked == true
        val wasUnlocked = savedInstanceState?.getBoolean(STATE_UNLOCKED) == true
        val over = OverLockScreen.of(keyguardActive, settings.bool(KnowledgeSettings.CAPTURE_LOCK_SCREEN), wasUnlocked)
        setShowWhenLocked(over.shows)
        // Before the library opens or anything is drawn.
        if (over == OverLockScreen.Refused) {
            finish()
            return
        }
        if (InkRepository.sharedOrNull() == null) {
            val app = applicationContext
            Thread({ runCatching { InkRepository.shared(app).library } }, "inkstead-capture").start()
        }
        // M9: with the app lock on and quick capture while locked off, Inkstead's lock screen
        // comes first (UI-26).
        if (!appLock.capturesWhileLocked) {
            startActivity(Intent(this, org.inkstead.app.MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            finish()
            return
        }
        if (!keyguardActive) LockedCaptures.items.clear()
        ContextCompat.registerReceiver(
            this,
            keyguardEvents,
            IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_SCREEN_ON)
                addAction(Intent.ACTION_USER_PRESENT)
            },
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        observingKeyguard = true
        overLock = over.shows
        if (overLock) {
            // Whatever "Open after unlocking" says: after the unlock this is an ordinary screen.
            LockedCaptures.watch(this)
            LockedCaptures.onUnlock += onUnlock
        }

        val notesRole = intent?.action == ACTION_CREATE_NOTE
        val link = intent?.dataString?.let(KnowledgeRoutes::parseLink) as? KnowledgeRoutes.Link.Capture
        val stylus = intent?.getBooleanExtra(EXTRA_USE_STYLUS_MODE, false) == true
        val kind = when {
            link != null -> link.kind
            stylus -> "notebook"
            else -> settings[KnowledgeSettings.CAPTURE_TYPE].takeIf { it == "notebook" || it == "note" } ?: "note"
        }
        val via = when {
            notesRole -> "notes-role"
            link != null -> link.via
            else -> "shortcut"
        }
        enableEdgeToEdge()
        setContent {
            val camera = rememberActivityPhotoCapture()
            val appSettings = remember { AppSettings.forApp(this) }
            val dark = when (appSettings.theme) {
                ThemeChoice.System -> isSystemInDarkTheme()
                ThemeChoice.Light, ThemeChoice.Paper -> false
                ThemeChoice.Dark -> true
            }
            CompositionLocalProvider(
                LocalAppSettings provides appSettings, LocalActivityPhotoCapture provides camera,
                org.inkstead.inkdesign.LocalLumenSelection provides appSettings.lumen.anyOn,
            ) {
                InksteadTheme(darkTheme = dark, paper = appSettings.theme == ThemeChoice.Paper) {
                    SystemBarIcons(window)
                    QuickCaptureScreen(
                        kind = kind,
                        via = via,
                        access = captureAccess,
                        overKeyguard = { overLock },
                        openRepository = { InkRepository.shared(this@QuickCaptureActivity).also { it.library } },
                        firstTime = savedInstanceState == null,
                        onOpenInApp = ::openInApp,
                        onClose = ::finish,
                    )
                }
            }
        }
    }

    /** Opens the current capture in the app once neither lock restricts access. */
    private fun openInApp(item: LibraryItem) {
        if (isFinishing || captureAccess.restricted) return
        val link = item.notebookId?.let(KnowledgeRoutes::openNotebookLink) ?: KnowledgeRoutes.openLink(item.path)
        startActivity(
            Intent(Intent.ACTION_VIEW, Uri.parse(link))
                .setClass(this, KnowledgeLinkActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        finish()
    }

    /**
     * The device was unlocked: this screen keeps working, but never shows over the lock screen again, and what is
     * written from now on isn't in [LockedCaptures]. With `quickCapture.openAfterUnlock` on, [last] opens in the app.
     */
    private fun deviceUnlocked(last: LibraryItem?) {
        keyguardActive = false
        if (!overLock) return
        overLock = false
        setShowWhenLocked(false)
        if (last != null && KnowledgeSettings.forApp(this).bool(KnowledgeSettings.CAPTURE_OPEN_AFTER)) openInApp(last)
    }

    override fun onStart() {
        super.onStart()
        appLock.returned()
        updateKeyguard()
    }

    override fun onResume() {
        super.onResume()
        updateKeyguard()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (observingKeyguard) updateKeyguard()
    }

    override fun onStop() {
        appLock.left()
        super.onStop()
    }

    private fun updateKeyguard() {
        keyguardActive = getSystemService(KeyguardManager::class.java)?.isKeyguardLocked == true
        if (overLock && !keyguardActive) LockedCaptures.unlocked()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(STATE_UNLOCKED, !overLock)
    }

    override fun onDestroy() {
        if (observingKeyguard) unregisterReceiver(keyguardEvents)
        LockedCaptures.onUnlock -= onUnlock
        super.onDestroy()
    }

    companion object {
        private const val STATE_UNLOCKED = "unlocked"
        const val ACTION_CREATE_NOTE = "android.intent.action.CREATE_NOTE"
        const val EXTRA_USE_STYLUS_MODE = "android.intent.extra.USE_STYLUS_MODE"

        /** An intent that starts a capture of [kind] from [via]. */
        fun intent(context: Context, kind: String, via: String): Intent =
            Intent(Intent.ACTION_VIEW, Uri.parse(KnowledgeRoutes.captureLink(kind, via)))
                .setClass(context, QuickCaptureActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
}

@Composable
internal fun QuickCaptureScreen(
    kind: String,
    via: String,
    access: QuickCaptureAccess,
    /** Read when saving or restoring a capture in the device's lock-screen session. */
    overKeyguard: () -> Boolean,
    openRepository: () -> InkRepository,
    firstTime: Boolean,
    onOpenInApp: (LibraryItem) -> Unit,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val restricted = access.restricted
    val deviceSession = overKeyguard()
    val photoCanvas = remember { mutableStateOf<CanvasScreenState?>(null) }
    var repository by remember { mutableStateOf<InkRepository?>(null) }
    var current by remember { mutableStateOf<LibraryItem?>(null) }
    // A library notebook reached by Retry is visible only while unlocked and is never restored as the capture.
    var photoPreview by remember(restricted) { mutableStateOf<LibraryItem?>(null) }
    var currentNotebookId by rememberSaveable { mutableStateOf<String?>(null) }
    var currentTextPath by rememberSaveable { mutableStateOf<String?>(null) }
    LaunchedEffect(current) {
        current?.let { item ->
            currentNotebookId = item.notebookId
            currentTextPath = item.path.takeIf { item.notebookId == null }
        }
    }
    var failed by remember { mutableStateOf(false) }
    var showFolderPicker by remember { mutableStateOf(false) }
    var folderList by remember { mutableStateOf<List<String>>(emptyList()) }
    val movedTemplate = stringResource(R.string.capture_moved_to_folder)
    val libraryRootName = stringResource(R.string.library)

    fun capture(repo: InkRepository, what: String) {
        scope.launch {
            runCatching { repo.know { quickCapture(what, via) } }
                .onSuccess {
                    repo.changed()
                    if (overKeyguard()) LockedCaptures.items.add(it)
                    photoPreview = null
                    current = it
                }
                .onFailure { failed = true }
        }
    }

    val camera = LocalActivityPhotoCapture.current
    val captureResult = camera?.result?.value?.takeIf { it.target == PendingPhotos.CAPTURE }
    suspend fun addPhoto(repo: InkRepository, photo: PendingPhotos.Photo): LibraryItem? {
        if (photo.target != PendingPhotos.CAPTURE) return null
        val item = withContext(Dispatchers.IO) {
            runCatching {
                PhotoCapture.addWaitingPhoto(context, repo, photo) { repo.knowledge.quickCapture("notebook", via) }
            }.getOrNull()
        } ?: return null
        repo.changed()
        return item
    }

    suspend fun retryPhoto(repo: InkRepository, photo: PendingPhotos.Photo) {
        val latest = withContext(Dispatchers.IO) { PendingPhotos.find(context, photo.id) } ?: return
        if (access.restricted || latest.library != repo.libraryRoot || !latest.taken) return
        when (latest.target) {
            PendingPhotos.CAPTURE -> {
                val imported = addPhoto(repo, latest)
                if (imported != null && !access.restricted) photoPreview = imported
            }
            PendingPhotos.NOTEBOOK -> {
                val notebookId = latest.into ?: return
                val canvas = photoCanvas.value
                if (canvas != null && (photoPreview ?: current)?.notebookId == notebookId && canvas.canvas.editor.notebookId == notebookId) {
                    addPendingPhoto(context, canvas, repo.libraryRoot, latest)
                } else {
                    // Let the main app apply its normal notebook locks before the photo is retried there.
                    val destination = runCatching { repo.io { notebookItem(notebookId) } }.getOrNull()
                    withContext(Dispatchers.Main) {
                        if (access.restricted) return@withContext
                        if (destination != null) onOpenInApp(destination)
                        else Toast.makeText(context, R.string.toast_cannot_open, Toast.LENGTH_SHORT).show()
                    }
                }
            }
        }
    }

    LaunchedEffect(repository, captureResult) {
        val repo = repository ?: return@LaunchedEffect
        val kept = captureResult ?: return@LaunchedEffect
        PendingPhotos.addOnce(kept) {
            val latest = withContext(Dispatchers.IO) { PendingPhotos.find(context, kept.id) } ?: return@addOnce
            val item = addPhoto(repo, latest) ?: return@addOnce
            if (latest.captureNotebookId == null) {
                if (overKeyguard() && LockedCaptures.items.none { it.notebookId == item.notebookId }) LockedCaptures.items.add(item)
                photoPreview = null
                current = item
            } else if (!access.restricted) {
                photoPreview = item
            }
        }
        camera?.consume?.invoke(kept)
    }

    LaunchedEffect(Unit) {
        val repo = runCatching { withContext(Dispatchers.IO) { openRepository() } }.getOrNull()
        if (repo == null) {
            failed = true
            return@LaunchedEffect
        }
        repository = repo
        // A recreated activity (rotation) keeps the capture it already made.
        // Over the lock screen only one made since the device was locked.
        val notebookId = currentNotebookId
        val kept = when {
            firstTime -> null
            overKeyguard() -> LockedCaptures.items.firstOrNull {
                if (notebookId != null) it.notebookId == notebookId else it.path == currentTextPath
            } ?: LockedCaptures.items.lastOrNull()
            notebookId != null -> runCatching { repo.io { notebookItem(notebookId) } }.getOrNull()
            else -> currentTextPath?.let { path -> runCatching { repo.io { item(path).takeIf { it.kind == ItemKind.Note } } }.getOrNull() }
        }
        if (kept != null) current = kept else capture(repo, kind)
    }

    Column(
        Modifier
            .fillMaxSize()
            .background(ink.surface)
            .safeDrawingPadding()
            .testTag("quickCapture"),
    ) {
        val item = photoPreview ?: current
        val repo = repository
        KbTopBar(
            title = item?.name ?: stringResource(R.string.kb_quick_capture),
            subtitle = stringResource(if (restricted) R.string.kb_capture_locked else R.string.kb_quick_capture),
            onBack = onClose,
        ) {
            if (repo != null) {
                KbIconButton(R.drawable.ic_kb_pen, stringResource(R.string.kb_capture_write), tag = "captureWrite") { capture(repo, "notebook") }
                KbIconButton(R.drawable.ic_kb_keyboard, stringResource(R.string.kb_capture_type), tag = "captureType") { capture(repo, "note") }
                KbIconButton(R.drawable.ic_camera, stringResource(R.string.kb_capture_photo), tag = "capturePhoto") {
                    camera?.take?.invoke(repo.libraryRoot, PendingPhotos.CAPTURE, null) { }
                }
            }
            if (item != null && !restricted) {
                KbIconButton(R.drawable.ic_folder, stringResource(R.string.capture_move_to_folder), tag = "captureMoveFolder") {
                    if (repo != null) {
                        scope.launch {
                            folderList = withContext(Dispatchers.IO) { QuickCaptureFolderRouting.listFolders(repo.library) }
                            showFolderPicker = true
                        }
                    }
                }
                KbIconButton(R.drawable.ic_kb_inbox, stringResource(R.string.kb_capture_open_in_app), tag = "captureOpen") { onOpenInApp(item) }
            }
        }
        if (repo != null && !restricted) {
            QuickCaptureWaitingPhotos(
                repo.libraryRoot,
                onTryAgain = { photo -> retryPhoto(repo, photo) },
                onRemove = { photo ->
                    if (!access.restricted) scope.launch { removePendingPhoto(context, photo) }
                },
                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                openNotebookId = photoCanvas.value?.canvas?.editor?.notebookId?.takeIf { it == item?.notebookId },
            )
        }
        if (restricted) {
            KbNotice(stringResource(R.string.kb_capture_locked_body), Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2))
            if (deviceSession && LockedCaptures.items.size > 1) {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                    modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = Spacing.s4, vertical = Spacing.s1),
                ) {
                    LockedCaptures.items.forEach { captured ->
                        KbChip(
                            captured.name,
                            selected = captured.path == item?.path,
                            icon = if (captured.notebookId != null) R.drawable.ic_kb_pen else R.drawable.ic_kb_keyboard,
                        ) { current = captured }
                    }
                }
            }
        }
        Box(Modifier.weight(1f).fillMaxWidth()) {
            when {
                failed -> KbEmpty(stringResource(R.string.kb_capture_failed), stringResource(R.string.kb_capture_failed_body), Modifier.align(Alignment.Center))
                item == null || repo == null -> CircularProgressIndicator(Modifier.align(Alignment.Center))
                item.notebookId != null -> CompositionLocalProvider(LocalQuickCapturePhotoCanvas provides photoCanvas) {
                    CaptureNotebook(repo, item.notebookId, restricted, onClose)
                }
                else -> CaptureText(repo, item.path)
            }
        }
    }
    if (showFolderPicker && !restricted) {
        val activeItem = photoPreview ?: current
        val repo = repository
        if (activeItem != null && repo != null) {
            InkAlertDialog(
                onDismissRequest = { showFolderPicker = false },
                modifier = Modifier.testTag("captureFolderPicker"),
                title = { Text(stringResource(R.string.capture_move_to_folder)) },
                text = {
                    LazyColumn(Modifier.fillMaxWidth().heightIn(max = 320.dp)) {
                        items(folderList, key = { it }) { folderPath ->
                            val label = folderPath.ifEmpty { libraryRootName }
                            Text(
                                label,
                                style = MaterialTheme.typography.bodyLarge,
                                color = ink.onSurface,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        showFolderPicker = false
                                        scope.launch {
                                            val moved = runCatching {
                                                repo.io { moveItem(activeItem.path, folderPath) }
                                            }.getOrNull()
                                            if (moved != null) {
                                                repo.changed()
                                                if (photoPreview != null) photoPreview = moved else current = moved
                                                Toast.makeText(context, String.format(movedTemplate, label), Toast.LENGTH_SHORT).show()
                                            }
                                        }
                                    }
                                    .padding(vertical = Spacing.s3),
                            )
                        }
                    }
                },
                confirmButton = {},
                dismissButton = {
                    InkButton(stringResource(R.string.cancel), { showFolderPicker = false }, style = InkButtonStyle.Quiet)
                },
            )
        }
    }
}

/** Folder routing helper for quick capture ("Move to a folder", Flow 13). Pure logic tested on JVM. */
object QuickCaptureFolderRouting {
    /** Computes the destination path when moving [currentPath] into [targetFolder] (empty = root). */
    fun destinationPath(currentPath: String, targetFolder: String): String {
        val name = currentPath.substringAfterLast('/')
        val cleanFolder = targetFolder.trim('/')
        return if (cleanFolder.isEmpty()) name else "$cleanFolder/$name"
    }

    /** Lists the library root (`""`) followed by all subfolders in sorted order. */
    fun listFolders(library: InkLibraryHandle): List<String> {
        val result = ArrayList<String>()
        result.add("")
        fun walk(parent: String) {
            val children = runCatching { library.listFolder(parent, SortOrder.Default) }.getOrDefault(emptyList())
            for (child in children) {
                if (child.kind == ItemKind.Folder) {
                    result.add(child.path)
                    walk(child.path)
                }
            }
        }
        walk("")
        return result.distinct()
    }
}

/** A notebook photo can be recovered here even when its notebook is no longer open. */
@Composable
internal fun QuickCaptureWaitingPhotos(
    library: String,
    onTryAgain: suspend (PendingPhotos.Photo) -> Unit,
    onRemove: (PendingPhotos.Photo) -> Unit,
    modifier: Modifier = Modifier,
    openNotebookId: String? = null,
) {
    val photos = rememberWaitingPhotos(library, setOf(PendingPhotos.CAPTURE, PendingPhotos.NOTEBOOK)).distinctBy { it.id }
    WaitingPhotosLines(photos, onTryAgain, onRemove, modifier, retryLabel = { photo ->
        when {
            photo.target == PendingPhotos.CAPTURE -> R.string.photo_waiting_try_again
            photo.into == null -> null
            photo.into == openNotebookId -> R.string.photo_waiting_try_again
            else -> R.string.kb_capture_open_in_app
        }
    })
}

internal val LocalCaptureLocked = compositionLocalOf { false }
internal val LocalQuickCapturePhotoCanvas = staticCompositionLocalOf<MutableState<CanvasScreenState?>?> { null }

@Composable
internal fun CaptureNotebook(repository: InkRepository, notebookId: String, locked: Boolean, onClose: () -> Unit) {
    val controller = remember(notebookId) { runCatching { repository.openEditor(notebookId) }.getOrNull() }
    DisposableEffect(controller) {
        onDispose {
            controller?.close()
            repository.changed()
        }
    }
    if (controller == null) {
        KbEmpty(stringResource(R.string.kb_capture_failed), stringResource(R.string.kb_capture_failed_body))
        return
    }
    // Keep the capture open, but drop the editor's transient UI and its jobs on either lock transition.
    // A search, deck picker, or dialog from the previous access state must never stay open or reappear.
    key(locked) {
        CompositionLocalProvider(
            LocalInkRepository provides repository.takeUnless { locked },
            LocalCaptureLocked provides locked,
        ) {
            NotebookEditorScreen(controller = controller, onBack = onClose, photoLibraryRoot = repository.libraryRoot)
        }
    }
}

/** A plain text page for a typed capture, in the reading font, saved as it is typed. */
@Composable
private fun CaptureText(repository: InkRepository, path: String) {
    val ink = LocalInkColors.current
    val opened = remember(path) { runCatching { repository.openNote(path) {} }.getOrNull() }
    if (opened == null) {
        KbEmpty(stringResource(R.string.kb_capture_failed), stringResource(R.string.kb_capture_failed_body))
        return
    }
    val (session, saver) = opened
    DisposableEffect(session) {
        onDispose {
            saver.shutdown()
            repository.changed()
        }
    }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, session) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_PAUSE) session.flush() }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    var value by remember(session) { mutableStateOf(TextFieldValue(session.text, TextRange(session.text.length))) }
    val focus = remember { FocusRequester() }
    LaunchedEffect(session) { runCatching { focus.requestFocus() } }
    BasicTextField(
        value = value,
        onValueChange = {
            value = it
            session.edit(it.text)
        },
        textStyle = MaterialTheme.typography.bodyLarge.copy(
            fontFamily = ReadingFont,
            color = ink.onSurface,
            textDirection = TextDirection.Content,
        ),
        cursorBrush = SolidColor(ink.accent),
        modifier = Modifier
            .fillMaxSize()
            .imePadding()
            .padding(horizontal = Spacing.s6, vertical = Spacing.s4)
            .focusRequester(focus)
            .testTag("captureText"),
    )
}
