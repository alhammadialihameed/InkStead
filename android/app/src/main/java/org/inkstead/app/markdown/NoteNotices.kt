// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.runtime.mutableStateOf

/**
 * A message with an optional action for the screen that shows next (flow 3, Rename, Move to and Move to trash from a
 * note): the note reopens under its new path, or the note closes, so the screen that did it can't show the toast
 * itself. [NoteNotices] are taken by the note editor of [Notice.path]; [AppNotices] by the app frame.
 */
class Notice(
    val path: String,
    val text: String,
    val actionLabel: String? = null,
    val action: (suspend () -> Unit)? = null,
)

class RelocationNotice(
    val path: String,
    val text: String,
    val undo: org.inkstead.app.ink.InkLibraryHandle.() -> org.inkstead.app.library.LibraryItem,
)

object NoteNotices {
    val pending = mutableStateOf<RelocationNotice?>(null)

    fun post(notice: RelocationNotice) {
        pending.value = notice
    }

    /** The waiting message for the note editor of [path], left waiting until [done] (a reopened note can be composed
     *  more than once while the workspace settles; the one that shows it to the end clears it). */
    fun peekFor(path: String): RelocationNotice? = pending.value?.takeIf { it.path == path }

    fun done(notice: RelocationNotice) {
        if (pending.value === notice) pending.value = null
    }

    /** The note editor of [path] takes the waiting message, if it is for it. */
    fun takeFor(path: String): RelocationNotice? {
        val n = pending.value ?: return null
        if (n.path != path) return null
        pending.value = null
        return n
    }
}

object AppNotices {
    val pending = mutableStateOf<Notice?>(null)

    fun post(notice: Notice) {
        pending.value = notice
    }

    fun take(): Notice? = pending.value.also { pending.value = null }
}
