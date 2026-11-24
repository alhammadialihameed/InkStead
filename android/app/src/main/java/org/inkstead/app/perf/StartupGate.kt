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

    @Volatile
    var isOpen = false
        private set

    val waitingNames: List<String> get() = synchronized(this) { waiting.map { it.first } }

    fun later(name: String, work: () -> Unit) {
        synchronized(this) {
            if (!isOpen) {
                waiting += name to work
                return
            }
        }
        section(name, work)
    }

    fun open() {
        val run = synchronized(this) {
            if (isOpen) return
            isOpen = true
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

    fun later(name: String, work: () -> Unit) = queue.later(name, work)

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
