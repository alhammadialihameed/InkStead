// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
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
import androidx.core.content.FileProvider
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.canvas.CanvasImages
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.NotebookEditorScreen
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
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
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

/**
 * Quick capture (ORG-14): a new note or handwritten page in `Inbox/`, named after the time.
 * Started by the notes role (the stylus button and the lock screen), the widget, the tile and
 * the app shortcuts. Over the lock screen it is write-only: no library, no search, no other
 * notes, only what was captured since the device was locked.
 */
class QuickCaptureActivity : ComponentActivity() {
    /** Started on the lock screen, and the device hasn't been unlocked since. */
    private var overLock by mutableStateOf(false)
    private val onUnlock: (LibraryItem?) -> Unit = ::deviceUnlocked

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val settings = KnowledgeSettings.forApp(this)
        val keyguard = getSystemService(KeyguardManager::class.java)
        val locked = keyguard?.isKeyguardLocked == true
        val wasUnlocked = savedInstanceState?.getBoolean(STATE_UNLOCKED) == true
        val over = OverLockScreen.of(locked, settings.bool(KnowledgeSettings.CAPTURE_LOCK_SCREEN), wasUnlocked)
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
        val appLock = org.inkstead.app.encryption.AppLockController.of(this)
        if (!appLock.capturesWhileLocked) {
            startActivity(Intent(this, org.inkstead.app.MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            finish()
            return
        }
        if (!locked) LockedCaptures.items.clear()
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
            val appSettings = remember { AppSettings.forApp(this) }
            val dark = when (appSettings.theme) {
                ThemeChoice.System -> isSystemInDarkTheme()
                ThemeChoice.Light, ThemeChoice.Paper -> false
                ThemeChoice.Dark -> true
            }
            CompositionLocalProvider(LocalAppSettings provides appSettings) {
                InksteadTheme(darkTheme = dark, paper = appSettings.theme == ThemeChoice.Paper) {
                    QuickCaptureScreen(
                        kind = kind,
                        via = via,
                        locked = overLock,
                        stillLocked = { overLock },
                        firstTime = savedInstanceState == null,
                        onOpenInApp = ::openInApp,
                        onClose = ::finish,
                    )
                }
            }
        }
    }

    /** Opens [item] in the app, asking to unlock first when the device is locked. */
    private fun openInApp(item: LibraryItem) {
        val keyguard = getSystemService(KeyguardManager::class.java)
        // Once: after the person unlocked for it, the unlock is announced too.
        val go = {
            if (!isFinishing) {
                startActivity(
                    Intent(Intent.ACTION_VIEW, Uri.parse(KnowledgeRoutes.openLink(item.path)))
                        .setClass(this, KnowledgeLinkActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                finish()
            }
        }
        if (keyguard?.isKeyguardLocked == true) {
            keyguard.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = go()
            })
        } else {
            go()
        }
    }

    /**
     * The device was unlocked: this screen keeps working, but never shows over the lock screen again, and what is
     * written from now on isn't in [LockedCaptures]. With `quickCapture.openAfterUnlock` on, [last] opens in the app.
     */
    private fun deviceUnlocked(last: LibraryItem?) {
        if (!overLock) return
        overLock = false
        setShowWhenLocked(false)
        if (last != null && KnowledgeSettings.forApp(this).bool(KnowledgeSettings.CAPTURE_OPEN_AFTER)) openInApp(last)
    }

    override fun onStart() {
        super.onStart()
        // In case the unlock's announcement comes late.
        if (overLock && getSystemService(KeyguardManager::class.java)?.isKeyguardLocked == false) LockedCaptures.unlocked()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(STATE_UNLOCKED, !overLock)
    }

    override fun onDestroy() {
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
private fun QuickCaptureScreen(
    kind: String,
    via: String,
    locked: Boolean,
    /** Read when a capture is done: the device may have been unlocked meanwhile. */
    stillLocked: () -> Boolean,
    firstTime: Boolean,
    onOpenInApp: (LibraryItem) -> Unit,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var repository by remember { mutableStateOf<InkRepository?>(null) }
    var current by remember { mutableStateOf<LibraryItem?>(null) }
    // For when the activity is made again (a rotation) on an unlocked device.
    var currentPath by rememberSaveable { mutableStateOf<String?>(null) }
    LaunchedEffect(current) { current?.let { currentPath = it.path } }
    var failed by remember { mutableStateOf(false) }

    fun capture(repo: InkRepository, what: String) {
        scope.launch {
            runCatching { repo.know { quickCapture(what, via) } }
                .onSuccess {
                    repo.changed()
                    if (stillLocked()) LockedCaptures.items.add(it)
                    current = it
                }
                .onFailure { failed = true }
        }
    }

    // "Photo": the camera writes into a file, which becomes the first page of a new notebook. The photo is found by
    // its record (PendingPhotos), not by a path kept in memory, so a screen or a process made again still adds it,
    // to the one notebook it made (CAP-2). It is deleted only after that notebook's save (CAP-1); otherwise it waits
    // under the top bar, with Try again and Remove.
    var cameraPhoto by rememberSaveable { mutableStateOf<String?>(null) }
    var cameraBack by rememberSaveable { mutableStateOf<String?>(null) }
    // Over the lock screen only the photos taken on this screen are shown, never other waiting photos.
    var takenHere by rememberSaveable { mutableStateOf(listOf<String>()) }
    val takePhoto = rememberTakePicture(
        onDenied = {
            cameraBack = cameraPhoto
            cameraPhoto = null
        },
    ) { _ ->
        cameraBack = cameraPhoto
        cameraPhoto = null
    }
    suspend fun addPhoto(repo: InkRepository, photo: PendingPhotos.Photo) {
        val item = withContext(Dispatchers.IO) {
            val latest = PendingPhotos.find(context, photo.id) ?: return@withContext null
            runCatching {
                PhotoCapture.addWaitingPhoto(context, repo, latest) { repo.knowledge.quickCapture("notebook", via) }
            }.getOrNull()
        } ?: return
        repo.changed()
        if (stillLocked() && LockedCaptures.items.none { it.path == item.path }) LockedCaptures.items.add(item)
        current = item
    }
    LaunchedEffect(repository, cameraBack) {
        val repo = repository ?: return@LaunchedEffect
        // The photo as it was when the camera started: its record may have gone meanwhile (a camera that came back late).
        val started = PendingPhotos.decode(cameraBack) ?: return@LaunchedEffect
        val kept = withContext(Dispatchers.IO) {
            runCatching { PendingPhotos.cameraDone(context, started) }.getOrNull()
        }
        if (kept != null) PendingPhotos.addOnce(kept) { addPhoto(repo, kept) }
        cameraBack = null
    }

    LaunchedEffect(Unit) {
        val repo = runCatching { withContext(Dispatchers.IO) { InkRepository.shared(context).also { it.library } } }.getOrNull()
        if (repo == null) {
            failed = true
            return@LaunchedEffect
        }
        repository = repo
        // A recreated activity (rotation) keeps the capture it already made.
        // Over the lock screen only one made since the device was locked.
        val kept = when {
            firstTime -> null
            stillLocked() -> LockedCaptures.items.lastOrNull()
            else -> currentPath?.let { path -> runCatching { repo.io { item(path) } }.getOrNull() }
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
        val item = current
        val repo = repository
        KbTopBar(
            title = item?.name ?: stringResource(R.string.kb_quick_capture),
            subtitle = stringResource(if (locked) R.string.kb_capture_locked else R.string.kb_quick_capture),
            onBack = onClose,
        ) {
            if (repo != null) {
                KbIconButton(R.drawable.ic_kb_pen, stringResource(R.string.kb_capture_write), tag = "captureWrite") { capture(repo, "notebook") }
                KbIconButton(R.drawable.ic_kb_keyboard, stringResource(R.string.kb_capture_type), tag = "captureType") { capture(repo, "note") }
                KbIconButton(R.drawable.ic_camera, stringResource(R.string.kb_capture_photo), tag = "capturePhoto") {
                    val f = CanvasImages.cameraFile(context)
                    scope.launch {
                        // The record is written before the camera starts.
                        val photo = withContext(Dispatchers.IO) {
                            runCatching { PendingPhotos.begin(context, f, PendingPhotos.CAPTURE, repo.libraryRoot) }.getOrNull()
                        } ?: return@launch
                        cameraPhoto = PendingPhotos.encode(photo)
                        takenHere = takenHere + photo.id
                        takePhoto(FileProvider.getUriForFile(context, context.packageName + ".files", f))
                    }
                }
            }
            if (item != null) {
                KbIconButton(R.drawable.ic_kb_inbox, stringResource(R.string.kb_capture_open_in_app), tag = "captureOpen") { onOpenInApp(item) }
            }
        }
        if (repo != null) {
            WaitingPhotosLines(
                // Notebook photos too: one whose notebook is gone or never opened again can still be added from here.
                (rememberWaitingPhotos(repo.libraryRoot, PendingPhotos.CAPTURE) + rememberWaitingPhotos(repo.libraryRoot, PendingPhotos.NOTEBOOK).filter { it.target != PendingPhotos.FOUND })
                    .filter { !locked || it.id in takenHere },
                onTryAgain = { photo -> addPhoto(repo, photo) },
                onRemove = { photo -> scope.launch { withContext(Dispatchers.IO) { runCatching { PendingPhotos.remove(context, photo) } } } },
                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
            )
        }
        if (locked) {
            KbNotice(stringResource(R.string.kb_capture_locked_body), Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2))
            if (LockedCaptures.items.size > 1) {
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
                item.notebookId != null -> CaptureNotebook(repo, item.notebookId, locked, onClose)
                else -> CaptureText(repo, item.path)
            }
        }
    }
}

internal val LocalCaptureLocked = compositionLocalOf { false }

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
    CompositionLocalProvider(
        LocalInkRepository provides repository.takeUnless { locked },
        LocalCaptureLocked provides locked,
    ) {
        NotebookEditorScreen(controller = controller, onBack = onClose, photoLibraryRoot = repository.libraryRoot)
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
