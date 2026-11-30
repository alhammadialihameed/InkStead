// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

/**
 * Whether Inkstead is locked, and how long each of its windows has been away (UI-26). The rules:
 *
 * - **Each window has its own time**, from when it leaves the screen until it is back. Another window can't change it.
 * - **When a window comes back and its time is due, Inkstead locks**, so every window does.
 * - **A window that wasn't there before** has no time of its own. When no other window is on screen, it counts from when
 *   the last one was, also when that one has closed. So closing a window doesn't lose a lock that is due.
 * - **An unlock** starts the time of every window that is still away again: the person was there at that moment. The
 *   window they unlocked in may have left only for the device's own PIN screen, so it gets [BRIEF_MS] to come back.
 * - **A window that is made again** (a rotation, folding or resizing) gets [BRIEF_MS] too. It doesn't count as leaving,
 *   and a time it already had stays. When it doesn't come back in that time, it left when it went.
 *
 * Times come from a clock that can't be set, so changing the device's time doesn't put off a lock. Nothing here
 * changes: each step gives a new value, so any thread that reads one sees a single moment.
 */
internal data class LockWindows(
    val locked: Boolean,
    private val front: Set<String> = emptySet(),
    private val away: Map<String, Left> = emptyMap(),
    /** When the last window on screen left. Null while one is there, or when there hasn't been one. */
    private val lastUse: Left? = null,
) {
    /** When a window left; [brief] when it should be right back. */
    data class Left(val atMs: Long, val brief: Boolean = false)

    val anyInFront: Boolean get() = front.isNotEmpty()

    fun isInFront(window: String): Boolean = window in front

    /** [window] left the screen. With [madeAgain] it is being made again and should be right back. */
    fun left(window: String, nowMs: Long, madeAgain: Boolean = false): LockWindows {
        val rest = front - window
        val now = Left(nowMs, madeAgain)
        return copy(
            front = rest,
            // It was away already: that time counts, not a later one.
            away = if (window in away) away else away + (window to now),
            lastUse = if (rest.isEmpty() && (window in front || lastUse == null)) now else lastUse,
        )
    }

    /** [window] is back, or there for the first time. Its own time is checked before it goes. */
    fun returned(window: String, nowMs: Long, due: (leftAtMs: Long, nowMs: Long) -> Boolean): LockWindows = copy(
        locked = locked || isDue(window, nowMs, due),
        front = front + window,
        away = away - window,
        lastUse = null,
    )

    /** [window] is gone for good. When it was the last one, how long Inkstead has been away still counts. */
    fun closed(window: String, nowMs: Long): LockWindows =
        (if (window in front) left(window, nowMs) else this).let { it.copy(away = it.away - window) }

    /** The person unlocked Inkstead in [window]; null when it isn't known where. */
    fun unlocked(window: String?, nowMs: Long): LockWindows {
        val forPrompt = window != null && window in away
        return copy(
            locked = false,
            away = away.mapValues { (key, _) -> Left(nowMs, brief = key == window) },
            lastUse = lastUse?.let { Left(nowMs, brief = forPrompt) },
        )
    }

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
        } ?: return false
        return !(left.brief && nowMs - left.atMs in 0..BRIEF_MS) && due(left.atMs, nowMs)
    }

    companion object {
        const val BRIEF_MS = 5_000L
    }
}
