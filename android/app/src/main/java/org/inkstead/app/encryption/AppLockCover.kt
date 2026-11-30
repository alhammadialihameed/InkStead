// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import android.content.Context
import android.content.SharedPreferences
import android.os.IBinder
import android.view.View
import android.view.WindowManager
import android.view.inputmethod.InputMethodManager
import android.view.inspector.WindowInspector
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import org.inkstead.app.editor.LockGuard
import java.util.WeakHashMap

/**
 * While the app is locked, hides everything else of [activity]: what its own window shows, and every other window
 * (dialogs, sheets, menus and popups, Compose's and the system's own, such as the time picker). Hidden, it draws
 * nothing and takes no touches, keys or focus, and TalkBack and Switch Access don't see it. Nothing is closed, so what
 * was typed is still there after the unlock. New windows don't open at all until then (`mayOpenWindow`). Back leaves
 * the app. Main thread.
 */
internal class AppLockCover(private val activity: ComponentActivity) {
    /** The lock's own window, once it is there. It is the only one that shows. */
    var lockScreen: View? = null

    private val hidden = WeakHashMap<View, Int>()
    private var accessibility: Int? = null

    private val back = object : OnBackPressedCallback(true) {
        override fun handleOnBackPressed() {
            activity.moveTaskToBack(true)
        }
    }

    private val content: View? get() = activity.findViewById(android.R.id.content)

    /** Hides what shows now. Safe to call again, also before the lock screen is there. */
    fun cover() {
        content?.let { view ->
            if (accessibility == null) {
                accessibility = view.importantForAccessibility
                val keyboard = activity.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
                keyboard?.hideSoftInputFromWindow(view.windowToken, 0)
            }
            view.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
            hide(view)
        }
        for (window in windows()) if (window !== lockScreen) hide(window)
        // The newest one answers Back, so it goes after any the app added.
        back.remove()
        activity.onBackPressedDispatcher.addCallback(back)
    }

    private fun hide(view: View) {
        if (view.visibility != View.VISIBLE) return
        hidden[view] = View.VISIBLE
        view.visibility = View.INVISIBLE
    }

    /** The app is unlocked: everything [cover] hid shows again. */
    fun uncover() {
        back.remove()
        hidden.entries.toList().forEach { (view, visibility) -> view.visibility = visibility }
        hidden.clear()
        accessibility?.let { before -> content?.importantForAccessibility = before }
        accessibility = null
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

    override val locked: Boolean get() = lock.isLockedNow()

    override suspend fun awaitUnlock() = lock.awaitUnlock()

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
