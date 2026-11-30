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
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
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
 * The captures made while the device is locked. The lock-screen capture shows these and nothing
 * else of the library; the list is cleared once the device is unlocked.
 */
object LockedCaptures {
    val items = mutableStateListOf<LibraryItem>()
}

/**
 * Quick capture (ORG-14): a new note or handwritten page in `Inbox/`, named after the time.
 * Started by the notes role (the stylus button and the lock screen), the widget, the tile and
 * the app shortcuts. Over the lock screen it is write-only: no library, no search, no other
 * notes, only what was captured since the device was locked.
 */
class QuickCaptureActivity : ComponentActivity() {
    private var unlockReceiver: BroadcastReceiver? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (InkRepository.sharedOrNull() == null) {
            val app = applicationContext
            Thread({ runCatching { InkRepository.shared(app).library } }, "inkstead-capture").start()
        }
        super.onCreate(savedInstanceState)
        // M9: with the app lock on and quick capture while locked off, Inkstead's lock screen
        // comes first (UI-26).
        val appLock = org.inkstead.app.encryption.AppLockController.of(this)
        if (!appLock.capturesWhileLocked) {
            startActivity(Intent(this, org.inkstead.app.MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            finish()
            return
        }
        val keyguard = getSystemService(KeyguardManager::class.java)
        val locked = keyguard?.isKeyguardLocked == true
        val settings = KnowledgeSettings.forApp(this)
        if (locked && settings.bool(KnowledgeSettings.CAPTURE_LOCK_SCREEN)) setShowWhenLocked(true)
        if (!locked) LockedCaptures.items.clear()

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
        if (locked && settings.bool(KnowledgeSettings.CAPTURE_OPEN_AFTER)) listenForUnlock()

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
                        locked = locked,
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
        val go = {
            startActivity(
                Intent(Intent.ACTION_VIEW, Uri.parse(KnowledgeRoutes.openLink(item.path)))
                    .setClass(this, KnowledgeLinkActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
            finish()
        }
        if (keyguard?.isKeyguardLocked == true) {
            keyguard.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = go()
            })
        } else {
            go()
        }
    }

    /** After unlocking, the last capture opens in the app (`quickCapture.openAfterUnlock`). */
    private fun listenForUnlock() {
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                val last = LockedCaptures.items.lastOrNull()
                LockedCaptures.items.clear()
                if (last != null) openInApp(last)
            }
        }
        unlockReceiver = receiver
        runCatching { registerReceiver(receiver, IntentFilter(Intent.ACTION_USER_PRESENT), Context.RECEIVER_NOT_EXPORTED) }
    }

    override fun onDestroy() {
        unlockReceiver?.let { runCatching { unregisterReceiver(it) } }
        unlockReceiver = null
        super.onDestroy()
    }

    companion object {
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
    locked: Boolean,
    firstTime: Boolean,
    onOpenInApp: (LibraryItem) -> Unit,
    onClose: () -> Unit,
    /** The library it captures into: the app's own. Called off the main thread. */
    openRepository: (Context) -> InkRepository = { InkRepository.shared(it) },
) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var repository by remember { mutableStateOf<InkRepository?>(null) }
    var current by remember { mutableStateOf<LibraryItem?>(null) }
    var failed by remember { mutableStateOf(false) }
    var moving by remember { mutableStateOf(false) }

    fun capture(repo: InkRepository, what: String) {
        scope.launch {
            runCatching { repo.know { quickCapture(what, via) } }
                .onSuccess {
                    repo.changed()
                    if (locked) LockedCaptures.items.add(it)
                    current = it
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
        scope.launch {
            runCatching { withContext(Dispatchers.IO) { PhotoCapture.notebookWithPhoto(context, repo, f, via) } }
                .onSuccess {
                    repo.changed()
                    if (locked) LockedCaptures.items.add(it)
                    current = it
                }
                .onFailure { failed = true }
            f.delete()
        }
    }

    LaunchedEffect(Unit) {
        val repo = runCatching { withContext(Dispatchers.IO) { openRepository(context).also { it.library } } }.getOrNull()
        if (repo == null) {
            failed = true
            return@LaunchedEffect
        }
        repository = repo
        // A recreated activity (rotation) keeps the capture it already made.
        val kept = if (!firstTime) LockedCaptures.items.lastOrNull() else null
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
                    photoFile = f
                    takePhoto(FileProvider.getUriForFile(context, context.packageName + ".files", f))
                }
            }
            if (item != null) {
                // Move to a folder (owner-kept rows, flow 13, `13:quick-capture-phone`): file it right away. Not while
                // the device is locked, which keeps captures where they are made.
                if (!locked && repo != null) {
                    KbIconButton(R.drawable.ic_folder, stringResource(R.string.capture_move_to_folder), tag = "captureMove") { moving = true }
                }
                KbIconButton(R.drawable.ic_kb_inbox, stringResource(R.string.kb_capture_open_in_app), tag = "captureOpen") { onOpenInApp(item) }
            }
        }
        val movingItem = current
        if (moving && movingItem != null && repo != null) {
            org.inkstead.app.ui.MoveDialog(repo, movingItem, onDismiss = { moving = false }) { folder ->
                moving = false
                scope.launch {
                    runCatching { repo.io { moveItem(movingItem.path, folder) } }
                        .onSuccess { moved ->
                            repo.changed()
                            current = moved
                            android.widget.Toast.makeText(
                                context,
                                context.getString(R.string.capture_moved_to, folder.substringAfterLast('/').ifEmpty { context.getString(R.string.all_notes) }),
                                android.widget.Toast.LENGTH_SHORT,
                            ).show()
                        }
                        .onFailure { android.widget.Toast.makeText(context, R.string.toast_action_failed, android.widget.Toast.LENGTH_SHORT).show() }
                }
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
        Box(Modifier.weight(1f).fillMaxWidth()) {
            when {
                failed -> KbEmpty(stringResource(R.string.kb_capture_failed), stringResource(R.string.kb_capture_failed_body), Modifier.align(Alignment.Center))
                item == null || repo == null -> CircularProgressIndicator(Modifier.align(Alignment.Center))
                item.notebookId != null -> CaptureNotebook(repo, item.notebookId, onClose)
                else -> CaptureText(repo, item.path)
            }
        }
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
