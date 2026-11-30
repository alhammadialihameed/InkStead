// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.withStarted
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.fragmentActivity
import org.inkstead.app.encryption.windowKey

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

/** In the app's frame: opens the capture that waits for this window, and saves photos that earlier captures left. */
@Composable
fun CaptureHost(repository: InkRepository, openPath: (String, Int?) -> Unit) {
    val context = LocalContext.current
    LaunchedEffect(repository) { CapturePhotos.saveLeft(context) }
    val activity = context.fragmentActivity() ?: return
    val window = remember(activity) { activity.windowKey() }
    val lock = remember(context) { AppLockController.of(context) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, window, lock) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> OpenAfterUnlock.back(window, lock.checking, lock.locked)
                Lifecycle.Event.ON_STOP -> if (!activity.isChangingConfigurations) OpenAfterUnlock.left(window, lock.checking)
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
            val (capture, locks) = lifecycle.withStarted {
                val locks = CaptureLocks.read(context, window)
                OpenAfterUnlock.take(window, locks) to locks
            }
            // Not this effect's own work: it ends as soon as nothing waits any more.
            if (capture != null) scope.launch {
                val same = withContext(Dispatchers.IO) { runCatching { capture.isUnchanged(repository.library) }.getOrDefault(false) }
                if (same && lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED) && CaptureLocks.read(context, window) == locks) {
                    openPath(capture.item.path, null)
                }
            }
        }
    }
}
