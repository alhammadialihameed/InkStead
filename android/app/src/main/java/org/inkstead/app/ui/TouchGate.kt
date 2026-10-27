// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.os.Handler
import android.os.Looper
import android.view.MotionEvent

/**
 * Holds touches back while a reader or notebook closes, and hands them to the library once it
 * is on screen.
 *
 * Closing an editor takes a few frames (the canvas is covered first, then the library is
 * built). A tap made in that time used to land on the closing editor and was lost: the user
 * tapped a notebook in the library right after Back and nothing happened. Now every touch
 * that starts while the gate is held waits, and is delivered, in order, when the gate opens.
 *
 * Generic over the event type so the bookkeeping can be tested without Android.
 */
class HeldTouches<E>(
    private val isDown: (E) -> Boolean,
    private val copy: (E) -> E,
    private val recycle: (E) -> Unit,
) {
    private val held = ArrayList<E>()

    var holding: Boolean = false
        private set

    fun hold() {
        holding = true
    }

    /**
     * Keeps [event] for later when the gate is held. Only gestures that start while it is held
     * wait: the rest of a gesture that began before (its moves and its lift) passes through,
     * so it ends where it started. Returns true when the event was kept.
     */
    fun offer(event: E): Boolean {
        if (!holding) return false
        if (held.isEmpty() && !isDown(event)) return false
        held += copy(event)
        return true
    }

    /** Opens the gate and passes every held event to [dispatch], oldest first. */
    fun release(dispatch: (E) -> Unit) {
        if (!holding) return
        holding = false
        val events = held.toList()
        held.clear()
        for (e in events) {
            try {
                dispatch(e)
            } finally {
                recycle(e)
            }
        }
    }

    val heldCount: Int get() = held.size
}

/** The app's gate, used by [org.inkstead.app.MainActivity] and the editors. Main thread only. */
object TouchGate {
    /** The gate never stays shut longer than this, whatever happens to the screen that held it. */
    private const val MAX_HOLD_MS = 1500L

    private val touches = HeldTouches<MotionEvent>(
        isDown = { it.actionMasked == MotionEvent.ACTION_DOWN },
        copy = { MotionEvent.obtain(it) },
        recycle = { it.recycle() },
    )
    private val handler by lazy { Handler(Looper.getMainLooper()) }
    private val timeout = Runnable { release() }

    /** Where held touches go; the activity sets it. */
    var dispatcher: ((MotionEvent) -> Unit)? = null

    /** Shuts the gate: touches that start from now on wait for [release]. */
    fun hold() {
        touches.hold()
        handler.removeCallbacks(timeout)
        handler.postDelayed(timeout, MAX_HOLD_MS)
    }

    /** True when [event] was kept for later. */
    fun offer(event: MotionEvent): Boolean = touches.offer(event)

    /** Opens the gate and delivers what it held. */
    fun release() {
        handler.removeCallbacks(timeout)
        val dispatch = dispatcher
        touches.release { e -> dispatch?.invoke(e) }
    }
}
