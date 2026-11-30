// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.content.Context
import androidx.annotation.StringRes
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.withResumed
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.fragmentActivity
import org.inkstead.app.encryption.windowKey
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import java.io.File

/**
 * "Open after unlocking" (`quickCapture.openAfterUnlock`): the last capture over the device's lock, on its way to the
 * app's window. The device is unlocked by now. It opens at most once, only in the window that was started for it, and
 * only when nothing is locked there. When Inkstead is locked or its lock is due, its next unlock comes first. Only in
 * memory, so never after a restart. Main thread.
 */
internal object OpenAfterUnlock {
    /** The extra that carries [offer]'s name to the window. It means nothing without the offer in memory. */
    const val EXTRA = "org.inkstead.app.openAfterUnlock"

    /** [unlocks] are the numbers of unlocks at which it may still open. */
    private class Offer(val name: String, val capture: Captured, val unlocks: IntRange)

    private var offer: Offer? = null
    private var window by mutableStateOf<String?>(null)

    /** The window left for the device's own PIN screen, as older Android versions show it. */
    private var atPinScreen = false

    /** Offers [capture] and gives the name for [EXTRA]. Null when something can't be read or the device is locked. */
    fun offer(capture: Captured, locks: CaptureLocks): String? {
        drop()
        if (locks.deviceLocked != false || locks.appLocked == null) return null
        val first = locks.unlocks + if (locks.appLocked) 1 else 0
        val name = java.util.UUID.randomUUID().toString()
        // The app's window may have been away longer than this one, and still ask for one unlock.
        offer = Offer(name, capture, first..locks.unlocks + 1)
        return name
    }

    /** [window] was started with [name]. */
    fun arrived(name: String?, window: String) {
        if (name != null && name == offer?.name) this.window = window
    }

    fun waitsIn(window: String): Boolean = this.window == window

    /** [window] left the screen. Only Inkstead's own check ([checking]) may be the reason; otherwise nothing opens. */
    fun left(window: String, checking: Boolean) {
        if (!waitsIn(window)) return
        if (checking) atPinScreen = true else drop()
    }

    /** [window] is back. The check that it left for ended without an unlock: nothing opens. */
    fun back(window: String, checking: Boolean, locked: Boolean) {
        if (!waitsIn(window) || !atPinScreen) return
        if (!checking) {
            atPinScreen = false
            if (locked) drop()
        }
    }

    /** Takes the capture for [window] when nothing is locked. While Inkstead is locked it waits; otherwise it is dropped. */
    fun take(window: String, locks: CaptureLocks): Captured? {
        val found = offer?.takeIf { waitsIn(window) } ?: return null
        if (locks.deviceLocked == false && locks.appLocked == true && locks.unlocks < found.unlocks.last) return null
        drop()
        return found.capture.takeIf { locks.deviceLocked == false && locks.appLocked == false && locks.unlocks in found.unlocks }
    }

    fun drop() {
        offer = null
        window = null
        atPinScreen = false
    }
}

/**
 * In the app's frame: opens the capture that waits for this window, saves what earlier captures left, and asks about
 * what couldn't be saved. Nothing of those captures or photos shows here, and nothing at all while Inkstead is locked.
 */
@Composable
fun CaptureHost(repository: InkRepository, openPath: (String, Int?) -> Unit) {
    val context = LocalContext.current
    LaunchedEffect(repository) {
        CapturePhotos.saveLeft(context)
        CaptureDrafts.recoverAll(context, repository)
    }
    val activity = context.fragmentActivity() ?: return
    val window = remember(activity) { activity.windowKey() }
    val lock = remember(context) { AppLockController.of(context) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    // What was put off, until this window leaves the screen.
    var later by rememberSaveable { mutableStateOf(emptyList<String>()) }
    DisposableEffect(lifecycle, window, lock) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> OpenAfterUnlock.back(window, lock.checking, lock.locked)
                Lifecycle.Event.ON_STOP -> if (!activity.isChangingConfigurations) {
                    OpenAfterUnlock.left(window, lock.checking)
                    later = emptyList()
                }
                else -> Unit
            }
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    val scope = rememberCoroutineScope()
    val waits = OpenAfterUnlock.waitsIn(window)
    LaunchedEffect(waits, lifecycle, window, lock, repository) {
        while (OpenAfterUnlock.waitsIn(window)) {
            lock.awaitUnlock(window)
            val (capture, locks) = lifecycle.withResumed {
                val locks = CaptureLocks.read(context, window)
                OpenAfterUnlock.take(window, locks) to locks
            }
            // Not this effect's own work: it ends as soon as nothing waits any more.
            if (capture != null) scope.launch { openTheSame(context, window, lifecycle, repository, capture, locks, openPath) }
        }
    }
    val locked = lock.locked
    LaunchedEffect(locked) { if (!locked) OpenCaptures.saveUnsaved() }
    var photo by remember { mutableStateOf<File?>(null) }
    LaunchedEffect(locked, lifecycle) {
        photo = null
        if (!locked) lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            CapturePhotos.changes.collect {
                photo = withContext(Dispatchers.IO) { runCatching { CapturePhotos.of(context).waiting().firstOrNull() }.getOrNull() }
            }
        }
    }
    if (locked) return
    val waitingPhoto = photo

    /** Only with nothing locked at the moment of the tap. */
    fun ifOpen(action: () -> Unit) {
        if (CaptureLocks.read(context, window).let { it.deviceLocked == false && it.appLocked == false }) action()
    }
    when {
        OpenCaptures.unsaved.isNotEmpty() && UNSAVED !in later -> InkAlertDialog(
            onDismissRequest = { later = later + UNSAVED },
            confirmButton = { CaptureButton(R.string.library_retry, "captureUnsavedRetry") { ifOpen { OpenCaptures.saveUnsaved() } } },
            dismissButton = { CaptureButton(R.string.kb_later, "captureUnsavedLater") { later = later + UNSAVED } },
            text = { Text(stringResource(R.string.kb_capture_unsaved)) },
            modifier = Modifier.testTag("captureUnsaved"),
        )
        waitingPhoto != null && waitingPhoto.name !in later -> InkAlertDialog(
            onDismissRequest = { later = later + waitingPhoto.name },
            confirmButton = {
                CaptureButton(R.string.kb_capture_photo_remove, "capturePhotoRemove") {
                    ifOpen {
                        scope.launch {
                            val removed = withContext(Dispatchers.IO) { CapturePhotos.of(context).remove(waitingPhoto) }
                            if (!removed) later = later + waitingPhoto.name
                            CapturePhotos.changes.update { it + 1 }
                        }
                    }
                }
                CaptureButton(R.string.kb_capture_photo_save, "capturePhotoSave") {
                    ifOpen {
                        scope.launch {
                            // One that can't be read stays, and is asked about again later.
                            if (CapturePhotos.save(context, waitingPhoto).await().isFailure) later = later + waitingPhoto.name
                        }
                    }
                }
            },
            dismissButton = { CaptureButton(R.string.kb_later, "capturePhotoLater") { later = later + waitingPhoto.name } },
            text = { Text(stringResource(R.string.kb_capture_photo_waiting)) },
            modifier = Modifier.testTag("capturePhotoWaiting"),
        )
    }
}

private const val UNSAVED = "unsaved"

@Composable
private fun CaptureButton(@StringRes label: Int, tag: String, onClick: () -> Unit) =
    InkButton(stringResource(label), onClick, style = InkButtonStyle.Quiet, modifier = Modifier.testTag(tag))

/**
 * Opens [capture] only when it's still the same note, all of it saved, this window is in use and the locks are still
 * as they were when it was taken ([taken]). All of that is read again right before it opens. If anything changed,
 * nothing opens, and it doesn't try again.
 */
private suspend fun openTheSame(
    context: Context,
    window: String,
    lifecycle: Lifecycle,
    repository: InkRepository,
    capture: Captured,
    taken: CaptureLocks,
    openPath: (String, Int?) -> Unit,
) {
    fun isSame() = runCatching { capture.isUnchanged(repository) }.getOrDefault(false)
    OpenCaptures.awaitSaves(capture)
    // First where it may take long. Then again here, with nothing that suspends before it opens.
    if (!withContext(Dispatchers.IO) { isSame() }) return
    if (isSame() && lifecycle.currentState == Lifecycle.State.RESUMED && CaptureLocks.read(context, window) == taken) {
        openPath(capture.item.path, null)
    }
}
