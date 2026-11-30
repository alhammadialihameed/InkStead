// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Bundle
import android.view.KeyEvent
import android.view.KeyboardShortcutGroup
import android.view.Menu
import android.view.MotionEvent
import android.view.View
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
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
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
import org.inkstead.app.editor.NotebookEditorScreen
import org.inkstead.app.editor.PenPrefs
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.knowledge.KbChip
import org.inkstead.app.knowledge.KbEmpty
import org.inkstead.app.knowledge.KbIconButton
import org.inkstead.app.knowledge.KbNotice
import org.inkstead.app.knowledge.KbTopBar
import org.inkstead.app.knowledge.KnowledgeLinkActivity
import org.inkstead.app.knowledge.KnowledgeRoutes
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.know
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.ThemeChoice

/**
 * Quick capture (ORG-14): a new note or handwritten page in `Inbox/`, named after the time.
 * Started by the notes role (the stylus button and the lock screen), the widget, the tile and
 * the app shortcuts.
 *
 * While the device or Inkstead is locked, or Inkstead's lock is due, it shows only the new note, in
 * [LimitedPage] or [LimitedText]. Both locks are read again at every start, resume, new intent, change of
 * window focus, first touch and key, and before a finished capture shows. The full editor never turns
 * into the limited page: when anything locks, it is hidden, saved to its own note and closed.
 */
class QuickCaptureActivity : ComponentActivity() {
    private enum class Shown { Nothing, Full, Limited }

    /** What this screen was started for. A limited screen stays limited after an unlock. */
    private var shown by mutableStateOf(Shown.Nothing)

    /** Something is locked now, so nothing but this lock's captures may show. */
    private var locked by mutableStateOf(false)

    /** This lock's captures ([LockedCaptures.session]) that a limited screen belongs to. */
    private var session = 0

    /** The full editor counts as one of the app's windows, from its start to its stop. */
    private var inFront = false
    private val onDeviceUnlocked: (LibraryItem?) -> Unit = ::deviceUnlocked

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The manifest lets this activity show over the device's lock, which the notes role needs. So first it doesn't.
        setShowWhenLocked(false)
        val locks = CaptureLocks.read(this)
        LockedCaptures.check(locks)
        val before = savedInstanceState?.getString(STATE_SHOWN)
        val next = when (locks.access) {
            CaptureAccess.Refused -> Shown.Nothing
            // Made again while it was the full editor: that doesn't come back over a lock, nor as the limited page.
            CaptureAccess.Limited -> if (before == Shown.Full.name || before == UNLOCKED) Shown.Nothing else Shown.Limited
            CaptureAccess.Full -> if (before == Shown.Limited.name || before == UNLOCKED) Shown.Limited else Shown.Full
        }
        if (next == Shown.Nothing) {
            // Before the library opens or anything is drawn.
            close(locks)
            return
        }
        shown = next
        locked = locks.access == CaptureAccess.Limited
        session = LockedCaptures.session
        setShowWhenLocked(locks.deviceLocked == true && shown == Shown.Limited)
        if (shown == Shown.Limited) {
            LockWatch.start(this)
            LockedCaptures.onDeviceUnlocked += onDeviceUnlocked
        }
        if (InkRepository.sharedOrNull() == null) {
            val app = applicationContext
            Thread({ runCatching { InkRepository.shared(app).library } }, "inkstead-capture").start()
        }

        val settings = KnowledgeSettings.forApp(this)
        val notesRole = intent?.action == ACTION_CREATE_NOTE
        val link = intent?.dataString?.let { runCatching { KnowledgeRoutes.parseLink(it) }.getOrNull() } as? KnowledgeRoutes.Link.Capture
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
                    if (shown != Shown.Nothing) {
                        QuickCaptureScreen(
                            kind = kind,
                            via = via,
                            limited = shown == Shown.Limited,
                            locked = locked,
                            firstTime = savedInstanceState == null,
                            startCapture = { if (check()) LockedCaptures.session else null },
                            captured = ::captured,
                            onOpenInApp = ::openInApp,
                            onClose = ::finish,
                        )
                    }
                }
            }
        }
    }

    /**
     * Reads both locks again. False when this screen may not show any more; it is hidden and closing then. Main thread.
     */
    private fun check(): Boolean {
        if (isFinishing || shown == Shown.Nothing) return false
        val locks = CaptureLocks.read(this)
        LockedCaptures.check(locks)
        val nowLocked = locks.access != CaptureAccess.Full
        val stays = when {
            locks.access == CaptureAccess.Refused -> false
            shown == Shown.Full -> !nowLocked
            // Another lock than the one its notes are from.
            else -> !nowLocked || LockedCaptures.session == session
        }
        if (!stays) {
            close(locks)
            return false
        }
        if (locks.deviceLocked != true) setShowWhenLocked(false)
        locked = nowLocked
        return true
    }

    /** Hides everything at once and closes. What was written is saved to its own note as the screen goes away. */
    private fun close(locks: CaptureLocks) {
        findViewById<View>(android.R.id.content)?.visibility = View.INVISIBLE
        setShowWhenLocked(false)
        shown = Shown.Nothing
        // Inkstead's own lock screen shows there, also when the locks can't be read. Over the device's lock nothing opens.
        if (locks.deviceLocked != true && (locks.appLocked != false || !locks.allowedByApp)) {
            startActivity(Intent(this, org.inkstead.app.MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
        finish()
    }

    /** A capture that started in [from] is done: whether it may show here. It is in the Inbox either way. */
    private fun captured(item: LibraryItem, from: Int): Boolean {
        if (!check()) return false
        return if (locked) LockedCaptures.add(item, from) else true
    }

    /** The device was unlocked: this screen never shows over its lock again. With that setting on, [last] opens in the app. */
    private fun deviceUnlocked(last: LibraryItem?) {
        setShowWhenLocked(false)
        // That lock is over. While Inkstead stays locked, its note doesn't show any more: the next check closes this screen.
        if (last != null && !isFinishing && KnowledgeSettings.forApp(this).bool(KnowledgeSettings.CAPTURE_OPEN_AFTER)) openInApp(last)
    }

    override fun onStart() {
        super.onStart()
        // The full editor is one of the app's windows. The limited page is over the lock, so it isn't.
        if (shown == Shown.Full) {
            inFront = true
            org.inkstead.app.encryption.AppLockController.of(this).returned(window = this)
        }
        check()
    }

    override fun onResume() {
        super.onResume()
        check()
    }

    override fun onStop() {
        if (inFront) {
            inFront = false
            org.inkstead.app.encryption.AppLockController.of(this).left(window = this)
        }
        super.onStop()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        check()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        check()
    }

    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        if (shown == Shown.Nothing || (ev.actionMasked == MotionEvent.ACTION_DOWN && !check())) return true
        return super.dispatchTouchEvent(ev)
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (shown == Shown.Nothing || (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0 && !check())) return true
        return super.dispatchKeyEvent(event)
    }

    /** No shortcuts on the limited page, and no list of them. */
    override fun dispatchKeyShortcutEvent(event: KeyEvent): Boolean = shown != Shown.Full || super.dispatchKeyShortcutEvent(event)

    override fun onProvideKeyboardShortcuts(data: MutableList<KeyboardShortcutGroup>?, menu: Menu?, deviceId: Int) {
        if (shown == Shown.Full) super.onProvideKeyboardShortcuts(data, menu, deviceId)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        // A limited screen that has seen an unlock doesn't show over a later lock either.
        outState.putString(STATE_SHOWN, if (shown == Shown.Limited && !locked) UNLOCKED else shown.name)
    }

    /** Opens [item] in the app, asking to unlock first when the device is locked. Inkstead's own lock holds it too. */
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

    override fun onDestroy() {
        LockedCaptures.onDeviceUnlocked -= onDeviceUnlocked
        super.onDestroy()
    }

    companion object {
        private const val STATE_SHOWN = "shown"
        private const val UNLOCKED = "unlocked"
        const val ACTION_CREATE_NOTE = "android.intent.action.CREATE_NOTE"
        const val EXTRA_USE_STYLUS_MODE = "android.intent.extra.USE_STYLUS_MODE"

        /** An intent that starts a capture of [kind] from [via]. */
        fun intent(context: Context, kind: String, via: String): Intent =
            Intent(Intent.ACTION_VIEW, Uri.parse(KnowledgeRoutes.captureLink(kind, via)))
                .setClass(context, QuickCaptureActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
}

/** Listens for the device's unlock as long as the app runs, also after the capture screen has closed. */
private object LockWatch {
    private var on = false

    fun start(context: Context) {
        if (on) return
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = LockedCaptures.deviceUnlocked()
        }
        on = runCatching {
            context.applicationContext.registerReceiver(receiver, IntentFilter(Intent.ACTION_USER_PRESENT), Context.RECEIVER_NOT_EXPORTED)
        }.isSuccess
    }
}

@Composable
private fun QuickCaptureScreen(
    kind: String,
    via: String,
    /** Only the one new note: see [LimitedPage]. */
    limited: Boolean,
    locked: Boolean,
    firstTime: Boolean,
    /** Before a capture: the lock's captures it belongs to, or null when nothing may be made now. */
    startCapture: () -> Int?,
    /** After a capture: whether it may show here. */
    captured: (LibraryItem, Int) -> Boolean,
    onOpenInApp: (LibraryItem) -> Unit,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var repository by remember { mutableStateOf<InkRepository?>(null) }
    var current by remember { mutableStateOf<LibraryItem?>(null) }
    var currentPath by rememberSaveable { mutableStateOf<String?>(null) }
    LaunchedEffect(current) { current?.let { currentPath = it.path } }
    var failed by remember { mutableStateOf(false) }
    // A page that couldn't be saved keeps its ink, and says so.
    var unsaved by remember { mutableStateOf(false) }

    fun capture(repo: InkRepository, what: String) {
        val from = startCapture() ?: return
        scope.launch {
            runCatching { repo.know { quickCapture(what, via) } }
                .onSuccess {
                    repo.changed()
                    if (captured(it, from)) current = it
                }
                .onFailure { failed = true }
        }
    }

    // "Photo": the camera writes into a file, which becomes the first page of a new notebook.
    var photoFile by remember { mutableStateOf<java.io.File?>(null) }
    val takePhoto = rememberTakePicture(onDenied = { photoFile?.delete(); photoFile = null }) { ok ->
        val f = photoFile
        photoFile = null
        val repo = repository
        if (!ok || f == null || repo == null) {
            f?.delete()
            return@rememberTakePicture
        }
        val from = startCapture()
        scope.launch {
            runCatching { withContext(Dispatchers.IO) { PhotoCapture.notebookWithPhoto(context, repo, f, via) } }
                .onSuccess {
                    repo.changed()
                    // Kept in the Inbox, also when it may not show here any more.
                    if (from != null && captured(it, from)) current = it
                }
                .onFailure { failed = true }
            f.delete()
        }
    }

    LaunchedEffect(Unit) {
        val repo = runCatching { withContext(Dispatchers.IO) { InkRepository.shared(context).also { it.library } } }.getOrNull()
        if (repo == null) {
            failed = true
            return@LaunchedEffect
        }
        repository = repo
        // A recreated activity (rotation) keeps the capture it already made. While something is locked, only one of
        // this lock's captures; the full editor opens its own note again.
        val kept = when {
            firstTime -> null
            locked -> LockedCaptures.items.lastOrNull()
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
                // The camera app can show other pictures, so a photo waits for the unlock.
                if (!locked) {
                    KbIconButton(R.drawable.ic_camera, stringResource(R.string.kb_capture_photo), tag = "capturePhoto") {
                        val f = CanvasImages.cameraFile(context)
                        photoFile = f
                        takePhoto(FileProvider.getUriForFile(context, context.packageName + ".files", f))
                    }
                }
            }
            if (item != null) {
                KbIconButton(R.drawable.ic_kb_inbox, stringResource(R.string.kb_capture_open_in_app), tag = "captureOpen") { onOpenInApp(item) }
            }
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
        if (unsaved) KbNotice(stringResource(R.string.toast_save_failed), Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2))
        Box(Modifier.weight(1f).fillMaxWidth()) {
            when {
                failed -> KbEmpty(stringResource(R.string.kb_capture_failed), stringResource(R.string.kb_capture_failed_body), Modifier.align(Alignment.Center))
                item == null || repo == null -> CircularProgressIndicator(Modifier.align(Alignment.Center))
                limited && item.notebookId != null -> LimitedNotebook(repo, item.notebookId) { unsaved = true }
                limited -> LimitedNote(repo, item.path) { unsaved = true }
                item.notebookId != null -> CaptureNotebook(repo, item.notebookId, onClose)
                else -> CaptureText(repo, item.path)
            }
        }
    }
}

/** Opens the first page of the new notebook and hands only that page to [LimitedPage]. */
@Composable
private fun LimitedNotebook(repository: InkRepository, notebookId: String, onSaveFailed: () -> Unit) {
    val context = LocalContext.current
    val main = remember { android.os.Handler(android.os.Looper.getMainLooper()) }
    val page = remember(notebookId) {
        runCatching {
            val notebook = repository.library.openNotebook(notebookId)
            val handle = notebook.openPage(notebook.pages().first().id)
            HandlePage(handle, ExecutorSaveScheduler(), { task -> main.post(task) }, onSaveFailed)
        }.getOrNull()
    }
    if (page == null) {
        KbEmpty(stringResource(R.string.kb_capture_failed), stringResource(R.string.kb_capture_failed_body))
        return
    }
    DisposableEffect(page) {
        onDispose {
            page.close()
            repository.changed()
        }
    }
    SaveWhenLeaving(page::save)
    val pen = remember(context) { PenPrefs(context) {} }
    LimitedPage(page, fingerWrites = { pen.fingerWrites }, palmRadiusDp = { pen.palmRadius })
}

/** Opens the new note and hands only its text to [LimitedText]. */
@Composable
private fun LimitedNote(repository: InkRepository, path: String, onSaveFailed: () -> Unit) {
    val opened = remember(path) { runCatching { repository.openNote(path) { onSaveFailed() } }.getOrNull() }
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
    SaveWhenLeaving(session::flush)
    val text = remember(session) {
        object : OneText {
            override val text: String get() = session.text
            override fun edit(text: String) = session.edit(text)
        }
    }
    LimitedText(text)
}

/** Saves as soon as the screen is left, so also when it locks. */
@Composable
private fun SaveWhenLeaving(save: () -> Unit) {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, save) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_PAUSE) save() }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
}

@Composable
private fun CaptureNotebook(repository: InkRepository, notebookId: String, onClose: () -> Unit) {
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
    SaveWhenLeaving(controller::saveAll)
    NotebookEditorScreen(controller = controller, onBack = onClose)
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
