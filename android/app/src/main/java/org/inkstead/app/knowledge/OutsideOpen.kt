// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import androidx.annotation.VisibleForTesting
import androidx.compose.runtime.snapshotFlow
import kotlinx.coroutines.flow.first

/**
 * Opens what a link, a reminder or a new window asked for. Any app can send one of these. Everything is looked up
 * first. The app lock is checked last, right before the item opens, so locking during a lookup opens nothing.
 */
internal object OutsideOpen {
    /** Tests hold an opening here, after its lookups and before the check. */
    @VisibleForTesting
    @Volatile
    var afterLookup: suspend () -> Unit = {}

    /**
     * The last step before opening. When the app isn't locked, [opening] runs (what was waiting is taken then) and this
     * returns true. The caller then opens the item without suspending. Main thread.
     */
    suspend fun mayOpen(locked: () -> Boolean, opening: () -> Unit): Boolean {
        afterLookup()
        if (locked()) return false
        opening()
        return true
    }

    /** Tries [open], and again after each unlock, until it returns true. */
    suspend fun untilOpened(locked: () -> Boolean, open: suspend () -> Boolean) {
        while (!open()) snapshotFlow { locked() }.first { !it }
    }

    /** A note that a link or the launch made, in the library it was made in ([library] is that library's handle). */
    class Made(val library: Any, val path: String)

    // Main thread. What was made and hasn't opened yet, and what a screen still waits for.
    private val made = mutableListOf<Made>()
    private val waiting = mutableListOf<Made>()

    /**
     * Opens [note], which was just made, now or after the unlock: [open] tries it, and calls its argument when it opens.
     * While it waits, it is kept here. When its screen is made again before the unlock, that wait ends, and the new
     * screen takes it with [leftMade] (1019-8): the note was made, so it still opens, once. Main thread.
     */
    suspend fun openMade(note: Made, locked: () -> Boolean, open: suspend (opened: () -> Unit) -> Boolean) {
        if (made.none { it === note }) made += note
        waiting += note
        try {
            untilOpened(locked) { open { made.removeAll { it === note } } }
        } finally {
            waiting.removeAll { it === note }
        }
    }

    /** The made notes of [library] that no screen waits for any more. Main thread. */
    fun leftMade(library: Any): List<Made> =
        made.filter { note -> note.library === library && waiting.none { it === note } }

    @VisibleForTesting
    fun forgetMade() {
        made.clear()
        waiting.clear()
    }
}
