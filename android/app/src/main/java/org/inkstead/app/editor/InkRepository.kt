// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.InkCore
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.NotebookInfo
import org.inkstead.app.ink.PendingJoin
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.ChangeKind
import org.inkstead.app.library.CloudAuthRequest
import org.inkstead.app.library.CloudProvider
import org.inkstead.app.library.DeviceNames
import org.inkstead.app.library.Handoff
import org.inkstead.app.library.IndexStatus
import org.inkstead.app.library.LanDiscovery
import org.inkstead.app.library.LibraryChange
import org.inkstead.app.library.LibraryObserver
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.NoteSession
import org.inkstead.app.library.PairingRequest
import org.inkstead.app.library.SYNC_PLATFORM
import org.inkstead.app.library.SyncState
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.SyncText
import org.inkstead.app.library.TransportText
import org.inkstead.app.sync.NsdLanAdapter
import java.io.File
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executor
import java.util.concurrent.Executors

/**
 * The library on this device and the way into the editors. The library folder is
 * `files/Library` in the app's private storage (or the folder a joined library went into), the
 * search index `no_backup/index` and the sync keys `no_backup/sync` (never inside the library),
 * and the device id lives in shared preferences.
 *
 * Screens read through [io], which runs on a background thread, and call [changed] after they
 * change the library so that every list reloads. Changes from other devices arrive through the
 * core's observer: lists reload, open editors are told through [addDocumentListener], and
 * [syncStatus], [handoff] and [settingsRevision] update on the main thread.
 */
class InkRepository(
    val core: InkCore,
    libraryPath: String,
    private val indexRoot: String?,
    private val deviceId: () -> String?,
    private val mainExecutor: Executor,
    /** Where the core keeps the sync keys; null for previews and tests. */
    private val appDataDir: String? = null,
    /** Remembers the folder of a joined or recovered library across launches. */
    private val rememberLibrary: (String) -> Unit = {},
    /** The device name the sync screens suggest. */
    val defaultDeviceName: String = "Android",
    /** Makes the folder for a joined or recovered library. */
    private val newLibraryDir: () -> File = { File(libraryPath + "-" + System.currentTimeMillis()) },
    /** The platform's LAN discovery (SYN-09); null for previews and tests. */
    private val lanDiscovery: LanDiscovery? = null,
    /** Whether LAN sync was on when the app last ran, and where to remember it. */
    lanEnabled: Boolean = true,
    private val saveLanEnabled: (Boolean) -> Unit = {},
    /** Runs a task on the main thread after a delay; the connecting window uses it to end on time. */
    private val mainDelayed: (Long, Runnable) -> Unit = { _, _ -> },
    /** The clock for the connecting window; tests set their own. */
    private val clock: () -> Long = System::currentTimeMillis,
    /** The folder of libraries shared with this device (M8); null for previews and tests. */
    val sharedLibrariesDir: File? = null,
    /** Forgets the open shared library once this person's own library is open again (M8). */
    private val leftSharedLibrary: () -> Unit = {},
    /** The working copy of this person's library in a cloud folder, when there is one (M8). */
    private val cloudFolderWorkingCopy: () -> File? = { null },
    /** The cloud folder side of the core (M8); null when the core has none. */
    private val cloudFolder: () -> org.inkstead.app.cloudfolder.CloudFolderSupport? = { null },
    /** True when [libraryPath] is the working copy of a library in a cloud folder. */
    cloudFolderOpen: Boolean = false,
    /** The library on this device, for going back from a cloud folder. */
    private val deviceLibraryDir: () -> File = { File(libraryPath) },
    /** Pauses the cloud folder during a shared visit or saves its working copy to the kept list before replacing My library. */
    private val leftCloudFolder: suspend (forSharedLibrary: Boolean) -> Unit = {},
    private val resumedCloudFolder: suspend () -> Unit = {},
    /**
     * Runs a library switch while no cloud folder mirror run holds the library. In the app it waits a limited time,
     * then fails without switching. Tests run the switch at once.
     */
    private val switchGate: suspend (suspend () -> Unit) -> Unit = { it() },
    private val flushEditorSaves: () -> Unit = ExecutorSaveScheduler::flushAll,
    private val hasUnsavedEditorWork: () -> Boolean = ExecutorSaveScheduler::anyUnsaved,
) {
    @Volatile
    private var libraryPath: String = libraryPath

    @Volatile
    private var opened: InkLibraryHandle? = null

    /** True while the open library is the working copy of a library in a cloud folder (M8). */
    @Volatile
    var inCloudFolder: Boolean = cloudFolderOpen
        private set

    /**
     * Called on the main thread after a change to the open library, made here or reported by
     * the core; the cloud folder mirror runs a few seconds later.
     */
    @Volatile
    var onLibraryChange: (() -> Unit)? = null

    /** The open library. The first call opens it. */
    val library: InkLibraryHandle
        get() = opened ?: synchronized(this) {
            opened ?: open().also {
                opened = it
                attach(it)
            }
        }

    /**
     * True once the library is open and its sync status read, which [start] does off the main
     * thread when the app starts. Until then the app shows a quiet loading screen.
     */
    var ready by mutableStateOf(false)
        private set

    /** Opening the library failed, also after retrying. */
    var openFailed by mutableStateOf(false)
        private set

    /** Bumped after every change to the library; lists use it as a key to reload. */
    var revision by mutableIntStateOf(0)
        private set

    /** Open history lives on this device and does not change library files. */
    var recentRevision by mutableIntStateOf(0)
        private set

    /** The search index, or null before [prepare] has run. */
    var indexStatus by mutableStateOf<IndexStatus?>(null)
        private set

    /** Flow 11: while a long reindex runs, how far it is ("Indexing, 26%"); null otherwise. */
    var indexProgress by mutableStateOf<IndexStatus?>(null)
        private set

    /**
     * Bumped when the core's index is ready again after a read found it still filling. Reads of
     * links, mentions, tags and databases key on it, because a finished reindex alone does not
     * change [revision] (the core builds an index on first use without telling the app).
     */
    var indexRevision by mutableIntStateOf(0)
        private set

    /** True while a read waits in [awaitIndex] for the core to finish its index. */
    var indexWaiting by mutableStateOf(false)
        private set

    private var indexWait: kotlinx.coroutines.CompletableDeferred<Unit>? = null

    /** A wait for the index failed: stop waiting, so a broken index cannot make screens read again and again. */
    private var indexBroken = false

    /** The sync status, kept current by the core's observer (SYN-12). */
    var syncStatus by mutableStateOf(SyncStatus.Off)
        private set

    /** A new device waiting to be added after an offer (SYN-06), or null. */
    var pairingRequest by mutableStateOf<PairingRequest?>(null)
        private set

    /**
     * Add a device is open and answers [pairingRequest] itself. Otherwise the app frame asks,
     * for requests that come without an offer (own cloud, SYN-29).
     */
    var addDeviceOpen by mutableStateOf(false)

    /** The latest position on another device (SYN-11), or null. */
    var handoff by mutableStateOf<Handoff?>(null)
        private set

    /** Bumped when synced settings or pen presets changed on another device (SYN-10). */
    var settingsRevision by mutableIntStateOf(0)
        private set

    /**
     * Bumped when the core reports a change to encryption (M8, SYN-23): a lock, an unlock or a
     * setting. The core sends it as a Settings change with the path "encryption".
     */
    var encryptionRevision by mutableIntStateOf(0)
        private set

    /** Bumped when someone else's presence changed (M8, SYN-26): read the peers again. */
    var presenceRevision by mutableIntStateOf(0)
        private set

    /** Bumped when the people, invites or join requests of a shared library changed (M8). */
    var membersRevision by mutableIntStateOf(0)
        private set

    /** Bumped each time another library becomes the open one. */
    var librarySwitches by mutableIntStateOf(0)
        private set

    /** LAN sync on this device (SYN-09). The core keeps its own copy; this one is for the UI. */
    var lanEnabled by mutableStateOf(lanEnabled)
        private set

    private val documentListeners = CopyOnWriteArrayList<(String?) -> Unit>()
    private val changeListeners = CopyOnWriteArrayList<() -> Unit>()

    /** Sync calls that need no answer run here, in order, off the main thread. */
    private val syncExecutor = Executors.newSingleThreadExecutor { r -> Thread(r, "inkstead-sync").apply { isDaemon = true } }

    @Volatile
    private var online: Boolean? = null

    /**
     * When the first connection after start (or after coming back to the foreground) began, or
     * null once the core reached the server or gave up with an error. Until then the core's
     * "Offline" means "not connected yet" and the app says Connecting.
     */
    @Volatile
    private var connectingSince: Long? = clock()

    private var lastDocumentReload = 0L

    private val observer = LibraryObserver { change -> mainExecutor.execute { onChange(change) } }

    private fun open(): InkLibraryHandle {
        val support = cloudFolder()
        return when {
            inCloudFolder && appDataDir != null && support != null -> support.open(libraryPath, appDataDir, deviceId())
            appDataDir != null -> core.openLibraryWith(libraryPath, appDataDir, deviceId())
            else -> core.openLibrary(libraryPath, deviceId())
        }
    }

    private fun attach(lib: InkLibraryHandle) {
        runCatching { lib.setObserver(observer) }
        lanDiscovery?.let { discovery ->
            discovery.sink = lib
            runCatching { lib.setLanAdapter(discovery) }
        }
        runCatching { lib.setLanEnabled(lanEnabled) }
        online?.let { value -> runCatching { lib.setOnline(value) } }
        mainExecutor.execute { refreshSync() }
    }

    @androidx.annotation.VisibleForTesting
    internal fun onChange(change: LibraryChange) {
        when (change.kind) {
            ChangeKind.Tree -> changed()
            ChangeKind.Document -> {
                onLibraryChange?.invoke()
                documentListeners.forEach { it(change.path) }
                // Lists show modified times and thumbnails; reload them now and then, not per stroke.
                val now = System.currentTimeMillis()
                if (now - lastDocumentReload > DOCUMENT_RELOAD_MS) {
                    lastDocumentReload = now
                    changed()
                }
            }
            ChangeKind.Status -> refreshStatus()
            ChangeKind.Settings -> {
                if (change.path == ENCRYPTION_SETTING) {
                    // A lock or an encryption change: no list read before it may show a title or preview again.
                    listings.clear()
                    encryptionRevision++
                } else {
                    settingsRevision++
                }
                changeListeners.forEach { it() }
            }
            ChangeKind.Handoff -> refreshHandoff()
            ChangeKind.Presence -> presenceRevision++
            ChangeKind.Members -> membersRevision++
        }
    }

    fun changed() {
        revision++
        onLibraryChange?.invoke()
        changeListeners.forEach { it() }
    }

    /** Calls [listener] after every change to the library's items or settings, on the thread that made it. */
    fun addChangeListener(listener: () -> Unit) {
        changeListeners += listener
    }

    /**
     * The last listing of each folder, so a folder shows its items in its first frame when it
     * comes back (after closing an editor, C5) instead of an empty grid until the read is done.
     * Main thread only; the next read replaces it.
     */
    private val listings = HashMap<String, List<org.inkstead.app.library.LibraryItem>>()

    fun cachedListing(key: String): List<org.inkstead.app.library.LibraryItem>? = listings[key]

    fun cacheListing(key: String, items: List<org.inkstead.app.library.LibraryItem>) {
        listings[key] = items
    }

    /**
     * Opens the library on a background thread and reads its sync status. Opening can fail for a
     * moment while the previous process still lets go of the library files (right after an
     * update), so it is tried a few times before [openFailed] is set. Call on the main thread.
     */
    suspend fun start() {
        if (ready) return
        openFailed = false
        for (attempt in 0 until OPEN_ATTEMPTS) {
            val t0 = android.os.SystemClock.elapsedRealtime()
            val result = runCatching { withContext(Dispatchers.IO) { library } }
            android.util.Log.i("InksteadPerf", "library open ms=${android.os.SystemClock.elapsedRealtime() - t0} ok=${result.isSuccess}")
            result.exceptionOrNull()?.let { android.util.Log.w("Inkstead", "Opening the library failed (try ${attempt + 1})", it) }
            if (result.isSuccess) {
                refreshSync()
                ready = true
                return
            }
            kotlinx.coroutines.delay(OPEN_RETRY_MS * (attempt + 1))
        }
        openFailed = true
    }

    /** Runs [block] on a background thread. Calls into the core can block on disk. */
    suspend fun <T> io(block: InkLibraryHandle.() -> T): T = withContext(Dispatchers.IO) { library.block() }

    suspend fun markRecent(path: String) {
        io { markOpened(path) }
        recentRevision++
    }

    suspend fun clearRecent() {
        io { clearRecent(indexDir()) }
        recentRevision++
    }

    /**
     * Reads the sync status again, for screens that show "last synced" while open: contact over
     * the same Wi-Fi updates it without always announcing a status change. Call on the main thread.
     */
    suspend fun reloadStatus() {
        val status = runCatching { io { syncStatus() } }.getOrNull() ?: return
        if (status != syncStatus) syncStatus = status
    }

    /**
     * Purges the trash (30 days, ORG-05), attaches the index and brings it up to date. Called
     * when the app opens and again when it comes back to the foreground.
     */
    suspend fun prepare(firstTime: Boolean) = kotlinx.coroutines.coroutineScope {
        // Flow 11: a reindex that takes a while (a big folder) shows its progress in the sidebar.
        val watch = launch {
            kotlinx.coroutines.delay(INDEX_SHOW_AFTER_MS)
            while (true) {
                val now = runCatching { withContext(Dispatchers.IO) { library.indexStatus() } }.getOrNull()
                if (now != null && !now.ready && now.total > 0) indexProgress = now
                kotlinx.coroutines.delay(INDEX_POLL_MS)
            }
        }
        // Index reads made meanwhile wait for this reindex instead of starting their own (awaitIndex).
        val own = if (indexWait == null) kotlinx.coroutines.CompletableDeferred<Unit>().also {
            indexWait = it
            indexWaiting = true
        } else null
        val status = try {
            runCatching {
                io {
                    if (firstTime) {
                        purgeTrash(TRASH_RETENTION_DAYS)
                        indexDir()?.let { attachIndex(it) }
                    }
                    reindex()
                }
            }.getOrNull()
        } finally {
            if (own != null) {
                indexWait = null
                indexWaiting = false
                own.complete(Unit)
            }
        }
        watch.cancel()
        indexProgress = null
        indexStatus = status
        if (status?.ready == true) indexBroken = false
        changed()
        refreshSync()
    }

    /**
     * True when the core is still filling its index, so links, tags and database rows read now
     * may be incomplete. Ask before the read: a fill that ends during the read still left it partial.
     */
    suspend fun indexFilling(): Boolean {
        if (indexBroken) return false
        return runCatching { withContext(Dispatchers.IO) { library.indexStatus() } }.getOrNull()?.ready == false
    }

    /**
     * Waits until the core's index is complete, then bumps [indexRevision] so index reads run again.
     * The core runs one reindex at a time, so this reindex first waits for the one filling the index
     * and then only checks the folder; it returns the core's own "ready" status. Main thread only.
     */
    suspend fun awaitIndex() {
        indexWait?.let { it.await(); return }
        val wait = kotlinx.coroutines.CompletableDeferred<Unit>()
        indexWait = wait
        indexWaiting = true
        try {
            val status = withContext(NonCancellable + Dispatchers.IO) { runCatching { library.reindex() }.getOrNull() }
            if (status?.ready == true) indexStatus = status else indexBroken = true
        } finally {
            indexWait = null
            indexWaiting = false
            indexRevision++
            wait.complete(Unit)
        }
    }

    /** The index of the default library stays where M2 put it; other libraries get their own. */
    private fun indexDir(): String? {
        val root = indexRoot ?: return null
        val name = File(libraryPath).name
        val dir = if (name == DEFAULT_LIBRARY) File(root) else File(File(root).parentFile, "index-$name")
        return dir.apply { mkdirs() }.absolutePath
    }

    /** The full path of a library item on disk, for images and imports. Null for the stub. */
    fun fileOf(path: String): File? = if (core.isNative) File(libraryPath, path) else null

    val libraryRoot: String get() = libraryPath

    fun notebooks(): List<NotebookInfo> = library.listNotebooks()

    fun createNotebook(title: String): NotebookInfo = library.createNotebook(title)

    /** Runs every waiting save of the app's editors (notebooks, notes, PDF ink, ink blocks) now. Doesn't wait. */
    fun flushSaves() = flushEditorSaves()

    /** True while any editor of the app has a save waiting or running, or a save that failed. */
    fun hasUnsavedWork(): Boolean = hasUnsavedEditorWork()

    /** Opens the editor for a notebook, on [pageId] when given. Call [EditorController.close] when done. */
    fun openEditor(notebookId: String, pageId: String? = null): EditorController {
        val saver = ExecutorSaveScheduler()
        val controller = EditorController(
            core, library, library.openNotebook(notebookId), saver, mainExecutor,
            canvas = org.inkstead.app.canvas.CanvasBridge.support,
            startPageId = pageId,
        )
        return controller
    }

    /** Opens a Markdown note. Flush and shut down the returned scheduler when the editor closes. */
    fun openNote(path: String, onSaveFailed: (Throwable) -> Unit): Pair<NoteSession, ExecutorSaveScheduler> {
        val handle = library.openNote(path)
        val saver = ExecutorSaveScheduler()
        try {
            val session = NoteSession(handle, saver, onSaveFailed = { e ->
                mainExecutor.execute { if (!handle.retiredByLock()) onSaveFailed(e) }
            })
            return session to saver
        } catch (e: Exception) {
            saver.shutdown()
            throw e
        }
    }

    /**
     * After a note closes: while it still has its new-note name ([untitled]), it takes its first
     * heading as its name. Runs in the background; lists reload when the name changed.
     */
    fun nameFromHeading(path: String, untitled: String) {
        syncExecutor.execute {
            val renamed = runCatching { library.titleFromHeading(path, untitled) }.getOrNull()
            if (renamed != null) mainExecutor.execute { changed() }
        }
    }

    /** The folder a note lives in, for the context line and new notes made from links. */
    fun folderOf(path: String): String = LibraryPaths.parentOf(path)

    // Sync

    /**
     * Calls [listener] on the main thread with the path of every document another device
     * changed (null when the core does not say which). Open editors use it to pull the changes.
     */
    fun addDocumentListener(listener: (String?) -> Unit) {
        documentListeners += listener
    }

    fun removeDocumentListener(listener: (String?) -> Unit) {
        documentListeners -= listener
    }

    /** Reads status and handoff again. Main thread; both calls are cheap and never wait for the network. */
    fun refreshSync() {
        refreshStatus()
        refreshHandoff()
    }

    private fun refreshStatus() {
        val raw = runCatching { library.syncStatus() }.getOrDefault(SyncStatus.Off)
        if (SyncText.connected(raw)) connectingSince = null
        val since = connectingSince
        syncStatus = SyncText.shown(raw, since, clock(), networkDown = online == false)
        // Read again when the window ends, so a library that really is offline says so.
        // Only while the window is still open: once it has passed the status is final, and
        // rescheduling with a delay of zero or less would spin the main thread (ANRs, M4 test).
        val remaining = if (since != null && raw.state == SyncState.Offline) SyncText.CONNECT_WINDOW_MS - (clock() - since) else 0L
        if (remaining > 0) {
            mainDelayed(remaining + 50) { if (opened != null) refreshStatus() }
        }
        pairingRequest = runCatching { library.pairingRequest() }.getOrNull()
    }

    private fun refreshHandoff() {
        handoff = runCatching { library.handoff() }.getOrNull()
    }

    /** Runs [block] on the sync thread and ignores failures: for calls nobody waits on. */
    private fun later(block: InkLibraryHandle.() -> Unit) {
        syncExecutor.execute { runCatching { library.block() } }
    }

    /** From the network monitor. Remembered, so a library opened later starts with it too. */
    fun setOnline(value: Boolean) {
        if (online == value) return
        online = value
        later { setOnline(value) }
    }

    /** The app went to the background. */
    fun pause() = later { pause() }

    /** The app came back: the core reconnects and rescans the folder (SYN-02). */
    fun resume() {
        connectingSince = clock()
        later { resume() }
    }

    fun syncNow() = later { syncNow() }

    /** Turns away a device still waiting to be added, for when "Add a device" closes unanswered. */
    fun turnAwayPairing() {
        // Cleared at once, so nothing asks about this device again while the answer goes out.
        val waiting = pairingRequest
        pairingRequest = null
        if (waiting != null) {
            later { answerPairing(waiting.id, false) }
        }
    }

    fun setPosition(path: String, pageId: String?) = later { setPosition(path, pageId) }

    fun setSetting(key: String, value: String) = later { setSetting(key, value) }

    /** Reads a synced setting on the calling thread; it comes from local storage. */
    fun setting(key: String): String? = runCatching { library.setting(key) }.getOrNull()

    /** A join started with [startJoin]: show [confirmCode], then call [finishJoin] or [cancelJoin]. */
    class Joining internal constructor(internal val pending: PendingJoin, internal val dir: File) {
        val confirmCode: String get() = pending.confirmCode
    }

    /**
     * Starts joining the library another device offers (SYN-06) into a new folder. Returns once
     * this device's keys went over, with the code both screens show. Runs on the IO dispatcher.
     */
    /** Whether [word] is one of the six pairing words. */
    fun isPairingWord(word: String): Boolean = core.isPairingWord(word)

    /** Deterministic cryptographic fingerprint of a device's public key (SYN-07). */
    fun deviceFingerprint(deviceId: String): String = core.deviceFingerprint(deviceId)

    suspend fun startJoin(offer: String, serverUrl: String?, deviceName: String): Joining =
        beginJoin { dir -> core.startJoin(offer, serverUrl, dir, keysDir(), deviceName, SYNC_PLATFORM) }

    private suspend fun beginJoin(start: (String) -> PendingJoin): Joining {
        val dir = newLibraryDir()
        // Not cancellable, so a join that started while the caller went away is still given up.
        val joining = withContext(Dispatchers.IO + NonCancellable) {
            if (core.isNative) dir.mkdirs()
            try {
                Joining(start(dir.absolutePath), dir)
            } catch (e: Throwable) {
                dir.delete()
                throw e
            }
        }
        if (!currentCoroutineContext().isActive) cancelJoin(joining)
        currentCoroutineContext().ensureActive()
        return joining
    }

    /**
     * Waits until the other device added this one, then makes the joined library the open one.
     * The library that was open stays on disk, untouched. [onAdded] runs once the other device
     * said yes, while the library opens. Waits on the other user, up to five minutes. Call
     * [cancelJoin] when it fails or is no longer wanted.
     */
    suspend fun finishJoin(joining: Joining, onAdded: () -> Unit = {}) {
        val handle = withContext(Dispatchers.IO) { joining.pending.finish() }
        onAdded()
        switchGate { install(joining.dir, handle) }
    }

    /** Gives up on a join; the other device sees this one leave. Safe to call more than once. */
    fun cancelJoin(joining: Joining) {
        syncExecutor.execute {
            runCatching { joining.pending.cancel() }
            // Only an empty folder goes; a join that got through keeps its library.
            joining.dir.delete()
        }
    }

    /** Restores the library with the recovery code (SYN-08) and makes it the open one. */
    suspend fun recover(recoveryCode: String, serverUrl: String, deviceName: String) = switchGate {
        switchTo { dir -> core.recoverLibrary(recoveryCode, serverUrl, dir, keysDir(), deviceName, SYNC_PLATFORM) }
    }

    /**
     * Restores a backup (SYN-22) into a new folder and makes it the open library. [restore]
     * unpacks it into the folder it is given, on the IO dispatcher. The library that was open
     * stays on disk, untouched, as after a join.
     */
    suspend fun openRestored(restore: (String) -> Unit) = switchGate {
        switchTo { dir ->
            try {
                restore(dir)
            } catch (e: Throwable) {
                // The core empties the folder when a restore fails; nothing is left to keep.
                File(dir).delete()
                throw e
            }
            if (appDataDir != null) core.openLibraryWith(dir, appDataDir, deviceId()) else core.openLibrary(dir, deviceId())
        }
    }

    // LAN and own cloud (M2b part 2)

    /** Turns LAN sync on or off on this device and remembers it. */
    fun setLanSync(value: Boolean) {
        if (lanEnabled == value) return
        lanEnabled = value
        saveLanEnabled(value)
        later { setLanEnabled(value) }
    }

    /** Starts signing in to [provider] for the open library. Open the URL in the browser. */
    suspend fun cloudAuthStart(provider: CloudProvider, clientId: String): CloudAuthRequest =
        io { cloudAuthStart(provider, clientId, TransportText.redirectUri(provider)) }

    /**
     * Finishes signing in with the redirect URL and starts syncing through that cloud. Returns
     * the recovery code, which is new when this turned sync on.
     */
    suspend fun cloudAuthFinish(redirectUrl: String): String? {
        val code = io {
            cloudAuthFinish(redirectUrl, defaultDeviceName, SYNC_PLATFORM)
            runCatching { recoveryCode() }.getOrNull()
        }
        refreshSync()
        return code
    }

    suspend fun disableCloudSync(provider: CloudProvider) {
        io { disableCloudSync(provider) }
        refreshSync()
    }

    /**
     * Folder sync over WebDAV or Nextcloud (SYN-19), or signing in again with a new app
     * password. Returns the recovery code, which is new when this turned sync on.
     */
    suspend fun connectWebDav(url: String, user: String, password: String): String? {
        val code = io {
            enableWebDavSync(url.trim(), user.trim(), password, defaultDeviceName, SYNC_PLATFORM)
            runCatching { recoveryCode() }.getOrNull()
        }
        refreshSync()
        return code
    }

    suspend fun disableWebDavSync() {
        io { disableWebDavSync() }
        refreshSync()
    }

    /** The WebDAV folder and user name the open library syncs through, or null. */
    suspend fun webDavAccount(): Pair<String, String>? = io { webDavSyncAccount() }

    /** WebDAV folder sync stopped on a plain-http address outside the person's own network (#877). */
    suspend fun webDavNeedsHttps(): Boolean = io { this.webDavNeedsHttps() }

    /** Joins the library that syncs through this WebDAV folder; then [finishJoin] as usual. */
    suspend fun startJoinFromWebDav(url: String, user: String, password: String, deviceName: String): Joining =
        beginJoin { dir -> core.startJoinFromWebDav(url.trim(), user.trim(), password, dir, keysDir(), deviceName, SYNC_PLATFORM) }

    /** Starts signing in on a device that joins through the cloud; then call [startJoinFromCloud]. */
    suspend fun cloudAuthStartForJoin(provider: CloudProvider, clientId: String): CloudAuthRequest =
        withContext(Dispatchers.IO) { core.cloudAuthStartForJoin(provider, clientId, TransportText.redirectUri(provider)) }

    /**
     * Starts joining a library whose devices sync through [provider], with the URL the browser
     * came back with. Then the same steps as [startJoin]: show the code, [finishJoin] or
     * [cancelJoin].
     */
    suspend fun startJoinFromCloud(provider: CloudProvider, clientId: String, redirectUrl: String, deviceName: String): Joining =
        beginJoin { dir -> core.startJoinFromCloud(provider, clientId, redirectUrl, dir, keysDir(), deviceName, SYNC_PLATFORM) }

    // Libraries in cloud folders (M8)

    /**
     * Opens the library in the working copy [dir] in cloud folder mode and makes it the open
     * one. [prepare] fills the working copy first (on the IO dispatcher); [opened] runs right
     * after opening, before the library is shown, also on the IO dispatcher. The library that was
     * open stays on disk, untouched, and stays the one this device goes back to.
     */
    suspend fun openCloudFolder(dir: File, prepare: () -> Unit = {}, opened: (InkLibraryHandle) -> Unit = {}) {
        val support = cloudFolder() ?: throw UnsupportedOperationException("This build has no libraries in folders.")
        val keys = appDataDir ?: keysDir()
        val handle = withContext(Dispatchers.IO) {
            prepare()
            support.open(dir.absolutePath, keys, deviceId()).also(opened)
        }
        install(dir, handle, remember = false, cloud = true)
    }

    /** Goes back to the library on this device after a library in a folder. Nothing is copied or deleted. */
    suspend fun openDeviceLibrary(beforeInstall: () -> Unit = {}) {
        val dir = deviceLibraryDir()
        val handle = withContext(Dispatchers.IO) {
            if (core.isNative) dir.mkdirs()
            if (appDataDir != null) core.openLibraryWith(dir.absolutePath, appDataDir, deviceId()) else core.openLibrary(dir.absolutePath, deviceId())
        }
        withContext(Dispatchers.IO) { beforeInstall() }
        install(dir, handle, remember = false, cloud = false)
    }

    /** The keys folder; previews and tests without one use a folder next to the library. */
    private fun keysDir(): String = appDataDir ?: "$libraryPath-keys"

    // Shared libraries (M8)

    /** Where the core keeps the sync keys, for joining a shared library. */
    val keysDirectory: String get() = keysDir()

    /**
     * The path of this person's own library ("My library"): the library in a cloud folder when
     * there is one, else the one on this device. A shared library never counts.
     */
    val ownLibraryPath: String get() = (cloudFolderWorkingCopy() ?: deviceLibraryDir()).absolutePath

    /** True when [path] is a library shared with this device. */
    fun isSharedLibrary(path: String): Boolean {
        val root = sharedLibrariesDir ?: return false
        return File(path).absolutePath.startsWith(root.absolutePath + File.separator)
    }

    /** Opens this person's own library again: the cloud folder in cloud folder mode, or the one on this device. */
    suspend fun openOwnLibrary() = switchGate {
        val copy = cloudFolderWorkingCopy()
        val support = cloudFolder()
        if (copy != null && support != null) {
            val keys = keysDir()
            val handle = withContext(Dispatchers.IO) { support.open(copy.absolutePath, keys, deviceId()) }
            install(copy, handle, remember = false, cloud = true)
            resumedCloudFolder()
        } else {
            openDeviceLibrary()
        }
    }

    /**
     * A new empty folder under [sharedLibrariesDir] for a library that is joined or shared from
     * this one. Runs on the calling thread.
     */
    fun newSharedLibraryDir(): File {
        val root = sharedLibrariesDir ?: File("$libraryPath-shared")
        root.mkdirs()
        val taken = root.list()?.toSet().orEmpty()
        return File(root, org.inkstead.app.collab.CollabText.newFolderName(taken, clock())).apply { if (core.isNative) mkdirs() }
    }

    /**
     * Makes the library at [path], already on this device, the open one. Nothing moves; the
     * path is remembered so the app opens it again next time.
     */
    suspend fun openExisting(path: String) {
        if (File(path).absolutePath == File(libraryPath).absolutePath) return
        switchGate {
            val handle = withContext(Dispatchers.IO) {
                if (appDataDir != null) core.openLibraryWith(path, appDataDir, deviceId()) else core.openLibrary(path, deviceId())
            }
            install(File(path), handle)
        }
    }

    /** Makes [handle], a library the core just made in [dir] (a join or a share), the open one. */
    suspend fun adopt(dir: File, handle: InkLibraryHandle) = switchGate { install(dir, handle) }

    private suspend fun switchTo(make: (String) -> InkLibraryHandle) {
        val dir = newLibraryDir()
        val handle = withContext(Dispatchers.IO) {
            if (core.isNative) dir.mkdirs()
            make(dir.absolutePath)
        }
        install(dir, handle)
    }

    private suspend fun install(dir: File, handle: InkLibraryHandle, remember: Boolean = true, cloud: Boolean = false) {
        val shared = isSharedLibrary(dir.absolutePath)
        // Update the cloud-folder state before replacing the open library. A failed write aborts the switch.
        if (!cloud) leftCloudFolder(shared)
        withContext(Dispatchers.IO) {
            val old = synchronized(this@InkRepository) {
                opened.also { old ->
                    old?.let {
                        runCatching { it.setObserver(null) }
                        runCatching { it.setLanAdapter(null) }
                    }
                    opened = handle
                    libraryPath = dir.absolutePath
                    inCloudFolder = cloud
                }
            }
            // The library that was open stops syncing, as on iOS (LibrarySwitch): joining another library while
            // sync is on would otherwise leave it syncing unseen until the handle is collected.
            if (old != null && old !== handle) runCatching { old.pause() }
            if (remember) rememberLibrary(dir.absolutePath)
            if (!shared) leftSharedLibrary()
            connectingSince = clock()
            attach(handle)
        }
        listings.clear()
        indexBroken = false
        librarySwitches++
        prepare(firstTime = true)
    }

    companion object {
        /** A reindex shorter than this shows nothing in the sidebar. */
        private const val INDEX_SHOW_AFTER_MS = 800L
        private const val INDEX_POLL_MS = 400L

        private const val PREFS = "inkstead"
        private const val KEY_DEVICE_ID = "deviceId"
        private const val KEY_LIBRARY = "libraryPath"
        private const val KEY_LAN_ENABLED = "lanEnabled"
        private const val KEY_OPEN_SHARED = "openSharedLibrary"
        private const val DEFAULT_LIBRARY = "Library"
        const val TRASH_RETENTION_DAYS = 30
        private const val DOCUMENT_RELOAD_MS = 2000L

        /** The path of the core's Settings change for encryption (M8). */
        const val ENCRYPTION_SETTING = "encryption"
        private const val OPEN_ATTEMPTS = 4
        private const val OPEN_RETRY_MS = 250L

        @Volatile
        private var shared: InkRepository? = null

        /**
         * The app's one repository, made on first use and kept for the process, so the library
         * is opened once and not again when the activity is recreated. Cheap to call after the
         * first time; the first call loads the core, so make it off the main thread.
         */
        fun shared(context: Context): InkRepository =
            shared ?: synchronized(this) { shared ?: forApp(context).also { shared = it } }

        /** The repository when [shared] already made it, without making it. */
        fun sharedOrNull(): InkRepository? = shared

        fun forApp(context: Context): InkRepository {
            val app = context.applicationContext
            val core = CoreBridge.core
            // ADR 0002: the sync keys in the Keystore, registered before any library opens.
            org.inkstead.app.sync.DeviceSecrets.register(app, core)
            val prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val shared = File(app.filesDir, org.inkstead.app.collab.CollabText.SHARED_DIR)
            fun isShared(path: String) = File(path).absolutePath.startsWith(shared.absolutePath + File.separator)
            val deviceFolder = {
                prefs.getString(KEY_LIBRARY, null)?.takeIf { !isShared(it) }?.let(::File)
                    ?.takeIf { core.isNative && it.isDirectory }
                    ?: File(app.filesDir, DEFAULT_LIBRARY)
            }
            // M8: a library in a cloud folder opens instead of the one on this device.
            val locations = org.inkstead.app.cloudfolder.LibraryLocations(prefs)
            val cloudFolder = { org.inkstead.app.cloudfolder.CloudFolderBridge.support }
            val cloudCopy = {
                locations.current?.workingCopy?.let(::File)
                    ?.takeIf { core.isNative && it.isDirectory && cloudFolder() != null }
            }
            // M8: a shared library that was open last opens again, never in cloud folder mode.
            val openShared = prefs.getString(KEY_OPEN_SHARED, null)
                ?.let(::File)?.takeIf { core.isNative && it.isDirectory && isShared(it.absolutePath) }
            val workingCopy = if (openShared == null) cloudCopy() else null
            val folder = openShared ?: workingCopy ?: deviceFolder()
            folder.mkdirs()
            // UI-15: a new library on this device starts with the sample notebook; a folder or a
            // shared library never gets it.
            if (core.isNative && openShared == null && workingCopy == null && locations.current == null) {
                val language = androidx.appcompat.app.AppCompatDelegate.getApplicationLocales().get(0)?.language
                    ?: java.util.Locale.getDefault().language
                org.inkstead.app.library.SampleNotebook.install(folder, language) { lang ->
                    runCatching { app.assets.open("sample/$lang.json").bufferedReader().use { it.readText() } }.getOrNull()
                }?.let { org.inkstead.app.ui.AppSettings.rememberSample(app, it) }
            }
            val index = File(app.noBackupFilesDir, "index").apply { mkdirs() }
            val keys = File(app.noBackupFilesDir, "sync").apply { mkdirs() }
            val handler = Handler(Looper.getMainLooper())
            return InkRepository(
                core = core,
                libraryPath = folder.absolutePath,
                indexRoot = index.absolutePath,
                deviceId = {
                    // The stub has no files and no real device ids; never store one of its ids.
                    if (!core.isNative) {
                        null
                    } else {
                        prefs.getString(KEY_DEVICE_ID, null) ?: core.newDeviceId().also {
                            prefs.edit().putString(KEY_DEVICE_ID, it).apply()
                        }
                    }
                },
                mainExecutor = { handler.post(it) },
                appDataDir = keys.absolutePath,
                rememberLibrary = { path ->
                    if (core.isNative) {
                        if (isShared(path)) {
                            prefs.edit().putString(KEY_OPEN_SHARED, path).apply()
                        } else {
                            prefs.edit().putString(KEY_LIBRARY, path).remove(KEY_OPEN_SHARED).apply()
                        }
                    }
                },
                defaultDeviceName = deviceName(app),
                newLibraryDir = { File(app.filesDir, "$DEFAULT_LIBRARY-${System.currentTimeMillis()}") },
                // The stub has no real devices to find, so it gets no discovery on the network.
                lanDiscovery = if (core.isNative) NsdLanAdapter(app) else null,
                lanEnabled = prefs.getBoolean(KEY_LAN_ENABLED, true),
                saveLanEnabled = { prefs.edit().putBoolean(KEY_LAN_ENABLED, it).apply() },
                mainDelayed = { ms, task -> handler.postDelayed(task, ms.coerceAtLeast(0)) },
                sharedLibrariesDir = shared,
                leftSharedLibrary = { prefs.edit().remove(KEY_OPEN_SHARED).apply() },
                cloudFolderWorkingCopy = cloudCopy,
                cloudFolder = cloudFolder,
                cloudFolderOpen = workingCopy != null,
                deviceLibraryDir = deviceFolder,
                // Another library opened: the working copy isn't proven to be copied, so it's kept and listed. When the
                // cloud folder code leaves on its own, it decides that itself.
                leftCloudFolder = { sharedLibrary ->
                    org.inkstead.app.cloudfolder.CloudFolderSync.leaveForOtherLibrary(locations, sharedLibrary)
                },
                resumedCloudFolder = { org.inkstead.app.cloudfolder.CloudFolderSync.resumeOwnCloudFolder() },
                switchGate = { block -> org.inkstead.app.cloudfolder.CloudFolderSync.whileNoRun(block) },
            )
        }

        /** The name the user gave the device, or manufacturer and model (see [DeviceNames.friendly]). */
        fun deviceName(context: Context): String = DeviceNames.friendly(
            systemName = runCatching { Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME) }.getOrNull(),
            manufacturer = Build.MANUFACTURER,
            model = Build.MODEL,
        )

        /** An empty in-memory library, for previews and UI tests. */
        fun inMemory(): InkRepository {
            val handler = Handler(Looper.getMainLooper())
            return InkRepository(StubCore(), "memory", null, { null }, { handler.post(it) })
        }
    }
}

/** The repository for the running app. Null in previews, which then use [InkRepository.inMemory]. */
val LocalInkRepository = staticCompositionLocalOf<InkRepository?> { null }
