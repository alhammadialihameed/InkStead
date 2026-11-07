// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/**
 * Flow 11, as on the iPad: the first notebook made on this device opens at once as "Untitled
 * notebook" instead of asking for a name; leaving it with ink and that name shows "Saved as
 * Untitled notebook. Rename it any time." with Rename. Later notebooks are named first.
 */
object FirstNotebook {
    /** The first notebook while it is open, by its library path. */
    @Volatile
    var path: String? = null
        private set

    /** Set when the first notebook closes with ink; the library shows the toast and clears it. */
    var left by mutableStateOf<String?>(null)

    /** Whether the next new notebook is the first one: not written in yet, and tips on. */
    fun claimable(settings: AppSettings): Boolean = settings.firstNotebookHint && settings.tips.on

    fun made(path: String) {
        this.path = path
    }

    /**
     * The editor of [notebookPath] closed (not for a rotation) with [strokes] on its page: the
     * first notebook tells where it went, once.
     */
    fun closed(notebookPath: String, strokes: Int) {
        if (path == null || path != notebookPath) return
        path = null
        if (strokes > 0) left = notebookPath
    }
}
