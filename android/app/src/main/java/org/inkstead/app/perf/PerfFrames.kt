// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.perf

import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.os.Trace
import android.util.Log
import android.view.FrameMetrics
import android.view.Window
import java.util.concurrent.ConcurrentLinkedQueue

/**
 * Frame timing for the budgets in docs/perf/budgets.md, in debug builds started with
 * `--ez perf.frames true` (performance runs and instrumented tests): frames and janky frames
 * from the window's frame metrics, and for the wet ink the time from a touch event to the
 * front-buffered layer that shows it. A summary goes to logcat (tag `InksteadPerf`) every two
 * seconds of activity. Intervals such as opening a notebook are trace sections, so Perfetto
 * and `atrace` show them, and are logged with their duration.
 */
object PerfFrames {
    const val TAG = "InksteadPerf"

    @Volatile
    var measuring = false
        private set

    private val pendingInk = ConcurrentLinkedQueue<Long>()
    private val lock = Any()
    private var frames = 0
    private var janky = 0
    private var worstMs = 0.0
    private val inkLatencies = ArrayList<Long>()
    private var windowStart = 0L
    private val marks = HashMap<String, Long>()
    private var cookie = 0

    /** Starts listening to the window's frames. */
    fun attach(window: Window) {
        measuring = true
        val thread = HandlerThread("inkstead-perf").also { it.start() }
        window.addOnFrameMetricsAvailableListener({ _, metrics, _ -> frame(metrics) }, Handler(thread.looper))
    }

    private fun frame(metrics: FrameMetrics) {
        val totalMs = metrics.getMetric(FrameMetrics.TOTAL_DURATION) / 1_000_000.0
        // The frame's own deadline where the system reports it, else one frame at 60 Hz.
        val deadlineMs = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            metrics.getMetric(FrameMetrics.DEADLINE) / 1_000_000.0
        } else {
            1000.0 / 60
        }
        synchronized(lock) {
            val now = SystemClock.uptimeMillis()
            if (frames == 0) windowStart = now
            frames++
            if (totalMs > deadlineMs) janky++
            worstMs = maxOf(worstMs, totalMs)
            if (now - windowStart >= 2000) report()
        }
    }

    /** The pen moved and the wet ink is about to change for the event at [eventTime] (uptime ms). */
    fun inkEvent(eventTime: Long) {
        if (measuring) pendingInk.add(eventTime)
    }

    /** The front-buffered layer with the new wet ink was drawn (render thread). */
    fun inkDrawn() {
        if (!measuring) return
        val now = SystemClock.uptimeMillis()
        synchronized(lock) {
            while (true) inkLatencies.add(now - (pendingInk.poll() ?: break))
        }
    }

    private fun report() {
        var line = "frames $frames, janky $janky, worst ${worstMs.toInt()} ms"
        if (inkLatencies.isNotEmpty()) {
            val sorted = inkLatencies.sorted()
            line += ", ink latency p50 ${sorted[sorted.size / 2]} ms p95 ${sorted[minOf(sorted.size - 1, sorted.size * 95 / 100)]} ms (${sorted.size} events)"
        }
        Log.i(TAG, line)
        frames = 0
        janky = 0
        worstMs = 0.0
        inkLatencies.clear()
    }

    /** Starts a budgeted interval ("open notebook", "back", "go to page"), while measuring. */
    fun begin(name: String) {
        if (!measuring) return
        synchronized(lock) {
            marks[name] = SystemClock.uptimeMillis()
            Trace.beginAsyncSection(name, ++cookie)
            cookieOf[name] = cookie
        }
    }

    private val cookieOf = HashMap<String, Int>()

    /** Ends an interval begun with [begin], once. */
    fun end(name: String) {
        if (!measuring) return
        synchronized(lock) {
            val start = marks.remove(name) ?: return
            cookieOf.remove(name)?.let { Trace.endAsyncSection(name, it) }
            Log.i(TAG, "$name took ${SystemClock.uptimeMillis() - start} ms")
        }
    }

    /** Ends an interval when the next frame has been drawn: what the person sees is the frame. */
    fun endAtNextFrame(name: String) {
        if (!measuring) return
        val main = android.os.Looper.getMainLooper()
        if (android.os.Looper.myLooper() != main) {
            Handler(main).post { endAtNextFrame(name) }
            return
        }
        android.view.Choreographer.getInstance().postFrameCallback {
            // The callback runs before this frame draws; the one after it follows the drawn frame.
            android.view.Choreographer.getInstance().postFrameCallback { end(name) }
        }
    }
}
