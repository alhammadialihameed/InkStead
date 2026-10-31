// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.content.ContextWrapper
import android.view.WindowManager
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalView
import androidx.core.content.edit
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.inkstead.app.editor.ImmersiveWhile
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.tasks.Reminders

/**
 * Focus mode (LRN-10): only the note is left. The editors and the review hide their bars, the
 * status bar goes, the screen stays on, and Inkstead's own notifications wait until it ends,
 * except the timer's. Optionally Do Not Disturb goes on (with notification policy access) and
 * the screen is pinned. The core keeps the Do Not Disturb state from before, so it is restored
 * also after a crash or a force stop.
 */
object FocusMode {
    var active by mutableStateOf(false)
        private set

    private var app: Context? = null
    private var repository: InkRepository? = null
    private val scope by lazy { CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate) }
    private val lock = Mutex()
    private const val PREFS = "study"
    private const val HOLDING = "focusHolding"

    /** Called once the library is open: a focus mode a crash left behind is ended. */
    fun attach(context: Context, repository: InkRepository) {
        app = context.applicationContext
        this.repository = repository
        scope.launch {
            lock.withLock {
                if (active) return@withLock
                val left = runCatching { repository.studying { focusStatus() } }.getOrNull() ?: return@withLock
                finish(context.applicationContext, repository, left)
            }
        }
    }

    fun request(on: Boolean) {
        scope.launch { lock.withLock { set(on) } }
    }

    fun toggle() = request(!active)

    private suspend fun set(on: Boolean) {
        if (on == active) return
        val context = app ?: return
        val r = repository ?: return
        if (on) {
            val nm = context.getSystemService(NotificationManager::class.java)
            val dnd = TimerPrefs.get(context, TimerPrefs.FOCUS_DND) && nm?.isNotificationPolicyAccessGranted == true
            val before = if (dnd) nm?.currentInterruptionFilter else null
            runCatching { r.studying { focusBegin(before, System.currentTimeMillis()) } }
            if (dnd) runCatching { nm?.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_PRIORITY) }
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit { putBoolean(HOLDING, true) }
            active = true
        } else {
            val record = runCatching { r.studying { focusEnd() } }.getOrNull()
            active = false
            finish(context, r, record, ended = true)
        }
    }

    /** Puts Do Not Disturb back as it was and shows the notifications that waited. */
    private suspend fun finish(context: Context, r: InkRepository, record: FocusRecordInfo?, ended: Boolean = false) {
        if (!ended) runCatching { r.studying { focusEnd() } }
        val before = record?.dndBefore
        val nm = context.getSystemService(NotificationManager::class.java)
        if (before != null && nm?.isNotificationPolicyAccessGranted == true) runCatching { nm.setInterruptionFilter(before) }
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit { putBoolean(HOLDING, false) }
        Reminders.showHeld(context)
    }

    /** True while reminders wait for focus mode to end. */
    fun holding(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(HOLDING, false)
}

/**
 * Applies focus mode to the window: the system bars go (a swipe shows them for a moment), the
 * screen stays on, and the screen is pinned when that setting is on.
 */
@Composable
fun FocusModeHost() {
    val active = FocusMode.active
    val view = LocalView.current
    ImmersiveWhile(active)
    DisposableEffect(active) {
        val activity = view.context.findActivity()
        val pin = active && TimerPrefs.get(view.context, TimerPrefs.FOCUS_PIN)
        if (active) {
            activity?.window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            if (pin) runCatching { activity?.startLockTask() }
        }
        onDispose {
            if (active) {
                activity?.window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                if (pin) runCatching { activity?.stopLockTask() }
            }
        }
    }
}

private fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}
