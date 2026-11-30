// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import android.app.Activity
import android.content.Context
import android.content.SharedPreferences
import android.os.IBinder
import android.view.View
import android.view.WindowManager
import android.view.inputmethod.InputMethodManager
import android.view.inspector.WindowInspector
import androidx.compose.runtime.snapshotFlow
import kotlinx.coroutines.flow.first
import org.inkstead.app.editor.LockGuard
import java.util.WeakHashMap

/**
 * While the app is locked, hides every other window of [activity]: dialogs, sheets, menus and
 * popups, Compose's and the system's own (the time picker). A hidden window draws nothing, takes
 * no touches, keys or focus, and TalkBack and Switch Access don't see it. It isn't closed, so what
 * was typed in it is still there after the unlock. New windows don't open at all until then
 * (`mayOpenWindow`). Main thread.
 */
internal class AppLockCover(private val activity: Activity) {
    private val hidden = WeakHashMap<View, Int>()
    private var contentAccessibility: Int? = null

    private val content: View? get() = activity.findViewById(android.R.id.content)

    /** Hides what is open now, except [lockScreen], the lock's own window. Safe to call again. */
    fun cover(lockScreen: View) {
        content?.let { view ->
            if (contentAccessibility == null) {
                contentAccessibility = view.importantForAccessibility
                val keyboard = activity.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
                keyboard?.hideSoftInputFromWindow(view.windowToken, 0)
            }
            view.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        }
        for (window in windows()) {
            if (window === lockScreen || window.visibility != View.VISIBLE) continue
            hidden[window] = View.VISIBLE
            window.visibility = View.INVISIBLE
        }
    }

    /** The app is unlocked: everything [cover] hid shows again. */
    fun uncover() {
        hidden.entries.toList().forEach { (window, visibility) -> window.visibility = visibility }
        hidden.clear()
        contentAccessibility?.let { before -> content?.importantForAccessibility = before }
        contentAccessibility = null
    }

    /**
     * The windows that belong to this activity, without its main one. Dialogs have the activity's
     * token; menus and popups have the token of the window they opened from. Another activity
     * (quick capture) keeps its own windows.
     */
    private fun windows(): List<View> {
        val main = activity.window.decorView
        val all = WindowInspector.getGlobalWindowViews().filter { it !== main }
        val tokens = mutableSetOf<IBinder>()
        main.parentToken()?.let { tokens += it }
        main.windowToken?.let { tokens += it }
        val found = LinkedHashSet<View>()
        do {
            val more = all.filter { it !in found && it.parentToken()?.let { t -> t in tokens } == true }
            more.forEach { window ->
                found += window
                window.windowToken?.let { tokens += it }
            }
        } while (more.isNotEmpty())
        return found.toList()
    }

    private fun View.parentToken(): IBinder? = (layoutParams as? WindowManager.LayoutParams)?.token
}

/** The app lock as the repository sees it. [lock] is made on first use, not while the library opens. */
class AppLockGuard(private val prefs: SharedPreferences, lock: () -> AppLockController) : LockGuard {
    private val lock by lazy(lock)

    override val locked: Boolean get() = lock.locked

    override suspend fun awaitUnlock() {
        snapshotFlow { lock.locked }.first { !it }
    }

    override var waitingLibrary: String?
        get() = prefs.getString(KEY_WAITING, null)
        // On disk before the wait starts: the system may end the app while it is locked.
        set(value) {
            prefs.edit().apply { if (value == null) remove(KEY_WAITING) else putString(KEY_WAITING, value) }.commit()
        }

    private companion object {
        const val KEY_WAITING = "waitingLibrary"
    }
}
