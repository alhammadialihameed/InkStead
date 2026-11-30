// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Bundle
import android.os.SystemClock
import android.view.KeyEvent
import android.view.KeyboardShortcutGroup
import android.view.Menu
import android.view.MotionEvent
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
import androidx.compose.runtime.key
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
import org.inkstead.app.MainActivity
import org.inkstead.app.R
import org.inkstead.app.canvas.CanvasImages
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.NotebookEditorScreen
import org.inkstead.app.editor.PenPrefs
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.AppLockCover
import org.inkstead.app.encryption.windowKey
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
import java.io.File

/**
 * Quick capture (ORG-14): a new note or handwritten page in `Inbox/`, named after the time.
 * Started by the notes role (the stylus button and the lock screen), the widget, the tile and
 * the app shortcuts.
 *
 * While the device or Inkstead is locked, or Inkstead's lock is due, it shows only the new note, in
 * [LimitedPage] or [LimitedText]. Both locks are read again at every start, resume, new intent, change of
 * window focus, first touch and key, and before a note opens or a finished capture shows. The full editor never
 * turns into the limited page: when anything locks, its window, dialogs and sheets are hidden at once, also when
 * another window locked and without a touch. Then it is saved to its own note and closed.
 */
class QuickCaptureActivity : ComponentActivity() {
    private enum class Shown { Nothing, Full, Limited }

    /** What this screen was started for. A limited screen stays limited after an unlock. */
    private var shown by mutableStateOf(Shown.Nothing)

    /** Something is locked now, so nothing but this lock's captures may show. */
    private var locked by mutableStateOf(false)

    /** This lock's captures ([LockedCaptures.session]) that a limited screen belongs to. */
    private var session = ""

    /** This screen's name for the locks. It stays when the system makes it again. */
    private var lockName = ""

    /** The full editor is one of the app's windows. The limited page is over the lock, so it isn't. */
    private var isAppWindow = false
    private var inFront = false

    /** On screen, or about to be. Only then may it start the app's window. */
    private var onScreen = true
    private var starting = false

    /** The note the person chose to open in the app after the device's unlock. Then nothing else opens by itself. */
    private var chosen: LibraryItem? = null

    /** A limited screen that saw nothing locked never shows over a lock again. */
    private var sawUnlocked = false
    private val onAppLock: () -> Unit = { check(byAnotherWindow = !starting) }
    private val onDeviceUnlocked: () -> Unit = { check() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The manifest lets this activity show over the device's lock, which the notes role needs. So first it doesn't.
        setShowWhenLocked(false)
        lockName = windowKey()
        // Someone started a new capture, so an earlier one doesn't open by itself any more.
        if (savedInstanceState == null) LockedCaptures.forgetAll()
        val locks = CaptureLocks.read(this, lockName)
        LockedCaptures.check(locks, SystemClock.elapsedRealtime())
        val before = savedInstanceState?.getString(STATE_SHOWN)
        isAppWindow = before == Shown.Full.name
        sawUnlocked = before == UNLOCKED
        LockedCaptures.onDeviceUnlocked += onDeviceUnlocked
        val next = when (locks.access) {
            CaptureAccess.Refused -> Shown.Nothing
            CaptureAccess.Limited -> when (before) {
                null -> Shown.Limited
                // Made again: only with certainty that it is still the same lock.
                Shown.Limited.name -> if (savedInstanceState?.getString(STATE_SESSION) == LockedCaptures.session) Shown.Limited else Shown.Nothing
                // The full editor doesn't come back over a lock, nor as the limited page.
                else -> Shown.Nothing
            }
            CaptureAccess.Full -> when (before) {
                Shown.Nothing.name -> Shown.Nothing
                Shown.Limited.name, UNLOCKED -> Shown.Limited
                else -> Shown.Full
            }
        }
        if (next == Shown.Nothing) {
            // It was hidden until the unlock, which has come.
            if (openAfterUnlock(locks)) return
            // Before the library opens or anything is drawn.
            close(locks)
            return
        }
        shown = next
        locked = locks.access == CaptureAccess.Limited
        session = LockedCaptures.session
        setShowWhenLocked(locks.deviceLocked == true && shown == Shown.Limited)
        if (shown == Shown.Limited) {
            if (!locked) sawUnlocked = true
            LockWatch.start(this)
        } else {
            isAppWindow = true
        }
        AppLockController.of(this).onLock += onAppLock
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
                            lockName = lockName,
                            limited = shown == Shown.Limited,
                            locked = locked,
                            firstTime = savedInstanceState == null,
                            startCapture = { if (check()) LockedCaptures.session else null },
                            captured = ::captured,
                            mayOpen = ::mayOpen,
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
     * [byAnotherWindow] when another window just locked Inkstead: the lock screen is there already.
     */
    private fun check(byAnotherWindow: Boolean = false): Boolean {
        if (isFinishing) return false
        val locks = CaptureLocks.read(this, lockName)
        LockedCaptures.check(locks, SystemClock.elapsedRealtime())
        if (openAfterUnlock(locks)) return false
        if (shown == Shown.Nothing) {
            if (!waitsToOpen(locks)) finish()
            return false
        }
        val nowLocked = locks.access != CaptureAccess.Full
        val stays = when {
            locks.access == CaptureAccess.Refused -> false
            shown == Shown.Full -> !nowLocked
            // Another lock than the one its notes are from.
            else -> !nowLocked || LockedCaptures.session == session
        }
        if (!stays) {
            close(locks, byAnotherWindow)
            return false
        }
        if (locks.deviceLocked != true) setShowWhenLocked(false)
        if (!nowLocked) sawUnlocked = true
        locked = nowLocked
        return true
    }

    /** Reads both locks again, right before a note opens: what may show then. */
    private fun mayOpen(): CaptureAccess = when {
        !check() -> CaptureAccess.Refused
        locked -> CaptureAccess.Limited
        else -> CaptureAccess.Full
    }

    /** Hides this screen at once, with its dialogs and sheets, and never shows it over the device's lock again. */
    private fun hide() {
        AppLockCover(this).cover()
        setShowWhenLocked(false)
        shown = Shown.Nothing
    }

    /** Hides everything at once and closes. What was written is saved to its own note as the screen goes away. */
    private fun close(locks: CaptureLocks, byAnotherWindow: Boolean = false) {
        hide()
        // It waits, hidden behind the device's lock.
        if (waitsToOpen(locks)) return
        // Inkstead's own lock screen shows there, also when the locks can't be read. Over the device's lock nothing opens.
        if (onScreen && !byAnotherWindow && locks.deviceLocked != true && (locks.appLocked != false || !locks.allowedByApp)) {
            startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
        finish()
    }

    /** A capture that started in [from] is done. Null when it may not show here; it is in the Inbox either way. */
    private fun captured(item: LibraryItem, from: String): Captured? {
        if (!check()) return null
        val capture = Captured(item)
        return capture.takeIf { !locked || LockedCaptures.add(capture, from, lockName) }
    }

    private fun opensAfterUnlock(): Boolean =
        runCatching { KnowledgeSettings.forApp(this).bool(KnowledgeSettings.CAPTURE_OPEN_AFTER) }.getOrDefault(false)

    /** Whether this screen only has to wait, hidden, until the device is unlocked and it is on screen. */
    private fun waitsToOpen(locks: CaptureLocks): Boolean =
        (locks.deviceLocked == true || (locks.deviceLocked == false && !onScreen)) && LockedCaptures.waitsToOpen(lockName) && opensAfterUnlock()

    /**
     * After the device's unlock, opens the note that the person chose. Otherwise, with that setting on, it hands this
     * screen's last capture to the app's window, which waits for Inkstead's own unlock ([OpenAfterUnlock]). Only while
     * this screen is there, and once. True when it did either.
     */
    private fun openAfterUnlock(locks: CaptureLocks): Boolean {
        if (!onScreen || isFinishing || locks.deviceLocked != false) return false
        if (chosen != null) {
            openChosen()
            return true
        }
        val capture = LockedCaptures.takeUnlocked(lockName) ?: return false
        if (!opensAfterUnlock()) return false
        val name = OpenAfterUnlock.offer(capture, locks) ?: return false
        hide()
        startActivity(
            Intent(this, MainActivity::class.java)
                .putExtra(OpenAfterUnlock.EXTRA, name)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        )
        finish()
        return true
    }

    override fun onStart() {
        super.onStart()
        onScreen = true
        when (shown) {
            Shown.Full -> {
                inFront = true
                starting = true
                AppLockController.of(this).returned(window = lockName)
                starting = false
            }
            Shown.Limited -> LockedCaptures.shown(lockName)
            Shown.Nothing -> Unit
        }
        check()
    }

    override fun onResume() {
        super.onResume()
        check()
    }

    override fun onStop() {
        onScreen = false
        if (inFront) {
            inFront = false
            AppLockController.of(this).left(window = lockName, madeAgain = isChangingConfigurations)
        }
        LockedCaptures.hidden(lockName, madeAgain = isChangingConfigurations, nowMs = SystemClock.elapsedRealtime())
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
        outState.putString(STATE_SHOWN, if (shown == Shown.Limited && sawUnlocked) UNLOCKED else shown.name)
        outState.putString(STATE_SESSION, session)
    }

    /** Opens [item] in the app, asking to unlock first when the device is locked. Inkstead's own lock holds it too. */
    private fun openInApp(item: LibraryItem) {
        val keyguard = getSystemService(KeyguardManager::class.java)
        chosen = item
        if (keyguard?.isKeyguardLocked == true) {
            // A check may see the unlock before this does. Either way, it opens once.
            keyguard.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = openChosen()

                override fun onDismissCancelled() {
                    chosen = null
                }

                override fun onDismissError() {
                    chosen = null
                }
            })
        } else {
            openChosen()
        }
    }

    private fun openChosen() {
        val item = chosen ?: return
        if (isFinishing) return
        chosen = null
        hide()
        startActivity(
            Intent(Intent.ACTION_VIEW, Uri.parse(KnowledgeRoutes.openLink(item.path)))
                .setClass(this, KnowledgeLinkActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        finish()
    }

    override fun onDestroy() {
        LockedCaptures.onDeviceUnlocked -= onDeviceUnlocked
        val lock = AppLockController.of(this)
        lock.onLock -= onAppLock
        if (isFinishing) {
            if (isAppWindow) lock.closed(window = lockName)
            LockedCaptures.forget(lockName)
            CapturePhotos.of(this).ownerGone(lockName)
            CapturePhotos.saveLeft(this)
        }
        super.onDestroy()
    }

    companion object {
        private const val STATE_SHOWN = "shown"
        private const val STATE_SESSION = "session"

        /** A limited screen that has seen an unlock. */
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

/** Listens for the device's unlock as long as the app runs. Nothing depends on it: see [LockedCaptures]. */
private object LockWatch {
    private var on = false

    fun start(context: Context) {
        if (on) return
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = LockedCaptures.onDeviceUnlocked.toList().forEach { it() }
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
    /** This screen's name for the locks. */
    lockName: String,
    /** Only the one new note: see [LimitedPage]. */
    limited: Boolean,
    locked: Boolean,
    firstTime: Boolean,
    /** Before a capture: the lock's captures it belongs to, or null when nothing may be made now. */
    startCapture: () -> String?,
    /** After a capture: what may show here, or null. */
    captured: (LibraryItem, String) -> Captured?,
    /** Right before a note opens: what may show. */
    mayOpen: () -> CaptureAccess,
    onOpenInApp: (LibraryItem) -> Unit,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var repository by remember { mutableStateOf<InkRepository?>(null) }
    var current by remember { mutableStateOf<Captured?>(null) }
    var currentPath by rememberSaveable { mutableStateOf<String?>(null) }
    LaunchedEffect(current) { current?.let { currentPath = it.item.path } }
    var failed by remember { mutableStateOf(false) }
    // A note that couldn't be saved keeps what was written, and says so until a later save works.
    val unsaved = remember { mutableStateListOf<Captured>() }
    fun saved(capture: Captured, all: Boolean) {
        if (all) unsaved.remove(capture) else if (capture !in unsaved) unsaved.add(capture)
    }

    fun capture(repo: InkRepository, what: String) {
        val from = startCapture() ?: return
        scope.launch {
            runCatching { repo.know { quickCapture(what, via) } }
                .onSuccess {
                    repo.changed()
                    captured(it, from)?.let { capture -> current = capture }
                }
                .onFailure { failed = true }
        }
    }

    // "Photo": the camera writes into a file, which becomes the first page of a new notebook. That is saved outside
    // this screen, which may close or be made again meanwhile. The photo is in the Inbox, also when it may not show here.
    val photos = remember { CapturePhotos.of(context) }
    var photoPath by rememberSaveable { mutableStateOf<String?>(null) }
    fun takePhotoPath(): File? = photoPath?.let(::File).also { photoPath = null }
    val takePhoto = rememberTakePicture(onDenied = { takePhotoPath()?.let(photos::cancelled) }) { ok ->
        val photo = takePhotoPath() ?: return@rememberTakePicture
        if (!ok) {
            photos.cancelled(photo)
            return@rememberTakePicture
        }
        val saving = CapturePhotos.save(context, photo)
        val from = startCapture()
        scope.launch {
            saving.await()
                .onSuccess { item -> if (item != null && from != null) captured(item, from)?.let { current = it } }
                .onFailure { failed = true }
        }
    }
    LaunchedEffect(Unit) {
        // Made again while the camera is open: this screen still waits for it.
        photoPath?.let { photos.waitFor(File(it), lockName) }
        CapturePhotos.saveLeft(context)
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
        val kept = if (firstTime) null else when (mayOpen()) {
            CaptureAccess.Refused -> return@LaunchedEffect
            CaptureAccess.Limited -> LockedCaptures.items.lastOrNull()
            CaptureAccess.Full -> currentPath?.let { path -> runCatching { repo.io { item(path) } }.getOrNull() }?.let(::Captured)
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
        val capture = current
        val item = capture?.item
        val repo = repository
        KbTopBar(
            title = item?.name ?: stringResource(R.string.kb_quick_capture),
            subtitle = stringResource(if (locked) R.string.kb_capture_locked else R.string.kb_quick_capture),
            onBack = onClose,
        ) {
            if (repo != null) {
                KbIconButton(R.drawable.ic_kb_pen, stringResource(R.string.kb_capture_write), tag = "captureWrite") { capture(repo, "notebook") }
                KbIconButton(R.drawable.ic_kb_keyboard, stringResource(R.string.kb_capture_type), tag = "captureType") { capture(repo, "note") }
                // The camera app can show other pictures, so a photo waits for the unlock and the full editor.
                if (!locked && !limited) {
                    KbIconButton(R.drawable.ic_camera, stringResource(R.string.kb_capture_photo), tag = "capturePhoto") {
                        val photo = CanvasImages.cameraFile(context)
                        // The record comes first. Without it, the camera doesn't open.
                        if (runCatching { photos.begin(photo, via, lockName) }.isSuccess) {
                            photoPath = photo.path
                            takePhoto(FileProvider.getUriForFile(context, context.packageName + ".files", photo))
                        } else {
                            failed = true
                        }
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
                    LockedCaptures.items.forEach { other ->
                        KbChip(
                            other.item.name,
                            selected = other === capture,
                            icon = if (other.item.notebookId != null) R.drawable.ic_kb_pen else R.drawable.ic_kb_keyboard,
                        ) { if (mayOpen() != CaptureAccess.Refused) current = other }
                    }
                }
            }
        }
        if (capture in unsaved) KbNotice(stringResource(R.string.toast_save_failed), Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2))
        Box(Modifier.weight(1f).fillMaxWidth()) {
            when {
                failed -> KbEmpty(stringResource(R.string.kb_capture_failed), stringResource(R.string.kb_capture_failed_body), Modifier.align(Alignment.Center))
                capture == null || item == null || repo == null -> CircularProgressIndicator(Modifier.align(Alignment.Center))
                limited -> key(capture) {
                    if (item.notebookId != null) {
                        LimitedNotebook(repo, capture, item.notebookId, mayOpen) { saved(capture, it) }
                    } else {
                        LimitedNote(repo, capture, mayOpen) { saved(capture, it) }
                    }
                }
                item.notebookId != null -> CaptureNotebook(repo, item.notebookId, onClose)
                else -> CaptureText(repo, item.path)
            }
        }
    }
}

/** What was opened for a limited page: not yet, not (any more), or [note]. */
private class Opened<T : Any>(val note: T?)

/**
 * Opens something for a limited screen and gives it to [show]. [open] runs only right after the locks were read. While
 * something is locked, it gets true and returns null when the note isn't just as it was left here. Then nothing of it
 * shows, and it stays in the Inbox.
 */
@Composable
private fun <T : Any> OpenLimited(
    repository: InkRepository,
    mayOpen: () -> CaptureAccess,
    open: (ownOnly: Boolean) -> T?,
    save: (T) -> Unit,
    close: (T) -> Unit,
    show: @Composable (T) -> Unit,
) {
    var opened by remember { mutableStateOf<Opened<T>?>(null) }
    DisposableEffect(Unit) {
        val access = mayOpen()
        val note = if (access == CaptureAccess.Refused) null else runCatching { open(access == CaptureAccess.Limited) }.getOrNull()
        opened = Opened(note)
        onDispose {
            if (note != null) close(note)
            repository.changed()
        }
    }
    val note = (opened ?: return).note
    if (note == null) {
        KbEmpty(stringResource(R.string.kb_capture_failed), stringResource(R.string.kb_capture_failed_body))
        return
    }
    SaveWhenLeaving { save(note) }
    show(note)
}

private val mainThread = android.os.Handler(android.os.Looper.getMainLooper())

/** Opens the one page of the new notebook and hands only that page to [LimitedPage]. While locked, only its own ink. */
@Composable
private fun LimitedNotebook(
    repository: InkRepository,
    capture: Captured,
    notebookId: String,
    mayOpen: () -> CaptureAccess,
    onSaved: (Boolean) -> Unit,
) {
    val context = LocalContext.current
    val pen = remember(context) { PenPrefs(context) {} }
    OpenLimited(
        repository,
        mayOpen,
        open = { ownOnly ->
            val notebook = repository.library.openNotebook(notebookId)
            val pages = notebook.pages()
            val handle = notebook.openPage(pages.first().id)
            val found = handle.strokes()
            if (ownOnly && !capture.isOwnInk(pages.size, found.map { it.id })) {
                null
            } else {
                // While locked, the strokes as they were drawn here, so a change to one doesn't show either.
                val start = if (ownOnly) capture.strokes.orEmpty() else found
                capture.strokes = start
                HandlePage(handle, start, ExecutorSaveScheduler(), { mainThread.post(it) }, { capture.strokes = it }, onSaved)
            }
        },
        save = HandlePage::save,
        close = HandlePage::close,
    ) { page -> LimitedPage(page, fingerWrites = { pen.fingerWrites }, palmRadiusDp = { pen.palmRadius }) }
}

/** Opens the new note and hands only its text to [LimitedText]. While locked, only its own text. */
@Composable
private fun LimitedNote(
    repository: InkRepository,
    capture: Captured,
    mayOpen: () -> CaptureAccess,
    onSaved: (Boolean) -> Unit,
) {
    OpenLimited(
        repository,
        mayOpen,
        open = { ownOnly ->
            val note = repository.library.openNote(capture.item.path)
            val text = CapturedText(note, ExecutorSaveScheduler(), { mainThread.post(it) }, { capture.text = it }, onSaved)
            // Checked on what the field gets, so nothing can come in between.
            if (ownOnly && !capture.isOwnText(text.text)) {
                text.close()
                null
            } else {
                text.also { capture.text = it.text }
            }
        },
        save = CapturedText::save,
        close = CapturedText::close,
    ) { text -> LimitedText(text) }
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
