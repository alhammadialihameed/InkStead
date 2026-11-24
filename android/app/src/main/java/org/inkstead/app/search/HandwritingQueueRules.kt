// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.SortOrder

// The rules of the library-wide queue that reads handwriting for search (flow 5, AUD-12), without
// Android imports so they are tested on the JVM. HandwritingQueue runs them: it walks the
// library's notebooks, the open ones first and then the most recently edited, and has the core
// recognize each page whose text is missing or out of date, one page at a time.
//
// It yields to the person: it waits while they write (5 seconds after the last edit, as the core
// asks), touch the screen (scrolling, zooming) or record, in battery saver, while the device is hot,
// and while the app is not on screen. After each page it rests, longer on battery, so it never
// takes more than half of one core; a big backlog on battery waits for the charger or a quiet
// moment, since reading fifty pages costs real battery and warmth.
// Locked and encrypted notebooks are left alone: reading them would write their words next to
// them unencrypted, so their handwriting stays out of search while they are locked.

/** A notebook the queue may read. */
data class QueueNotebook(
    val path: String,
    val notebookId: String,
    val modifiedMs: Long,
    /** Locked (PAG-25) or encrypted (SYN-23): never read. */
    val isClosed: Boolean = false,
)

/** Why the queue waits. */
enum class QueuePause {
    /** The app left the screen. */
    Background,
    Recording,

    /** Less than 5 seconds since the last edit. */
    Writing,

    /** The screen was touched just now: a scroll, a zoom, a tap. */
    Touching,

    /** Many pages wait, the device is on battery and someone is using it. */
    WaitsForCharger,
    BatterySaver,

    /** Thermal status severe or worse. */
    Hot,

    /** The handwriting model still has to download and the network is metered. */
    Metered,
}

/** What the queue looks at before each page. */
data class QueueConditions(
    val inBackground: Boolean = false,
    val recording: Boolean = false,
    /** When the person last changed a page, in ms; null for never. */
    val lastEditMs: Long? = null,
    /** When the screen was last touched (any screen of the app), in ms; null for never. */
    val lastTouchMs: Long? = null,
    /** On the charger (or full on it). */
    val charging: Boolean = true,
    /** Pages waiting to be read. */
    val backlog: Int = 0,
    val batterySaver: Boolean = false,
    /** PowerManager.THERMAL_STATUS_*: 0 none … 6 shutdown. */
    val thermalStatus: Int = 0,
    /** The recognizer's model for the languages is not on the device yet. */
    val needsModel: Boolean = false,
    val metered: Boolean = false,
    val nowMs: Long = 0,
)

object HandwritingQueueRules {
    /** The core asks for recognition 5 seconds after writing stops. */
    const val WRITING_PAUSE_MS = 5_000L

    /** PowerManager.THERMAL_STATUS_SEVERE. */
    const val THERMAL_SEVERE = 3

    /** After a touch the queue waits this long: a scroll comes in many touches. */
    const val TOUCH_PAUSE_MS = 1_500L

    /** More pages than this is a big backlog: on battery it waits for the charger or a quiet while. */
    const val BIG_BACKLOG = 20

    /** No edit or touch for this long is a quiet while. */
    const val IDLE_MS = 30_000L

    /** The shortest and longest rest after a page. */
    const val MIN_REST_MS = 200L
    const val MAX_REST_MS = 10_000L

    /**
     * How long to rest after a page that took [workMs]: as long again on the charger (half of one
     * core at most), three times as long on battery (a quarter).
     */
    fun rest(workMs: Long, charging: Boolean): Long =
        (workMs * if (charging) 1 else 3).coerceIn(MIN_REST_MS, MAX_REST_MS)

    /** Why the queue should wait now, or null to go on. */
    fun pause(c: QueueConditions): QueuePause? = when {
        c.inBackground -> QueuePause.Background
        c.recording -> QueuePause.Recording
        c.lastEditMs != null && c.nowMs - c.lastEditMs < WRITING_PAUSE_MS -> QueuePause.Writing
        c.lastTouchMs != null && c.nowMs - c.lastTouchMs < TOUCH_PAUSE_MS -> QueuePause.Touching
        c.batterySaver -> QueuePause.BatterySaver
        c.thermalStatus >= THERMAL_SEVERE -> QueuePause.Hot
        c.needsModel && c.metered -> QueuePause.Metered
        c.backlog > BIG_BACKLOG && !c.charging && active(c) -> QueuePause.WaitsForCharger
        else -> null
    }

    /** Someone edited or touched the screen within [IDLE_MS]. */
    private fun active(c: QueueConditions): Boolean =
        listOfNotNull(c.lastEditMs, c.lastTouchMs).any { c.nowMs - it < IDLE_MS }

    /** True for the pauses search mentions: they last, so the count stands still for a while. */
    fun lasts(pause: QueuePause?): Boolean = when (pause) {
        QueuePause.Recording, QueuePause.BatterySaver, QueuePause.Hot, QueuePause.Metered, QueuePause.WaitsForCharger -> true
        QueuePause.Background, QueuePause.Writing, QueuePause.Touching, null -> false
    }

    /**
     * The notebooks to read, in order: the open ones first, in the order given (front tab
     * first), then the others with the most recently edited first. Locked and encrypted
     * notebooks are left out.
     */
    fun order(notebooks: List<QueueNotebook>, open: List<String>): List<QueueNotebook> {
        val readable = notebooks.filter { !it.isClosed }
        val openFirst = open.mapNotNull { path -> readable.firstOrNull { it.path == path } }
        val opened = openFirst.map { it.path }.toSet()
        val rest = readable.filter { it.path !in opened }
            .sortedWith(compareByDescending<QueueNotebook> { it.modifiedMs }.thenBy { it.path })
        return (openFirst + rest).distinctBy { it.path }
    }

    /** An edited notebook goes back to the front of the queue, once. */
    fun requeue(notebook: QueueNotebook, queue: List<QueueNotebook>): List<QueueNotebook> {
        if (notebook.isClosed) return queue
        return listOf(notebook) + queue.filter { it.path != notebook.path }
    }

    /**
     * The pages of one notebook to read: the core's order, with the page on screen in an editor
     * last, since it is the one most likely to change.
     */
    fun pages(pending: List<String>, shown: Set<String>): List<String> =
        pending.filter { it !in shown } + pending.filter { it in shown }

    /**
     * The notebooks worth a visit: all of them while the core says handwriting waits somewhere
     * ([handwritingWaits]), else only those with pictures not read yet ([withPictures]). Locked and
     * encrypted ones stay in the list for search's note; [order] leaves them out.
     */
    fun waiting(notebooks: List<QueueNotebook>, handwritingWaits: Boolean, withPictures: Set<String>): List<QueueNotebook> =
        notebooks.filter { it.isClosed || handwritingWaits || it.path in withPictures }

    /** The notebooks left out because they are locked or encrypted. */
    fun closed(notebooks: List<QueueNotebook>): List<QueueNotebook> = notebooks.filter { it.isClosed }

    /**
     * Every notebook in [library], walking its folders. Encrypted folders are not opened; a
     * notebook is closed when it is encrypted (or in an encrypted folder), its title is hidden,
     * or it is in [locked]. A readable notebook without an id cannot be opened and is left out.
     */
    fun notebooks(library: InkLibraryHandle, locked: Set<String>): List<QueueNotebook> {
        val found = ArrayList<QueueNotebook>()
        val folders = ArrayDeque(listOf(""))
        while (folders.isNotEmpty()) {
            val folder = folders.removeLast()
            val items = runCatching { library.listFolder(folder, SortOrder.Default) }.getOrDefault(emptyList())
            for (item in items) {
                when (item.kind) {
                    ItemKind.Folder -> if (!item.encrypted) folders.addLast(item.path)
                    ItemKind.Notebook -> {
                        val closed = item.encrypted || item.titleHidden || item.path in locked
                        val id = item.notebookId
                        if (closed || id != null) {
                            found += QueueNotebook(item.path, id.orEmpty(), item.modifiedMs, closed)
                        }
                    }
                    else -> Unit
                }
            }
        }
        return found
    }
}

/**
 * Edits reach the queue through here, so the editor (plain Kotlin) needs no Android code.
 * HandwritingQueue sets [listener]; [lastEditMs] is read for the writing pause.
 */
object HandwritingQueueEdits {
    @Volatile
    var lastEditMs: Long? = null
        private set

    @Volatile
    var listener: ((notebookId: String, path: String) -> Unit)? = null

    fun edited(notebookId: String, path: String, nowMs: Long = System.currentTimeMillis()) {
        lastEditMs = nowMs
        listener?.invoke(notebookId, path)
    }

    /** When the screen was last touched; see [touched]. */
    @Volatile
    var lastTouchMs: Long? = null
        private set

    /** The app's window saw a touch (MainActivity): the queue waits a moment. */
    fun touched(nowMs: Long = System.currentTimeMillis()) {
        lastTouchMs = nowMs
    }
}
