// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

/**
 * Whether Inkstead is locked, and how long each of its windows has been away (UI-26). The rules:
 *
 * - **Each window has its own time**, from when it leaves the screen until it is back. Another window can't change it.
 * - **When a window comes back and its time is due, Inkstead locks**, so every window does. No window gets extra time:
 *   with "Immediately", any time away is due.
 * - **A window that wasn't there before** has no time of its own. When no other window is on screen, it counts from when
 *   the last one was, also when that one has closed. So closing a window doesn't lose a lock that is due.
 * - **A real unlock** unlocks every window, and starts the time again of each one that is still away.
 * - **A window that is made again** (a rotation, folding or resizing) isn't away. That only holds in the one step in
 *   which the system stops it and starts it again. If it isn't back when that step ends ([turned]), it left when it
 *   stopped. A time that had already started always stays.
 *
 * Times come from a clock that can't be set, so changing the device's time doesn't put off a lock. Nothing here
 * changes: each step gives a new value, so any thread that reads one sees a single moment.
 */
internal data class LockWindows(
    val locked: Boolean,
    private val front: Set<String> = emptySet(),
    /** When each window that is away left. */
    private val away: Map<String, Long> = emptyMap(),
    /** When the last window on screen left. Null while one is there, or when there hasn't been one. */
    private val lastUse: Long? = null,
    /** The windows in [front] that are being made again, and when they stopped. */
    private val turning: Map<String, Long> = emptyMap(),
) {
    /** [window] left the screen. With [madeAgain], the system makes it again in this same step: [turned] must follow. */
    fun left(window: String, nowMs: Long, madeAgain: Boolean = false): LockWindows {
        if (madeAgain && window in front) return copy(turning = turning + (window to (turning[window] ?: nowMs)))
        val rest = front - window
        return copy(
            front = rest,
            // It was away already: that time counts, not a later one.
            away = if (window in away) away else away + (window to nowMs),
            lastUse = if (rest.isEmpty() && (window in front || lastUse == null)) nowMs else lastUse,
            turning = turning - window,
        )
    }

    /** The step in which [window] was made again has ended. If it isn't back, it left when it stopped. */
    fun turned(window: String): LockWindows = turning[window]?.let { left(window, it) } ?: this

    /** [window] is back, or there for the first time. Its own time is checked before it goes. */
    fun returned(window: String, nowMs: Long, due: (leftAtMs: Long, nowMs: Long) -> Boolean): LockWindows = copy(
        locked = locked || isDue(window, nowMs, due),
        front = front + window,
        away = away - window,
        lastUse = null,
        turning = turning - window,
    )

    /** [window] is gone for good. When it was the last one, how long Inkstead has been away still counts. */
    fun closed(window: String, nowMs: Long): LockWindows =
        (if (window in front) left(window, turning[window] ?: nowMs) else this).let { it.copy(away = it.away - window) }

    /** The person unlocked Inkstead. */
    fun unlocked(nowMs: Long): LockWindows =
        copy(locked = false, away = away.mapValues { nowMs }, lastUse = lastUse?.let { nowMs })

    /**
     * Whether something for [window] must wait for an unlock: Inkstead is locked, or that window would lock it when
     * it comes back. A window on screen is only locked when Inkstead is, so a window that is away elsewhere doesn't
     * stop the person here. Without a window ([window] null), it counts as a new one.
     */
    fun isLockedFor(window: String?, nowMs: Long, due: (leftAtMs: Long, nowMs: Long) -> Boolean): Boolean =
        locked || isDue(window, nowMs, due)

    private fun isDue(window: String?, nowMs: Long, due: (Long, Long) -> Boolean): Boolean {
        val left = when {
            window != null && window in front -> null
            window != null && window in away -> away.getValue(window)
            front.isEmpty() -> lastUse
            else -> null
        }
        return left != null && due(left, nowMs)
    }
}
