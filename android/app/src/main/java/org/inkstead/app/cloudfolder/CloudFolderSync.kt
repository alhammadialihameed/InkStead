// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.cloudfolder

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.io.File
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.Json

/**
 * A working copy that was left without proof that every change in it is in the cloud folder. It is never deleted
 * because of that: the Library location screen lists it. [permissionKept] is false once the person gave up Inkstead's
 * access to its folder; the copy itself stays.
 */
data class KeptCopy(val location: LibraryLocation, val keptAtMs: Long, val permissionKept: Boolean)

/** A library switch didn't happen: a mirror run held the library longer than a switch waits. Nothing changed. */
class MirrorBusy : java.io.IOException("the cloud folder is busy; nothing was switched")

/**
 * The kept working copies, as text for the preferences, and back. Text that can't be read gives an empty list; the
 * copies themselves stay on disk either way.
 */
internal object KeptCopies {
    /**
     * Whether a library switch keeps the working copy: when the person chose to keep it, or when the proof that it is
     * in the cloud folder no longer holds when it is read again ([proofNow]) in the same hold as the switch. An error
     * keeps it too.
     */
    suspend fun keepsCopy(chosenKeep: Boolean, proofNow: suspend () -> Boolean): Boolean =
        chosenKeep || try {
            !proofNow()
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            true
        }

    fun write(list: List<KeptCopy>): String = Json.write(
        list.map {
            linkedMapOf(
                "tree" to it.location.treeUri,
                "subfolder" to it.location.subfolder,
                "copy" to it.location.workingCopy,
                "name" to it.location.name,
                "provider" to it.location.provider,
                "keptAt" to it.keptAtMs,
                "access" to it.permissionKept,
            )
        },
    )

    /** The list stored as [text]; empty when nothing is stored, and null when the text can't be read. */
    fun read(text: String?): List<KeptCopy>? {
        val list = runCatching { Json.parse(text ?: return emptyList()) }.getOrNull() as? List<*> ?: return null
        return list.map { e ->
            val m = e as? Map<*, *> ?: return null
            val tree = m["tree"] as? String ?: return null
            val copy = m["copy"] as? String ?: return null
            KeptCopy(
                LibraryLocation(
                    treeUri = tree,
                    subfolder = m["subfolder"] as? String ?: "",
                    workingCopy = copy,
                    name = m["name"] as? String ?: "",
                    provider = m["provider"] as? String,
                ),
                keptAtMs = (m["keptAt"] as? Number)?.toLong() ?: 0L,
                permissionKept = m["access"] as? Boolean ?: true,
            )
        }
    }

    /**
     * The stored [text] changed by [change], as the text to store and, when the stored text couldn't be read, that text
     * to keep aside. A list that can't be read is never written over: it is kept aside first.
     */
    fun update(text: String?, change: (List<KeptCopy>) -> List<KeptCopy>): Pair<String, String?> {
        val now = read(text)
        return write(change(now.orEmpty())) to (if (now == null) text else null)
    }

    /** [list] with Inkstead's access to [workingCopy]'s folder given up; the entry itself stays. */
    fun withoutAccess(list: List<KeptCopy>, workingCopy: String): List<KeptCopy> =
        list.map { if (it.location.workingCopy == workingCopy) it.copy(permissionKept = false) else it }

    /** [list] with [location] added once, by its working copy. */
    fun add(list: List<KeptCopy>, location: LibraryLocation, now: Long): List<KeptCopy> =
        if (list.any { it.location.workingCopy == location.workingCopy }) list else list + KeptCopy(location, now, permissionKept = true)
}

/**
 * Where the library in a cloud folder is: the picked tree, the library folder inside it (empty
 * for the picked folder itself), the working copy in app storage, and the names the Library
 * location screen shows.
 */
data class LibraryLocation(
    val treeUri: String,
    val subfolder: String,
    val workingCopy: String,
    val name: String,
    /** The provider app's name, such as "Nextcloud"; null for this device's own storage. */
    val provider: String?,
)

/** The library location in the app's device settings (the "inkstead" preferences). */
class LibraryLocations(private val prefs: SharedPreferences) {
    var current: LibraryLocation?
        get() {
            val tree = prefs.getString(KEY_TREE, null) ?: return null
            val copy = prefs.getString(KEY_COPY, null) ?: return null
            return LibraryLocation(
                treeUri = tree,
                subfolder = prefs.getString(KEY_SUBFOLDER, null).orEmpty(),
                workingCopy = copy,
                name = prefs.getString(KEY_NAME, null).orEmpty(),
                provider = prefs.getString(KEY_PROVIDER, null),
            )
        }
        set(value) {
            val edit = prefs.edit()
            if (value == null) {
                listOf(KEY_TREE, KEY_SUBFOLDER, KEY_COPY, KEY_NAME, KEY_PROVIDER).forEach { edit.remove(it) }
            } else {
                edit.putString(KEY_TREE, value.treeUri)
                    .putString(KEY_SUBFOLDER, value.subfolder)
                    .putString(KEY_COPY, value.workingCopy)
                    .putString(KEY_NAME, value.name)
                    .putString(KEY_PROVIDER, value.provider)
            }
            edit.apply()
        }

    /** Working copies left without proof that they're copied; never deleted, shown on the Library location screen. */
    /** The kept list; empty when it can't be read (then it's kept aside before the next change, never lost). */
    val kept: List<KeptCopy>
        get() = KeptCopies.read(prefs.getString(KEY_KEPT, null)).orEmpty()

    /** False when any stored kept list could not be read, including lists kept aside. */
    val keptReadable: Boolean
        get() = KeptCopies.read(prefs.getString(KEY_KEPT, null)) != null &&
            prefs.all.keys.none { it.startsWith(KEY_KEPT_UNREAD) }

    /** Changes the kept list, one change at a time. A stored list that can't be read is kept aside, not written over. */
    @Synchronized
    fun updateKept(change: (List<KeptCopy>) -> List<KeptCopy>): List<KeptCopy> {
        val previous = prefs.getString(KEY_KEPT, null)
        val (text, aside) = KeptCopies.update(previous, change)
        val edit = prefs.edit()
        val asideKey = aside?.let { KEY_KEPT_UNREAD + java.util.UUID.randomUUID() }
        if (asideKey != null) edit.putString(asideKey, aside)
        if (!edit.putString(KEY_KEPT, text).commit()) {
            // A failed commit can still update the in-memory preferences.
            val rollback = prefs.edit().putString(KEY_KEPT, previous)
            if (asideKey != null) rollback.remove(asideKey)
            rollback.apply()
            throw java.io.IOException("can't store the kept copies")
        }
        return KeptCopies.read(text).orEmpty()
    }

    /** Adds [location] to [kept], once. */
    fun keep(location: LibraryLocation, now: Long = System.currentTimeMillis()) {
        updateKept { KeptCopies.add(it, location, now) }
    }

    /**
     * Forgets the current location. Its working copy goes on the [kept] list unless [proven] says that every change
     * in it is in the cloud folder. The copy itself is never deleted here.
     */
    @Synchronized
    fun leave(proven: Boolean) {
        val loc = current ?: return
        if (!proven) keep(loc)
        current = null
    }

    /** A tree grant belongs to the whole tree and may still be needed by another copy. */
    @Synchronized
    internal fun releaseUnusedTree(treeUri: String, release: () -> Unit) {
        if (!keptReadable || current?.treeUri == treeUri) return
        if (kept.any { it.permissionKept && it.location.treeUri == treeUri }) return
        release()
    }

    private companion object {
        const val KEY_KEPT = "cloudFolderKept"

        /** A kept list that couldn't be read, kept aside under this prefix and the time. */
        const val KEY_KEPT_UNREAD = "cloudFolderKeptUnread."
        const val KEY_TREE = "cloudFolderTree"
        const val KEY_SUBFOLDER = "cloudFolderSubfolder"
        const val KEY_COPY = "cloudFolderWorkingCopy"
        const val KEY_NAME = "cloudFolderName"
        const val KEY_PROVIDER = "cloudFolderProvider"
    }
}

/**
 * Keeps a library in a cloud folder in step with the picked folder (docs/cloud-folders.md,
 * "Android"). A mirror run ([FolderMirror]) happens when the library opens, when the app comes
 * to the foreground, every 60 seconds while it is in front, a few seconds after a change to the
 * library, and on "Check now". Runs happen one at a time, off the main thread. The state is
 * Compose state for the Library location screen; it changes on the main thread.
 */
object CloudFolderSync {
    private const val TAG = "InksteadCloudFolder"
    private const val PERIOD_MS = 60_000L
    private const val AFTER_CHANGE_MS = 4_000L
    private const val PREFS = "inkstead"
    private const val EXTERNAL_STORAGE = "com.android.externalstorage.documents"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val mutex = Mutex()
    private val main = android.os.Handler(android.os.Looper.getMainLooper())

    private var app: Context? = null
    private var repository: InkRepository? = null
    private var locations: LibraryLocations? = null
    private var periodic: Job? = null
    private var soon: Job? = null
    private var foreground = false

    /** The library in a folder that is open, or null for the library on this device. */
    var location by mutableStateOf<LibraryLocation?>(null)
        private set

    var status by mutableStateOf(CloudFolderStatus.EMPTY)
        private set

    /** False once the permission or the folder is gone. */
    var reachable by mutableStateOf(true)
        private set

    /** True during a run started from "Check now", for its progress. */
    var checking by mutableStateOf(false)
        private set

    /** Working copies left without proof that they're copied: never deleted, listed on the Library location screen. */
    var kept by mutableStateOf<List<KeptCopy>>(emptyList())
        private set

    /** True while this object leaves or replaces the cloud folder itself, so the repository doesn't keep it twice. */
    private var leavingItself = false

    /** How long a library switch waits for a mirror run that holds the library, before it gives up and changes nothing. */
    const val SWITCH_WAIT_MS = 30_000L

    /**
     * Runs [block], a library switch, while no mirror run holds the library, so a run never uses one library's plan
     * on another's files. It waits at most [SWITCH_WAIT_MS], then throws [MirrorBusy], and nothing is switched.
     * Cancelling the caller while it waits switches nothing either.
     */
    suspend fun <T> whileNoRun(block: suspend () -> T): T = whileNoRun(SWITCH_WAIT_MS, block)

    /** [whileNoRun] with its own limit, for tests. */
    internal suspend fun <T> whileNoRun(waitMs: Long, block: suspend () -> T): T {
        waitForRun(waitMs)
        try {
            // Once it holds the library, a switch finishes: Cancel only works while it waits.
            return withContext(NonCancellable) { block() }
        } finally {
            mutex.unlock()
        }
    }

    private val waiters = mutableIntStateOf(0)

    /** True while at least one operation waits for a mirror run or another switch. */
    val waitingForRun: Boolean get() = waiters.intValue > 0

    private suspend fun waitForRun(waitMs: Long) {
        synchronized(waiters) { waiters.intValue++ }
        var acquired = false
        var ready = false
        try {
            val result = withTimeoutOrNull(waitMs) {
                mutex.lock()
                acquired = true
            }
            if (result == null) throw MirrorBusy()
            ready = true
        } finally {
            // The timeout can race with the return from a successful acquire.
            if (acquired && !ready) mutex.unlock()
            synchronized(waiters) { waiters.intValue-- }
        }
    }

    /** Reads proof that the current copy is in its cloud folder, without mirroring or switching. */
    suspend fun leaveCheck(): Boolean = leaveCheck(SWITCH_WAIT_MS)

    internal suspend fun leaveCheck(waitMs: Long): Boolean {
        val records = locations ?: return false
        val current = records.current ?: return true
        if (location?.workingCopy != current.workingCopy) return false
        val repository = repository ?: return false
        if (!savedEverything(repository)) return false
        waitForRun(waitMs)
        try {
            return provenNow()
        } finally {
            mutex.unlock()
        }
    }

    /** How long leaving waits for the open editors' and notes' saves before it counts them as not saved. */
    private const val SAVE_SETTLE_MS = 5_000L

    /** Saves every open editor and note now and waits a little; true only when nothing is left unsaved. */
    private suspend fun savedEverything(repository: InkRepository): Boolean {
        repository.flushSaves()
        withTimeoutOrNull(SAVE_SETTLE_MS) { while (repository.hasUnsavedWork()) delay(50) }
        return !repository.hasUnsavedWork()
    }

    /**
     * The proof, read again with the mutex held by the caller: nothing unsaved in the open editors and notes, and a new
     * plan from the core for this same library has no step. Any step, error or unknown answer is false. True when no
     * cloud folder working copy is recorded.
     */
    private suspend fun provenNow(): Boolean {
        val records = locations ?: return false
        val current = records.current ?: return true
        val loc = location ?: return false
        if (loc.workingCopy != current.workingCopy) return false
        val app = app ?: return false
        val repository = repository ?: return false
        if (repository.hasUnsavedWork()) return false
        return try {
            withContext(Dispatchers.IO) {
                if (!repository.inCloudFolder || repository.libraryRoot != loc.workingCopy) return@withContext false
                val lib = library() ?: return@withContext false
                val tree = SafFolderTree(app, Uri.parse(loc.treeUri), loc.subfolder)
                FolderMirror(tree, lib, File(loc.workingCopy), repository.defaultDeviceName).plan().isEmpty()
            }
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            false
        }
    }

    /** Reads the kept copies again: another library switch may have added one. Main thread. */
    fun refreshKept() {
        val records = locations
        val current = records?.current
        if (current == null && location != null) clearLocation()
        kept = records?.kept.orEmpty().filterNot { it.location.workingCopy == current?.workingCopy }
        keptUnreadable = records?.keptReadable == false
    }

    private fun clearLocation() {
        location = null
        status = CloudFolderStatus.EMPTY
        reachable = true
    }

    /** True when the stored kept list can't be read. Main thread. */
    var keptUnreadable by mutableStateOf(false)
        private set

    /** Gives up Inkstead's access to a kept copy's folder. The copy and its entry in the list stay. */
    suspend fun giveUpAccess(copy: KeptCopy): Boolean = whileNoRun {
        val app = app ?: return@whileNoRun false
        val records = locations ?: return@whileNoRun false
        // My library still uses the grant while a shared library is open.
        if (records.current?.workingCopy == copy.location.workingCopy) return@whileNoRun false
        try {
            withContext(Dispatchers.IO) {
                records.updateKept { KeptCopies.withoutAccess(it, copy.location.workingCopy) }
            }
        } catch (_: java.io.IOException) {
            return@whileNoRun false
        }
        releaseIfUnused(app, copy.location.treeUri)
        refreshKept()
        true
    }

    val state: FolderState get() = CloudFolderText.state(status, reachable)

    /** A shared library leaves the cloud folder available as this device's own library. */
    internal suspend fun leaveForOtherLibrary(records: LibraryLocations, forSharedLibrary: Boolean) {
        if (leavingItself) return
        if (!forSharedLibrary) {
            withContext(Dispatchers.IO) { records.leave(proven = false) }
        }
        withContext(Dispatchers.Main.immediate) {
            clearLocation()
            refreshKept()
        }
    }

    internal suspend fun resumeOwnCloudFolder() = withContext(Dispatchers.Main.immediate) {
        refreshLocation()
        scope.launch { run() }
        Unit
    }

    /** True when this build can open libraries in folders. */
    val available: Boolean get() = CloudFolderBridge.support != null

    /** Ties the mirror to [repository]. Main thread; safe to call again. */
    fun attach(context: Context, repository: InkRepository) {
        val app = context.applicationContext
        if (this.repository === repository) return
        this.app = app
        this.repository = repository
        locations = LibraryLocations(app.getSharedPreferences(PREFS, Context.MODE_PRIVATE))
        refreshKept()
        // Changes are reported on the main thread; posted again so a call from elsewhere is safe too.
        repository.onLibraryChange = { main.post { soon() } }
        refreshLocation()
        if (location != null) {
            scope.launch {
                // After the library is open, so the run does not wait on the open.
                withContext(Dispatchers.IO) { runCatching { repository.library } }
                status = runCatching { withContext(Dispatchers.IO) { library()?.status() } }.getOrNull() ?: CloudFolderStatus.EMPTY
                run()
            }
        }
    }

    /** The app came to the foreground: a run now, then one every minute. */
    fun foreground() {
        foreground = true
        periodic?.cancel()
        periodic = scope.launch {
            while (true) {
                if (location != null) run()
                delay(PERIOD_MS)
            }
        }
    }

    /** The app went to the background: no more runs until it comes back. */
    fun background() {
        foreground = false
        periodic?.cancel()
        periodic = null
        soon?.cancel()
        soon = null
    }

    /** A run a few seconds after a change, once changes stop coming. */
    private fun soon() {
        if (location == null || !foreground) return
        soon?.cancel()
        soon = scope.launch {
            delay(AFTER_CHANGE_MS)
            run()
        }
    }

    /** "Check now": a mirror run, then a rescan. */
    suspend fun checkNow() {
        checking = true
        try {
            run()
        } finally {
            checking = false
        }
    }

    /** One mirror run; waits for a run that is going on. Main thread. */
    private suspend fun run() {
        val repository = repository ?: return
        val app = app ?: return
        val loc = location ?: return
        if (!repository.inCloudFolder) {
            // Another library (a joined or restored one) was opened since.
            clearLocation()
            return
        }
        val result = mutex.withLock {
            runCatching {
                withContext(Dispatchers.IO) {
                    if (!repository.inCloudFolder || repository.libraryRoot != loc.workingCopy) return@withContext null
                    val lib = library() ?: return@withContext null
                    val tree = SafFolderTree(app, Uri.parse(loc.treeUri), loc.subfolder)
                    FolderMirror(tree, lib, File(loc.workingCopy), repository.defaultDeviceName).run()
                }
            }
        }
        result.onSuccess { r ->
            if (r == null) return
            reachable = true
            status = r.status
            if (r.failed > 0) Log.w(TAG, "${r.failed} of ${r.steps} mirror steps failed; they are tried again next time")
            if (r.steps > 0) repository.changed()
        }.onFailure { e ->
            if (e is FolderUnreachable) {
                reachable = false
            } else {
                Log.w(TAG, "Mirror run failed", e)
            }
        }
    }

    private fun library(): CloudFolderLibrary? {
        val repository = repository ?: return null
        return CloudFolderBridge.support?.library(repository.library)
    }

    private fun refreshLocation() {
        location = if (repository?.inCloudFolder == true) locations?.current else null
        reachable = true
    }

    /**
     * Opens a library in the folder at [treeUri] from the picker: the folder itself, or with
     * [newName] a new folder of that name inside it. The folder's files are copied into a new
     * working copy, the library opens there, and the first run copies the rest.
     */
    suspend fun open(treeUri: Uri, newName: String?, keepPrevious: Boolean = false): Boolean {
        val app = app ?: return keepPrevious
        val repository = repository ?: return keepPrevious
        val support = CloudFolderBridge.support ?: return keepPrevious
        val keep = whileNoRun {
            savedEverything(repository)
            val previous = locations?.current
            // Check the proof again while holding the same library as the switch.
            val keep = KeptCopies.keepsCopy(keepPrevious) { provenNow() }
            takePermission(app, treeUri)
            try {
                openPickedFolder(app, repository, support, treeUri, newName, if (keep) previous else null)
            } catch (e: Throwable) {
                releaseIfUnused(app, treeUri.toString())
                throw e
            }
            if (!keep) previous?.let { releaseIfUnused(app, it.treeUri) }
            keep
        }
        scope.launch { run() }
        return keep
    }

    /** Opens and publishes the selected folder while the caller still holds the switch lock. */
    private suspend fun openPickedFolder(
        app: Context,
        repository: InkRepository,
        support: CloudFolderSupport,
        treeUri: Uri,
        newName: String?,
        keepPrevious: LibraryLocation?,
    ) {
        val picked = SafFolderTree(app, treeUri)
        val (subfolder, name) = withContext(Dispatchers.IO) {
            if (newName == null) {
                "" to (picked.folderName() ?: CloudFolderText.DEFAULT_NAME)
            } else {
                val base = CloudFolderText.safeName(newName.trim().ifEmpty { CloudFolderText.DEFAULT_NAME })
                val free = CloudFolderText.freeName(base) { !picked.isFree(it) }
                picked.makeFolder(free)
                free to free
            }
        }
        val tree = SafFolderTree(app, treeUri, subfolder)
        // Each attempt owns exactly the folder it creates.
        val made = withContext(Dispatchers.IO) {
            val root = File(app.filesDir, "libraries").apply { mkdirs() }
            CloudFolderText.makeFreeFolder(root, CloudFolderText.safeName(name))
        }
        val loc = LibraryLocation(treeUri.toString(), subfolder, made.absolutePath, name, providerName(app, treeUri))
        var copied = emptyList<RemoteFile>()
        try {
            repository.openCloudFolder(
                made,
                prepare = { copied = FolderMirror.clone(tree, made) },
                opened = { handle ->
                    support.library(handle)?.let { FolderMirror.recordClone(it, copied) }
                    keepPrevious?.let { locations?.keep(it) }
                },
            )
        } catch (e: Throwable) {
            // A failed attempt can remove only the copy it made, and only before installation.
            withContext(Dispatchers.IO) {
                if (!repository.inCloudFolder || repository.libraryRoot != made.absolutePath) made.deleteRecursively()
            }
            throw e
        }
        locations?.current = loc
        location = loc
        reachable = true
        status = CloudFolderStatus.EMPTY
        refreshKept()
    }

    /** "Pick it again": the same library, reached through the folder picked now. */
    suspend fun pickAgain(treeUri: Uri) {
        whileNoRun {
            val app = app ?: return@whileNoRun
            val old = location ?: return@whileNoRun
            takePermission(app, treeUri)
            val loc = old.copy(treeUri = treeUri.toString(), subfolder = "", provider = providerName(app, treeUri))
            locations?.current = loc
            location = loc
            releaseIfUnused(app, old.treeUri)
            reachable = true
        }
        scope.launch { run() }
    }

    /** Goes back to the library on this device. The old copy stays on disk. */
    suspend fun useDeviceLibrary(keepCopy: Boolean): Boolean = useDeviceLibrary(keepCopy, ::provenNow)

    /** Rechecks [proofNow] under the switch lock before leaving the working copy. */
    internal suspend fun useDeviceLibrary(keepCopy: Boolean, proofNow: suspend () -> Boolean): Boolean {
        val app = app ?: return keepCopy
        val repository = repository ?: return keepCopy
        return whileNoRun {
            savedEverything(repository)
            val old = locations?.current
            val keep = KeptCopies.keepsCopy(keepCopy, proofNow)
            leavingItself = true
            try {
                repository.openDeviceLibrary {
                    if (keep && old != null) locations?.keep(old)
                }
            } finally {
                leavingItself = false
            }
            locations?.current = null
            clearLocation()
            refreshKept()
            if (!keep) old?.let { releaseIfUnused(app, it.treeUri) }
            keep
        }
    }

    private fun takePermission(context: Context, uri: Uri) {
        context.contentResolver.takePersistableUriPermission(
            uri,
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
        )
    }

    private fun releaseIfUnused(context: Context, treeUri: String) {
        locations?.releaseUnusedTree(treeUri) { releasePermission(context, Uri.parse(treeUri)) }
    }

    private fun releasePermission(context: Context, uri: Uri) {
        runCatching {
            context.contentResolver.releasePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        }
    }

    /** The name of the app behind the folder, such as "Nextcloud"; null for the device's own storage. */
    private fun providerName(context: Context, uri: Uri): String? {
        val authority = uri.authority ?: return null
        if (authority == EXTERNAL_STORAGE) return null
        return runCatching {
            val pm = context.packageManager
            @Suppress("DEPRECATION") // The flags overload needs API 33.
            pm.resolveContentProvider(authority, 0)?.loadLabel(pm)?.toString()
        }.getOrNull()?.takeIf { it.isNotBlank() }
    }
}
