// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.runtime.mutableStateOf

/**
 * A short message for the editor of one notebook, shown as its toast: "2 pages added to Physics
 * lab" after a scan, over the notebook it went into rather than on the library's snackbar. The
 * editor that shows [notebookPath] takes it; whoever posted it shows it elsewhere when no editor
 * did ([take] then returns it).
 */
object EditorNotices {
    class Notice(val notebookPath: String, val text: String)

    /** The message waiting for its editor; editors read it as state. */
    val pending = mutableStateOf<Notice?>(null)

    fun post(notebookPath: String, text: String): Notice = Notice(notebookPath, text).also { pending.value = it }

    /** The editor of [notebookPath] takes the waiting message, if it is for it. */
    fun takeFor(notebookPath: String): String? {
        val n = pending.value ?: return null
        if (n.notebookPath != notebookPath) return null
        pending.value = null
        return n.text
    }

    /** Takes [notice] back when no editor showed it; null when one did. */
    fun take(notice: Notice): String? {
        if (pending.value !== notice) return null
        pending.value = null
        return notice.text
    }
}
