// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.crash

/**
 * Freezes on Android 10 (PLT-14). From Android 11 the app reads the system's ANR traces from
 * `ApplicationExitInfo` on the next launch; Android 10 keeps none, so there a watchdog thread
 * checks the main thread: it posts a tick, and when the tick hasn't run after [timeoutMs]
 * (5 s, as long as Android waits before an ANR) it writes a freeze report with the main
 * thread's stack, offered on the next launch like a crash. One report per freeze: it waits
 * until the main thread answers again before it checks anew. The same in Play and F-Droid.
 *
 * No Android imports: [post] puts a tick on the main thread, [mainStack] reads its stack, and
 * time is uptime (it stands still while the device sleeps), so the rules are tested on the JVM.
 */
class AnrWatchdog(
    private val timeoutMs: Long = TIMEOUT_MS,
    private val post: (Runnable) -> Unit,
    private val mainStack: () -> Array<StackTraceElement>,
    private val uptimeMs: () -> Long,
    /** While a debugger holds the app, a stopped main thread is no freeze. */
    private val paused: () -> Boolean = { false },
    private val onFreeze: (frames: List<String>, blockedMs: Long) -> Unit,
) {
    /** A tick is on the main thread's queue and hasn't run yet. */
    @Volatile
    private var waiting = false

    private var reported = false

    private var postedAt = -1L

    /**
     * One step of the watchdog thread: posts a tick when none is waiting, and reports when the
     * waiting one is [timeoutMs] old. Returns how long to sleep before the next step.
     */
    fun step(): Long {
        val now = uptimeMs()
        if (!waiting) {
            // The main thread answered (or nothing was asked yet): a new freeze may be reported.
            reported = false
            postedAt = now
            waiting = true
            post(Runnable { waiting = false })
            return timeoutMs
        }
        val blocked = now - postedAt
        if (blocked >= timeoutMs && !reported && !paused()) {
            reported = true
            onFreeze(mainStack().map { it.toString() }.take(PendingCrashes.MAX_FRAMES), blocked)
        }
        // Look again soon, to see when it answers.
        return timeoutMs / 5
    }

    /** Runs [step] on a daemon thread of its own until the process ends. */
    fun start(sleep: (Long) -> Unit = { Thread.sleep(it) }): Thread =
        Thread({
            while (true) {
                val wait = runCatching { step() }.getOrDefault(timeoutMs)
                runCatching { sleep(wait) }
            }
        }, "inkstead-anr-watchdog").apply {
            isDaemon = true
            start()
        }

    companion object {
        const val TIMEOUT_MS = 5_000L

        /** The kind of a freeze report: a freeze, not a crash (level `error` on the server). */
        const val KIND = "anr"

        /** The freeze report the watchdog leaves for the next launch. */
        fun report(frames: List<String>, blockedMs: Long, createdMs: Long, early: Boolean, images: List<String>) =
            CaughtCrash(
                kind = KIND,
                type = "ANR",
                message = "main thread blocked for ${blockedMs / 1000} s",
                frames = frames + images,
                createdMs = createdMs,
                early = early,
            )
    }
}
