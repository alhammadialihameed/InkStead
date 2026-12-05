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

    // Main thread. What was made and hasn't opened yet, what a screen still waits for, and the screens that can take one.
    private val made = mutableListOf<Made>()
    private val waiting = mutableListOf<Made>()
    private val takers = mutableListOf<Taker>()

    /** A screen of [library] that can open a made note that nothing waits for any more. */
    class Taker(val library: Any, val take: (Made) -> Unit)

    /**
     * Opens [note], which was just made, now or after the unlock: [open] tries it, and calls its argument when it opens.
     * While it waits, it is kept here. When its screen is made again before the unlock, that wait ends, and the new
     * screen takes it with [leftMade] (1019-8): the note was made, so it still opens, once. Once [open] returns true the
     * note is done, also when it couldn't be found and only "can't open" showed (1019-10). Main thread.
     */
    suspend fun openMade(note: Made, locked: () -> Boolean, open: suspend (opened: () -> Unit) -> Boolean) {
        if (made.none { it === note }) made += note
        waiting += note
        try {
            untilOpened(locked) { open { forget(note) }.also { done -> if (done) forget(note) } }
        } finally {
            waiting.removeAll { it === note }
            // The screen that waited is gone. A newer screen of the same library may have looked before this ran
            // (1019-11): it takes the note now. Without one, the next new screen takes it with [leftMade].
            if (made.any { it === note }) takers.lastOrNull { it.library === note.library }?.take?.invoke(note)
        }
    }

    private fun forget(note: Made) {
        made.removeAll { it === note }
    }

    /** The made notes of [library] that no screen waits for any more. Main thread. */
    fun leftMade(library: Any): List<Made> =
        made.filter { note -> note.library === library && waiting.none { it === note } }

    /** Lets [taker] take made notes whose wait ended after it looked. Returns the call that stops it. Main thread. */
    fun addTaker(taker: Taker): () -> Unit {
        takers += taker
        return { takers.removeAll { it === taker } }
    }

    @VisibleForTesting
    fun forgetMade() {
        made.clear()
        waiting.clear()
        takers.clear()
    }
}
