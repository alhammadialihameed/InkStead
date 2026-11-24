// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.perf

import android.os.Handler
import android.os.Looper
import android.os.Trace
import android.view.View
import androidx.core.view.OneShotPreDrawListener

/**
 * Work queued until the app is on screen; pure, so the JVM tests run it. Work queued before
 * [open] runs then, in order; work queued after runs at once. [section] wraps each piece (a trace
 * section in the app).
 */
class StartupQueue(private val section: (String, () -> Unit) -> Unit = { _, work -> work() }) {
    private val waiting = ArrayList<Pair<String, () -> Unit>>()
    private val holds = HashMap<String, Int>()
    private var opened = false

    /** The launch is over (the gate opened); work still waits while a document opens. */
    val isOpen: Boolean get() = synchronized(this) { opened }

    val waitingNames: List<String> get() = synchronized(this) { waiting.map { it.first } }

    /** A document is opening: nothing runs until each hold is released. */
    fun hold(reason: String) {
        synchronized(this) { holds[reason] = (holds[reason] ?: 0) + 1 }
    }

    fun release(reason: String) {
        synchronized(this) {
            val n = holds[reason] ?: return
            if (n <= 1) holds.remove(reason) else holds[reason] = n - 1
        }
        runWaiting()
    }

    fun later(name: String, work: () -> Unit) {
        val now = synchronized(this) {
            if (!opened || holds.isNotEmpty()) {
                waiting += name to work
                return
            }
            true
        }
        if (now) section(name, work)
    }

    fun open() {
        synchronized(this) {
            if (opened) return
            opened = true
        }
        runWaiting()
    }

    private fun runWaiting() {
        val run = synchronized(this) {
            if (!opened || holds.isNotEmpty() || waiting.isEmpty()) return
            waiting.toList().also { waiting.clear() }
        }
        section("launch: deferred work") {
            for ((name, work) in run) section(name, work)
        }
    }
}

/**
 * Work that can wait until the library is on screen (#258, budget: a usable library within 1.5 s
 * of a cold start): loading the local AI models and the system model, the AI index and the
 * titles for system search start a few seconds after the first frame instead of beside the
 * library opening. The launch phases are trace sections (`launch: …`), so Perfetto shows them.
 */
object StartupGate {
    /** How long after the first frame the deferred work starts. */
    const val DELAY_MS = 3_000L

    /** Without a window (a background start), the work starts this long after the process. */
    const val WITHOUT_WINDOW_MS = 10_000L

    val queue = StartupQueue { name, work -> section(name, work) }

    private val main by lazy { Handler(Looper.getMainLooper()) }

    /** After the first page is on screen the open animation still runs; work waits this much longer. */
    const val SETTLE_MS = 1_000L

    /** A hold nobody released (an open that failed) stops holding after this. */
    const val HOLD_LIMIT_MS = 10_000L

    fun later(name: String, work: () -> Unit) = queue.later(name, work)

    /**
     * A document starts opening (#258 A/B): the deferred work waits until its first page is on
     * screen and has settled, so loading models or indexing never lands on the first page.
     */
    fun opening(reason: String) {
        queue.hold(reason)
        val token = Any()
        synchronized(limits) { limits.getOrPut(reason) { ArrayDeque() }.addLast(token) }
        main.postDelayed({ if (takeLimit(reason, token)) queue.release(reason) }, token, HOLD_LIMIT_MS)
    }

    /** The document's first page is on screen. */
    fun opened(reason: String) {
        val token = synchronized(limits) { limits[reason]?.removeFirstOrNull() } ?: return
        main.removeCallbacksAndMessages(token)
        main.postDelayed({ queue.release(reason) }, SETTLE_MS)
    }

    private val limits = HashMap<String, ArrayDeque<Any>>()

    private fun takeLimit(reason: String, token: Any): Boolean =
        synchronized(limits) { limits[reason]?.remove(token) == true }

    /** A launch phase as a trace section (names are cut to the 127 characters Trace allows). */
    fun <T> section(name: String, body: () -> T): T {
        Trace.beginSection(name.take(127))
        try {
            return body()
        } finally {
            Trace.endSection()
        }
    }

    /** Opens the gate [DELAY_MS] after [view] draws its first frame. */
    fun openAfterFirstFrame(view: View) {
        if (queue.isOpen) return
        OneShotPreDrawListener.add(view) {
            view.post {
                section("launch: first frame") {}
                main.postDelayed({ queue.open() }, DELAY_MS)
            }
        }
    }

    /** Opens the gate even when no window shows (the process started for background work). */
    fun openLaterWithoutWindow() {
        main.postDelayed({ queue.open() }, WITHOUT_WINDOW_MS)
    }
}
