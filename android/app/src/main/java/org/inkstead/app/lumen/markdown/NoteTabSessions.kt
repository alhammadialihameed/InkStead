// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.library.NoteSession

/*
 * The open notes behind the Lumen document tabs on a tablet (board Tablet-Markdown). A tab switch keeps the note it
 * leaves: its session (and with it the core's undo history), the caret and the scroll. No Android imports, so the
 * rules are tested on the JVM.
 */

/** Where a tab was left: the selection (a caret when both ends meet) and how far the note was scrolled, in pixels. */
data class NoteTabPlace(val selStart: Int, val selEnd: Int, val scroll: Int) {
    /** The same place inside a text of [length] characters. */
    fun within(length: Int): NoteTabPlace =
        copy(selStart = selStart.coerceIn(0, length), selEnd = selEnd.coerceIn(0, length))
}

/** An open note and the thread that saves it. */
class NoteTabSession(val session: NoteSession, val saver: SaveScheduler)

/**
 * The sessions of the open note tabs. The editor on screen takes its note with [acquire] and gives it back with
 * [leave], which saves what is pending (as the editor does when it leaves). The note stays open, so the next
 * [acquire] of the same path returns the same session: undo, redo and the text are where the writer left them.
 *
 * At most [limit] notes stay open. Past that the note left longest ago is saved and closed; its tab stays, and
 * opens it again (without the undo history) when it comes to the front. A note is never closed while an editor
 * holds it: [release] then waits for [leave]. [closed] runs after a note was saved and closed, for the version and
 * the name the editor gives a note when it closes.
 *
 * Call everything from one thread (the main thread in the app).
 */
class NoteTabSessions(
    private val open: (path: String) -> NoteTabSession?,
    private val closed: (path: String) -> Unit = {},
    val limit: Int = LIMIT,
    /** Runs async close completions back on the caller's thread (main thread in the app). */
    private val dispatch: (() -> Unit) -> Unit = { it() },
    /** Fallback save-error handler used when no editor is on screen. */
    private val fallbackSaveFailed: (Throwable) -> Unit = {},
) {
    /** Open notes, the one used longest ago first. */
    private val live = LinkedHashMap<String, NoteTabSession>(16, 0.75f, true)
    private val holders = HashMap<String, Int>()
    /** Paths that should close once unheld and cleanly saved. */
    private val waiting = HashSet<String>()
    /** Paths whose final async flush is currently in flight; cancelled on rapid reopen or lock. */
    private val closing = HashMap<String, Any>()
    /** Paths whose last close/eviction save failed; kept in [live] so edits are never lost. */
    private val failedClose = HashSet<String>()
    private val places = HashMap<String, NoteTabPlace>()

    /** Who hears a failed save: the editor on screen sets it, so the message shows where the writer is. */
    var onSaveFailed: (Throwable) -> Unit = fallbackSaveFailed

    /** Restores the fallback save-error handler when the editor that installed [handler] leaves. */
    fun resetSaveFailed(handler: (Throwable) -> Unit) {
        if (onSaveFailed === handler) onSaveFailed = fallbackSaveFailed
    }

    /** The paths of the notes open now. */
    val openPaths: Set<String> get() = live.keys.toSet()

    /** The paths of live notes that still have unsaved edits in memory. */
    val unsavedPaths: Set<String> get() = live.entries.filter { it.value.session.dirty }.mapTo(HashSet()) { it.key }

    /** Whether an editor holds the note at [path] now. */
    fun isHeld(path: String): Boolean = (holders[path] ?: 0) > 0

    /**
     * The session of [path] for the editor that shows it, opened when it is not open yet; null when it cannot be
     * opened (gone, locked). The caller gives it back with [leave].
     */
    fun acquire(path: String): NoteTabSession? {
        val kept = live[path]
        val session = kept ?: open(path)?.also { live[path] = it } ?: return null
        waiting.remove(path)
        closing.remove(path)
        failedClose.remove(path)
        holders[path] = (holders[path] ?: 0) + 1
        trim()
        return session
    }

    /** The editor of [path] goes: what waits to be saved is saved now, and a close that waited for it happens. */
    fun leave(path: String, expected: NoteSession? = null) {
        if (expected != null && live[path]?.session !== expected) return
        val left = (holders[path] ?: 0) - 1
        if (left > 0) holders[path] = left else holders.remove(path)
        if (left > 0) return
        if (path in waiting) {
            beginClose(path, keepWaitingOnFailure = true)
        } else {
            live[path]?.session?.flush()
        }
        trim()
    }

    /** Core moves the open handle too. Old editor disposal must not release the new editor's lease. */
    fun relocated(from: String, to: String, expected: NoteSession) {
        if (from == to) return
        val tab = live[from] ?: return
        if (tab.session !== expected) return
        if (expected.retiredByLock) {
            releaseWhere { it == from }
            return
        }
        if (expected.path != to || to in live) return
        closing.remove(from)
        failedClose.remove(from)
        holders.remove(from)
        waiting.remove(from)
        live.remove(from)
        live[to] = tab
        places.remove(from)?.let { places[to] = it }
    }

    /** Remembers where the tab of [path] was left. */
    fun setPlace(path: String, place: NoteTabPlace, expected: NoteSession? = null) {
        if (expected != null && live[path]?.session !== expected) return
        places[path] = place
    }

    /** Where the tab of [path] was left, if it was. */
    fun place(path: String): NoteTabPlace? = places[path]

    /** Every remembered place, for the saved state of the window. */
    fun places(): Map<String, NoteTabPlace> = places.toMap()

    /** Places from a saved state; places of this run win. */
    fun restorePlaces(saved: Map<String, NoteTabPlace>) {
        saved.forEach { (path, place) -> places.putIfAbsent(path, place) }
    }

    /**
     * Only the tabs in [paths] keep a note open: every other open note is saved and closed, and its place forgotten.
     * Places of tabs that have no open note yet (restored after the process ended) stay until their tab is read.
     */
    fun keepOnly(paths: Collection<String>) {
        val keep = paths.toHashSet()
        live.keys.filter { it !in keep }.forEach { path ->
            places.remove(path)
            release(path)
        }
    }

    /** Saves and closes the note at [path]; while an editor holds it, as soon as that editor leaves. */
    fun release(path: String) {
        if (path !in live) return
        waiting += path
        if (!isHeld(path) && path !in closing) {
            beginClose(path, keepWaitingOnFailure = true)
        }
    }

    /** A settings change can also trigger this observer. Only the core can confirm
     * that the final lock save ran and the old handle can no longer be used. */
    fun releaseWhere(matches: (String) -> Boolean) {
        live.keys.filter(matches).forEach { path ->
            val tab = live.getValue(path)
            if (tab.session.retiredByLock) {
                closing.remove(path)
                waiting.remove(path)
                failedClose.remove(path)
                holders.remove(path)
                live.remove(path)
                tab.session.clearAfterLock()
                tab.saver.shutdown()
            } else {
                release(path)
            }
        }
        places.keys.removeAll { matches(it) }
    }

    /** Runs every waiting save now, as when the app goes to the background, and retries any deferred closes. */
    fun flushAll() {
        failedClose.clear()
        live.values.forEach { it.session.flush() }
        waiting.toList().forEach { path ->
            if (!isHeld(path) && path !in closing && path in live) {
                beginClose(path, keepWaitingOnFailure = true)
            }
        }
        trim()
    }

    /** Saves and closes every note that no editor holds, and the rest when their editors leave. */
    fun releaseAll() {
        live.keys.toList().forEach(::release)
    }

    private fun beginClose(path: String, keepWaitingOnFailure: Boolean) {
        val tab = live[path] ?: return
        val attempt = Any()
        if (closing.putIfAbsent(path, attempt) != null) return
        tab.session.flush()
        tab.saver.afterFlush {
            dispatch { if (closing.remove(path, attempt)) finishClose(path, tab, keepWaitingOnFailure) }
        }
    }

    private fun finishClose(path: String, tab: NoteTabSession, keepWaitingOnFailure: Boolean) {
        if (live[path] !== tab || isHeld(path)) return
        if (tab.session.retiredByLock) {
            releaseWhere { it == path }
            return
        }
        if (tab.session.dirty) {
            // Keep the dirty session and its saver alive so reopening or a later flush cannot lose edits.
            failedClose += path
            if (keepWaitingOnFailure || path in waiting) waiting += path
            return
        }
        waiting.remove(path)
        failedClose.remove(path)
        live.remove(path)
        tab.saver.shutdown()
        closed(path)
    }

    private fun trim() {
        var active = live.keys.count { it !in closing && it !in failedClose }
        while (active > limit) {
            val eldest = live.keys.firstOrNull { !isHeld(it) && it !in closing && it !in failedClose } ?: return
            beginClose(eldest, keepWaitingOnFailure = false)
            active--
        }
    }

    companion object {
        /** How many notes stay open behind their tabs. */
        const val LIMIT = 8

        /**
         * Brings a kept [session] up to what the core holds now: edits from other devices, or from another screen of
         * the app, that arrived while its tab was in the back. [place] moves along with them. Without this the next
         * edit would be measured against the old text.
         */
        fun catchUp(session: NoteSession, place: NoteTabPlace?): NoteTabPlace? {
            val remote = session.applyRemote(place?.selStart ?: 0, place?.selEnd ?: 0)
            var moved = if (remote != null && place != null) place.copy(selStart = remote.selStart, selEnd = remote.selEnd) else place
            session.readCoreText()
            moved = moved?.within(session.text.length)
            return moved
        }

        /** [places] as a flat list a saved state can hold: path, start, end, scroll, path, … */
        fun flatten(places: Map<String, NoteTabPlace>): ArrayList<Any> {
            val out = ArrayList<Any>(places.size * 4)
            places.forEach { (path, p) -> out += path; out += p.selStart; out += p.selEnd; out += p.scroll }
            return out
        }

        /** What [flatten] wrote; entries that do not read are left out. */
        fun unflatten(flat: List<Any?>): Map<String, NoteTabPlace> {
            val out = HashMap<String, NoteTabPlace>()
            var i = 0
            while (i + 3 < flat.size) {
                val path = flat[i] as? String
                val start = flat[i + 1] as? Int
                val end = flat[i + 2] as? Int
                val scroll = flat[i + 3] as? Int
                if (path != null && start != null && end != null && scroll != null) {
                    out[path] = NoteTabPlace(start.coerceAtLeast(0), end.coerceAtLeast(0), scroll.coerceAtLeast(0))
                }
                i += 4
            }
            return out
        }
    }
}
