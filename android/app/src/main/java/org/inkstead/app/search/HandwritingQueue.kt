// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import android.content.Context
import android.net.ConnectivityManager
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.math.SearchMathBridge
import org.inkstead.app.recognize.HandwritingReaders
import java.io.File
import java.util.concurrent.Executors
import kotlin.coroutines.coroutineContext

/**
 * The library-wide queue that reads handwriting for search (flow 5, AUD-12): it walks the
 * library's notebooks, the open ones first and then the most recently edited, and has the core
 * recognize each page whose text is missing or out of date ([HandwritingQueueRules]). Search then
 * finds handwriting in notebooks that were never opened, and its "N pages are still being
 * recognized" note counts down as pages finish ([finished]).
 *
 * One page at a time, on a thread of its own at background priority, in the app process only: it
 * starts a moment after the library shows, waits while the app is off screen (no work there, no
 * WorkManager job), while the person writes or records, in battery saver and while the device
 * is hot (thermal status severe or worse). An edited page sends its notebook back to the front
 * once writing stops. Locked and encrypted notebooks are left alone ([closedNotebooks]). Without
 * a recognizer (none until the core engine, AUD-12) it does not run.
 *
 * It also reads the printed text of pictures on notebook pages that have none yet ([NotebookPictures]:
 * pages scanned with Recognize text off or before it read them, pictures that came through sync),
 * in the same order and with the same pauses, where the build has a text reader. The core's count
 * of waiting pages has only handwriting, so the queue counts the pages with such pictures itself
 * ([picturePages]) and search adds them.
 *
 * Call it on the main thread.
 */
object HandwritingQueue {
    /** Pages read since launch. Search runs again when it changes, so its count goes down. */
    var finished by mutableIntStateOf(0)
        private set

    /** Why the queue waits; search mentions it beside its count of waiting pages. */
    var pause by mutableStateOf<QueuePause?>(null)
        private set

    /** Locked or encrypted notebooks it leaves alone, for search's note. */
    var closedNotebooks by mutableIntStateOf(0)
        private set

    /** True when this build reads handwriting for search: not yet, until the core engine comes (AUD-12). */
    val recognizes: Boolean get() = HandwritingReaders.platform != null && SearchMathBridge.search != null

    /** True when this build reads the text of pictures on notebook pages: not yet, until the core engine comes (DOC-13). */
    val readsPictures: Boolean get() = NotebookPictureReader.available && SearchMathBridge.search != null

    /** True when the queue runs at all; without a recognizer (for now) it does not. */
    val runs: Boolean get() = recognizes || readsPictures

    /**
     * Pages with a picture whose text was not read yet, as of the last look at the library, less
     * those read since. Search adds them to the core's count of pages waiting for handwriting.
     */
    var picturePages by mutableIntStateOf(0)
        private set

    /** A picture was read outside the queue (right after a scan was saved): search runs again. Any thread. */
    fun pictureRead() {
        main.post {
            if (picturePages > 0) picturePages--
            finished++
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val worker = Executors.newSingleThreadExecutor { r ->
        Thread({
            android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND)
            r.run()
        }, "inkstead-handwriting").apply { isDaemon = true }
    }.asCoroutineDispatcher()

    private var app: Context? = null
    private var repository: InkRepository? = null
    private var generation = -1
    private var runner: Job? = null
    private var queue: List<QueueNotebook> = emptyList()
    private var needsScan = true
    private var lastScanMs: Long? = null
    private var closedPaths: Set<String> = emptySet()
    private var open: List<String> = emptyList()
    private val editors = LinkedHashSet<EditorController>()
    private val edits = HashMap<String, Int>()
    private val failed = HashSet<String>()

    /** Per notebook path: its pictures still to read, as of the last look. */
    private val pictures = HashMap<String, PicturesToRead>()
    private var needsModel = false
    private var retryAtMs = 0L

    /** Pages waiting at the last scan, less those read since: a big backlog on battery waits. */
    @Volatile
    private var backlog = 0
    private val foreground = MutableStateFlow(false)
    private val wake = Channel<Unit>(Channel.CONFLATED)
    private var observing = false

    /**
     * Starts reading [repository]'s library once it is shown and indexed. Calling it again with
     * the same library ([libraryGeneration], InkRepository.librarySwitches) does nothing.
     */
    fun start(context: Context, repository: InkRepository, libraryGeneration: Int) {
        if (!runs || !repository.core.isNative) return
        if (this.repository === repository && generation == libraryGeneration && runner?.isActive == true) return
        stop()
        app = context.applicationContext
        this.repository = repository
        generation = libraryGeneration
        needsScan = true
        lastScanMs = null
        observe()
        runner = scope.launch {
            // Once the library is on screen.
            delay(START_DELAY_MS)
            run(repository)
        }
    }

    /** Stops reading, when the library closes or another one opens. */
    fun stop() {
        runner?.cancel()
        runner = null
        repository = null
        queue = emptyList()
        failed.clear()
        pictures.clear()
        pause = null
        picturePages = 0
    }

    /** The notebooks open in the workspace's tabs, front tab first. */
    fun setOpen(paths: List<String>) {
        if (open == paths) return
        open = paths
        queue = HandwritingQueueRules.order(queue, open)
    }

    /** Something in the library changed: notebooks may have been added, synced or unlocked. */
    fun libraryChanged() {
        needsScan = true
        wake.trySend(Unit)
    }

    /** An open editor, so the page it shows is read through it, last. */
    fun register(editor: EditorController) {
        editors += editor
    }

    fun unregister(editor: EditorController) {
        editors -= editor
    }

    /** A page was edited: wait until writing stops, then read the notebook again, first. */
    private fun edited(notebookId: String, path: String) {
        edits[notebookId] = (edits[notebookId] ?: 0) + 1
        failed.removeAll { it.startsWith("$notebookId/") }
        if (repository == null || path.isEmpty() || path in closedPaths) return
        queue = HandwritingQueueRules.requeue(QueueNotebook(path, notebookId, System.currentTimeMillis()), queue)
        wake.trySend(Unit)
    }

    private fun observe() {
        if (observing) return
        observing = true
        HandwritingQueueEdits.listener = { id, path -> main.post { edited(id, path) } }
        val lifecycle = ProcessLifecycleOwner.get().lifecycle
        foreground.value = lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)
        lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onStart(owner: LifecycleOwner) {
                foreground.value = true
                libraryChanged()
            }

            override fun onStop(owner: LifecycleOwner) {
                foreground.value = false
            }
        })
    }

    private fun conditions(): QueueConditions {
        val ctx = app
        val power = ctx?.getSystemService(PowerManager::class.java)
        return QueueConditions(
            inBackground = !foreground.value,
            recording = org.inkstead.app.audio.AudioRecorder.isRecording || org.inkstead.app.speech.VoiceNoteRecorder.isRecording,
            lastEditMs = HandwritingQueueEdits.lastEditMs,
            lastTouchMs = HandwritingQueueEdits.lastTouchMs,
            charging = ctx?.getSystemService(android.os.BatteryManager::class.java)?.isCharging != false,
            backlog = backlog,
            batterySaver = power?.isPowerSaveMode == true,
            thermalStatus = power?.currentThermalStatus ?: 0,
            needsModel = needsModel,
            metered = needsModel && ctx?.getSystemService(ConnectivityManager::class.java)?.isActiveNetworkMetered != false,
            nowMs = System.currentTimeMillis(),
        )
    }

    /** Search shows it only beside a count of waiting pages, so it is set even before the first scan. */
    private fun showPause(reason: QueuePause?) {
        if (pause != reason) pause = reason
    }

    // The loop

    private suspend fun run(repository: InkRepository) {
        while (coroutineContext.isActive && this.repository === repository) {
            if (!foreground.value) {
                // Nothing runs while the app is off screen.
                showPause(QueuePause.Background)
                foreground.first { it }
                continue
            }
            val c = conditions()
            val reason = HandwritingQueueRules.pause(c)
            if (reason != null) {
                showPause(reason)
                val wait = when (reason) {
                    QueuePause.Writing ->
                        (HandwritingQueueRules.WRITING_PAUSE_MS - (c.nowMs - (c.lastEditMs ?: c.nowMs))).coerceIn(250, HandwritingQueueRules.WRITING_PAUSE_MS)
                    QueuePause.Touching ->
                        (HandwritingQueueRules.TOUCH_PAUSE_MS - (c.nowMs - (c.lastTouchMs ?: c.nowMs))).coerceIn(250, HandwritingQueueRules.TOUCH_PAUSE_MS)
                    else -> LASTING_PAUSE_POLL_MS
                }
                delay(wait)
                continue
            }
            showPause(null)
            val now = SystemClock.elapsedRealtime()
            if (now < retryAtMs) {
                withTimeoutOrNull(retryAtMs - now) { wake.receive() }
                continue
            }
            val sinceScan = lastScanMs?.let { now - it }
            if (needsScan && (sinceScan == null || sinceScan >= SCAN_INTERVAL_MS)) {
                scan(repository)
                continue
            }
            val next = queue.firstOrNull()
            if (next == null) {
                // Asleep until an edit, a change or a return to the front; a rescan that waits
                // for its interval wakes it too.
                val left = if (needsScan && sinceScan != null) SCAN_INTERVAL_MS - sinceScan else null
                if (left != null) withTimeoutOrNull(left) { wake.receive() } else wake.receive()
                continue
            }
            read(next, repository)
        }
    }

    /** Lists the library's notebooks, when the core says pages are waiting. */
    private suspend fun scan(repository: InkRepository) {
        needsScan = false
        lastScanMs = SystemClock.elapsedRealtime()
        val found = withContext(worker) {
            runCatching {
                val lib = repository.library
                val pending = if (recognizes) SearchMathBridge.search?.search(lib)?.pendingPages() ?: 1 else 0
                backlog = pending.toInt()
                val locked = runCatching { org.inkstead.app.encryption.AppLockBridge.support?.locks(lib)?.lockedPaths() }
                    .getOrNull().orEmpty().toSet()
                val all = HandwritingQueueRules.notebooks(lib, locked)
                val model = pending == 0 || HandwritingReaders.platform?.hasModel(HandwritingReaders.preferredLanguages()) != false
                // Pictures not read yet, in readable notebooks only: a listing of assets/ each.
                val unread = if (readsPictures) {
                    all.filter { !it.isClosed }.associate { b ->
                        b.path to (
                            repository.fileOf(b.path)?.let { dir ->
                                runCatching { NotebookPictureFiles.toRead(dir, objectsOf(lib, b.notebookId)) }.getOrNull()
                            } ?: PicturesToRead.None
                            )
                    }.filterValues { it.pictures.isNotEmpty() }
                } else {
                    emptyMap()
                }
                // Nothing waiting: only the locked ones count, for search's note.
                Triple(HandwritingQueueRules.waiting(all, pending > 0, unread.keys), !model, unread)
            }.onFailure { Log.w(TAG, "Listing the notebooks failed", it) }.getOrNull()
        } ?: return
        if (this.repository !== repository) return
        val (notebooks, missingModel, unread) = found
        needsModel = missingModel
        pictures.clear()
        pictures.putAll(unread)
        val waiting = unread.values.sumOf { it.pages }
        if (picturePages != waiting) picturePages = waiting
        val closed = HandwritingQueueRules.closed(notebooks)
        closedPaths = closed.map { it.path }.toSet()
        if (closedNotebooks != closed.size) closedNotebooks = closed.size
        queue = HandwritingQueueRules.order(notebooks, open)
    }

    /**
     * Reads the waiting pages of one notebook, one at a time: its handwriting, then the pictures
     * whose text was never read. It leaves the queue once all of them are read and it was not
     * edited meanwhile.
     */
    private suspend fun read(book: QueueNotebook, repository: InkRepository) {
        val editsBefore = edits[book.notebookId] ?: 0
        if (recognizes && !readHandwriting(book, repository)) return
        if (readsPictures && !readPictures(book, repository)) return
        if (this.repository !== repository) return
        if ((edits[book.notebookId] ?: 0) == editsBefore) drop(book)
    }

    /** True to go on with the notebook; false when the queue must stop here (a pause, a turn, no model). */
    private fun stillOn(book: QueueNotebook, repository: InkRepository): Boolean =
        this.repository === repository && HandwritingQueueRules.pause(conditions()) == null && queue.firstOrNull()?.path == book.path

    private suspend fun readHandwriting(book: QueueNotebook, repository: InkRepository): Boolean {
        val opened: Pair<InkNotebookHandle, List<String>>? = withContext(worker) {
            runCatching {
                val notebook = repository.library.openNotebook(book.notebookId)
                notebook to notebook.pagesToRecognize()
            }.getOrNull()
        }
        if (this.repository !== repository) return false
        if (opened == null) {
            // Its pictures are read from its folder all the same.
            return true
        }
        val (notebook, pending) = opened
        val shown = editors.filter { it.notebookId == book.notebookId }.map { it.state.currentPage.id }.toSet()
        val lib: InkLibraryHandle = repository.library
        for (id in HandwritingQueueRules.pages(pending, shown)) {
            if (!coroutineContext.isActive || !stillOn(book, repository)) return false
            val key = "${book.notebookId}/$id"
            if (key in failed) continue
            // A page open in an editor is read through that editor, with what is on screen.
            val held = editors.firstNotNullOfOrNull { e -> if (e.notebookId == book.notebookId) e.openPageHandle(id) else null }
            val started = SystemClock.elapsedRealtime()
            val result = withContext(worker) {
                runCatching {
                    (held ?: notebook.openPage(id)).recognizePage()
                    SearchMathBridge.search?.search(lib)?.refreshSearchSources(book.path)
                }
            }
            if (this.repository !== repository) return false
            val error = result.exceptionOrNull()
            if (error != null) {
                Log.w(TAG, "Recognizing a page failed", error)
                if (needsModel) {
                    // The model could not download: try again later, on any page.
                    retryAtMs = SystemClock.elapsedRealtime() + MODEL_RETRY_MS
                    return false
                }
                // This page is skipped until its notebook is edited again.
                failed += key
                continue
            }
            needsModel = false
            finished++
            if (backlog > 0) backlog--
            // A rest after each page, longer on battery: the reading never takes the device.
            val charging = app?.getSystemService(android.os.BatteryManager::class.java)?.isCharging != false
            delay(HandwritingQueueRules.rest(SystemClock.elapsedRealtime() - started, charging))
        }
        return true
    }

    /** Reads the pictures of the notebook that have no text yet, in page order, one at a time. */
    private suspend fun readPictures(book: QueueNotebook, repository: InkRepository): Boolean {
        val dir = repository.fileOf(book.path) ?: return true
        val lib: InkLibraryHandle = repository.library
        // Looked at again: the save may have read some, sync may have brought more.
        val todo = withContext(worker) {
            runCatching { NotebookPictureFiles.toRead(dir, objectsOf(lib, book.notebookId)) }.getOrNull()
        } ?: return true
        if (this.repository !== repository) return false
        val before = pictures[book.path]?.pages ?: 0
        if (todo.pages != before) picturePages = (picturePages - before + todo.pages).coerceAtLeast(0)
        pictures[book.path] = todo
        var left = todo
        for (picture in todo.pictures) {
            if (!coroutineContext.isActive || !stillOn(book, repository)) return false
            val key = "${book.notebookId}/${picture.src}"
            if (key in failed) continue
            val read = withContext(worker) {
                runCatching {
                    NotebookPictureReader.read(lib, book.path, picture.src, File(dir, picture.src)).also { ok ->
                        if (ok) SearchMathBridge.search?.search(lib)?.refreshSearchSources(book.path)
                    }
                }.getOrDefault(false)
            }
            if (this.repository !== repository) return false
            if (!read) {
                // Skipped until its notebook is edited again (or being read by the save just now).
                failed += key
                continue
            }
            val next = PicturesToRead(left.pictures - picture)
            picturePages = (picturePages - (left.pages - next.pages)).coerceAtLeast(0)
            left = next
            pictures[book.path] = left
            finished++
        }
        return true
    }

    /**
     * A page's objects through the core, for a page whose preview is missing or older than the
     * page (it came through sync): the notebook opens only when such a page is met.
     */
    private fun objectsOf(lib: InkLibraryHandle, notebookId: String): (String) -> List<org.inkstead.app.ink.CanvasObject>? {
        val notebook by lazy { runCatching { lib.openNotebook(notebookId) }.getOrNull() }
        return { pageId ->
            runCatching {
                notebook?.let { nb -> org.inkstead.app.canvas.CanvasBridge.support.page(nb.openPage(pageId))?.objects() }
            }.getOrNull()
        }
    }

    private fun drop(book: QueueNotebook) {
        queue = queue.filter { it.path != book.path }
    }

    private const val TAG = "HandwritingQueue"
    private const val START_DELAY_MS = 2_000L
    private const val SCAN_INTERVAL_MS = 20_000L
    private const val LASTING_PAUSE_POLL_MS = 3_000L
    private const val MODEL_RETRY_MS = 5 * 60_000L
}
