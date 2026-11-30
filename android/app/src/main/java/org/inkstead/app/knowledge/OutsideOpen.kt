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
}
